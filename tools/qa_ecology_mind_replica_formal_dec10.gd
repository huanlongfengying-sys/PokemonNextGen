extends "res://tools/qa_ecology_shape_formal_dec10.gd"
func run()->void:
	var game=Formal.instantiate();game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w:Model=game.ecology;var v=game.ecology_view
	check(w!=null and v!=null and game.autosave_store==null,"production scene isolated from official saves")
	if w==null or v==null:quit(1);return
	game.set_process(false);game.set_physics_process(false)
	var sites:Array=[]
	var probe={"uid":"qa_mind_replica","species_id":"CATERPIE","is_egg":false,"size_value":0.0,"attached":""}
	for y in range(game.cell.y-8,game.cell.y+9):
		for x in range(game.cell.x-8,game.cell.x+9):
			var q:=Vector2i(x,y);var r:=q+Vector2i.RIGHT
			if not v.render_region.has_point(q) or not v.render_region.has_point(r) or not w.walkable(q) or not w.walkable(r):continue
			if not w.SpatialMotion.landing_clear(w,probe,q) or not w.SpatialMotion.landing_clear(w,probe,r):continue
			if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<3):continue
			if sites.any(func(at):return at.distance_to(q)<5):continue
			sites.append(q)
			if sites.size()==2:break
		if sites.size()==2:break
	check(sites.size()==2,"two clear production sites")
	if sites.size()!=2:quit(1);return
	for i in range(2):
		var site:Vector2i=sites[i]
		var a:=ready_actor(w,site,i==0);var b:=ready_actor(w,site+Vector2i.RIGHT,i==0)
		check(not a.is_empty() and not b.is_empty(),"real actor pair")
		if a.is_empty() or b.is_empty():continue
		a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
		w.set_meta("lod_motion_focus",site)
		game.camera.position_smoothing_enabled=false;game.camera.global_position=Vector2(site)*32.0+Vector2(16,16);game.camera.zoom=Vector2(2.5,2.5);game.camera.force_update_scroll()
		await process_frame
		var raw:Dictionary={"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":30,"replicas":1}} if i==0 else {"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"perception","technique":"CAPABILITY_MIND_LINK","share":100}]}
		var p:=P.compile(raw)
		check(not p.is_empty(),"native compiled recipe")
		var ed=load("res://runtime/ecology/ecology_skill_editor.gd").new();v.add_child(ed);ed.open_for(w,a);ed.set_recipe(p);ed.refresh()
		check(ed.draft()==p,"actual editor round trip")
		if i==0:
			ed.open_delivery();check(not ed.delivery_dialog.get_ok_button().disabled,"replica design editor accepts");ed.delivery_dialog.confirmed.emit();ed.delivery_dialog.hide()
		else:
			ed.open_payload();check(not ed.payload_dialog.get_ok_button().disabled,"mind payload editor accepts");ed.payload_dialog.confirmed.emit();ed.payload_dialog.hide()
		ed.hide();ed.queue_free()
		check(P.configure(w,a,p),"native configured recipe")
		var s:=start(w,a,b);check(not s.is_empty(),"actual formal spar")
		if s.is_empty():continue
		for step in range(350):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			if i==0 and a.get("body_shape",{}).has("projected"):break
			if i==1 and is_same(RT.Cognition.mind(w,a),b):break
		v.sync_actors(false);v.sync_realtime_actors();v.animate_actors(Motor.DT)
		if i==0:
			var ids:Array=a.get("body_shape",{}).get("projected",[])
			check(ids.size()==1,"paid formal projection")
			if ids.size()==1:
				var body:Dictionary=w.animals[ids[0]]
				check(is_same(RT.Cognition.mind(w,body),a),"replica shares native cognition owner")
				check(v.actors.has(a.uid) and v.actors.has(body.uid) and v.actors[a.uid]!=v.actors[body.uid],"separate visible native actors")
				await RenderingServer.frame_post_draw
				check(root.get_texture().get_image().save_png("res://.motion-unification/formal-mind-replica-dec10.png")==OK,"actual projection framebuffer")
		else:
			check(is_same(RT.Cognition.mind(w,a),b) and is_same(RT.Cognition.mind(w,b),a),"paid formal mind exchange")
			check(v.actors.has(a.uid) and v.actors.has(b.uid),"physical bodies remain visible")
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
	check(game.autosave_store==null and not game.autosave_enabled,"official save untouched")
	game.queue_free();await process_frame
	print("MIND_REPLICA_FORMAL_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
