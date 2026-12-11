extends "res://tools/qa_ecology_shape_formal_dec10.gd"
func run()->void:
	var game=Formal.instantiate();game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w:Model=game.ecology;var v=game.ecology_view
	check(w!=null and v!=null and not game.autosave_enabled and game.autosave_store==null,"actual production scene, no journal")
	if w==null or v==null:quit(1);return
	game.set_process(false);game.set_physics_process(false)
	var site:=Vector2i(-1,-1)
	var probe={"uid":"qa_perception","species_id":"CATERPIE","is_egg":false,"size_value":0.0,"attached":""}
	for y in range(game.cell.y-8,game.cell.y+9):
		for x in range(game.cell.x-8,game.cell.x+9):
			var q:=Vector2i(x,y);var r:=q+Vector2i.RIGHT
			if not v.render_region.has_point(q) or not v.render_region.has_point(r) or not w.walkable(q) or not w.walkable(r):continue
			if not w.SpatialMotion.landing_clear(w,probe,q) or not w.SpatialMotion.landing_clear(w,probe,r):continue
			if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<3):continue
			site=q;break
		if site.x>=0:break
	check(site.x>=0,"legal near-world test site")
	if site.x<0:quit(1);return
	var a:=ready_actor(w,site,false);var b:=ready_actor(w,site+Vector2i.RIGHT,false)
	check(not a.is_empty() and not b.is_empty(),"native bodies")
	if a.is_empty() or b.is_empty():quit(1);return
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	w.set_meta("lod_motion_focus",site)
	game.camera.position_smoothing_enabled=false;game.camera.global_position=Vector2(site)*32.0+Vector2(16,16);game.camera.zoom=Vector2(2.5,2.5);game.camera.force_update_scroll()
	await process_frame
	var p:=P.compile({"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"damage","share":25},{"kind":"perception","technique":"CAPABILITY_DISTORT","share":50},{"kind":"perception","technique":"CAPABILITY_OBSCURE","share":25}]})
	check(not p.is_empty() and P.compile(P.graph_for(p))==p,"mixed sensory and ordinary damage recipe")
	var ed=load("res://runtime/ecology/ecology_skill_editor.gd").new();v.add_child(ed);ed.open_for(w,a);ed.set_recipe(p);ed.refresh();ed.open_payload()
	check(ed.draft()==p and not ed.payload_dialog.get_ok_button().disabled,"actual editor retains mixed effect")
	ed.payload_dialog.confirmed.emit();ed.payload_dialog.hide();ed.hide();ed.queue_free()
	check(P.configure(w,a,p),"native mixed configuration")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"vm":[{"op":"anchor"}]}),"native opponent")
	var s:=start(w,a,b);check(not s.is_empty(),"actual formal spar")
	if s.is_empty():quit(1);return
	var rows:Array=[]
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		rows=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_perception"))
		if not rows.is_empty():break
	check(not rows.is_empty(),"real paid mixed contact in production scene")
	if rows.is_empty():quit(1);return
	var receipt:Dictionary=rows[0].data;var grant:Dictionary=receipt.rt.payload_perception
	check(grant.turn==50 and grant.mask==25 and grant.until==receipt.rt.tick+190,"shares determine finite sensory transform")
	check(Stamina.valid_cost(receipt,p.base) and receipt.damage==receipt.hp_before-receipt.hp_after,"canonical native payment and HP accounting")
	check(RT.Cognition.perceived_point(w,b,a).distance_to(Motor.point3(w,a))>1.0,"actual observer differs from world position")
	v.sync_actors(false);v.sync_realtime_actors();v.animate_actors(Motor.DT)
	check(v.actors.has(a.uid) and v.actors.has(b.uid),"actual visible bodies retained")
	check(game.autosave_store==null and not game.autosave_enabled,"official saves not opened")
	game.queue_free();await process_frame
	print("PERCEPTION_FORMAL_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
