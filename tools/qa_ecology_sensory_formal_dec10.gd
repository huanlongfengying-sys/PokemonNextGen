extends "res://tools/qa_ecology_shape_formal_dec10.gd"
func run()->void:
	var game=Formal.instantiate();game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w:Model=game.ecology;var v=game.ecology_view
	check(w!=null and v!=null and game.autosave_store==null,"actual production world without journal")
	if w==null or v==null:quit(1);return
	game.set_process(false);game.set_physics_process(false)
	var site:=Vector2i(-1,-1)
	var probe={"uid":"qa_sensory","species_id":"CATERPIE","is_egg":false,"size_value":0.0,"attached":""}
	for y in range(game.cell.y-8,game.cell.y+9):
		for x in range(game.cell.x-8,game.cell.x+9):
			var q:=Vector2i(x,y);var r:=q+Vector2i.RIGHT
			if not v.render_region.has_point(q) or not v.render_region.has_point(r) or not w.walkable(q) or not w.walkable(r):continue
			if not w.SpatialMotion.landing_clear(w,probe,q) or not w.SpatialMotion.landing_clear(w,probe,r):continue
			if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<3):continue
			site=q;break
		if site.x>=0:break
	check(site.x>=0,"legal test site")
	if site.x<0:quit(1);return
	var a:=ready_actor(w,site,false);var b:=ready_actor(w,site+Vector2i.RIGHT,false)
	check(not a.is_empty() and not b.is_empty(),"native pokemon")
	if a.is_empty() or b.is_empty():quit(1);return
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	w.set_meta("lod_motion_focus",site)
	var raw:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"perception","technique":"CAPABILITY_IMPRINT","share":50},{"kind":"perception","technique":"CAPABILITY_DISTORT","share":50}]}
	var observed:bool="--observation" in OS.get_cmdline_user_args()
	if observed:raw.observe="seen";raw.sensory={"duration":100}
	var p:=P.compile(raw)
	var ed=load("res://runtime/ecology/ecology_skill_editor.gd").new();v.add_child(ed);ed.open_for(w,a);ed.set_recipe(p);ed.refresh();ed.open_payload()
	check(ed.draft()==p and not ed.payload_dialog.get_ok_button().disabled,"actual editor compiles persistent sensory effect")
	ed.payload_dialog.confirmed.emit();ed.payload_dialog.hide();ed.hide();ed.queue_free()
	check(P.configure(w,a,p),"native sensory config")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"vm":[{"op":"anchor"}]}),"native opponent")
	var s:=start(w,a,b);check(not s.is_empty(),"actual formal spar")
	if s.is_empty():quit(1);return
	for i in range(350):
		if not w.duels.has(s.id) or b.has("sensory_imprint"):break
		w.advance_realtime(Motor.DT)
	check(b.has("sensory_imprint"),"paid persistent effect in formal world")
	if not b.has("sensory_imprint"):quit(1);return
	if observed:check(results(w).any(func(e):return e.uid==a.uid and e.data.session==s.id and e.data.rt.reason=="observe" and e.data.damage==0 and Stamina.valid_cost(e.data,p.base)),"formal sight trigger pays without contact")
	Combat.finish(w,s.id,"interrupted")
	var sense=w.Birds.Life.Perception
	var cue:Dictionary=sense.phantom(w,b,"vision")
	check(not cue.is_empty() and sense.phantom(w,a,"vision").is_empty(),"observer-specific cue survives battle")
	var n:int=w.animals.size();var hp:int=b.hp
	w.Defense.clear(w,b,"qa")
	check(w.Defense.tick(w,b),"native defense responds to virtual cue")
	check(b.hp==hp and w.animals.size()==n,"no invented physical body or damage")
	check(sense.valid_history(w,w.animals,w.events,w.minute),"canonical effect witness")
	check(game.autosave_store==null and not game.autosave_enabled,"official journal untouched")
	game.queue_free();await process_frame
	print("SENSORY_FORMAL_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
