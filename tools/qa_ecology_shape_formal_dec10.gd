extends "res://tools/qa_ecology_construct_dec10.gd"
const Formal=preload("res://runtime/formal_ecology.tscn")
func ready_actor(w:Model,p:Vector2i,morph:bool)->Dictionary:
	var id:=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
	if id=="":return {}
	var a:Dictionary=w.animals[id]
	a.size_value=0.0;a.age=4320;a.stage_age=4320;a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.sleep_pressure=0.0;a.stress=0.0;a.entertainment=45.0;a.social=25.0;a.nature="JOLLY"
	var u=w.individual.unit(a)
	if morph:u.learn_move("MINIMIZE")
	else:u.learn_move("SHADOWBALL");u.learn_move("GUST")
	a.merge(u.state,true)
	return a
func run()->void:
	var game=Formal.instantiate();game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w:Model=game.ecology;var v=game.ecology_view
	check(w!=null and v!=null and not game.autosave_enabled and game.autosave_store==null,"actual production scene, no journal")
	if w==null or v==null:quit(1);return
	game.set_process(false);game.set_physics_process(false)
	var sites:Array=[]
	var probe={"uid":"qa_shape","species_id":"CATERPIE","is_egg":false,"size_value":0.0,"attached":""}
	for y in range(game.cell.y-8,game.cell.y+9):
		for x in range(game.cell.x-8,game.cell.x+9):
			var q:=Vector2i(x,y);var r:=q+Vector2i.RIGHT
			if not v.render_region.has_point(q) or not v.render_region.has_point(r) or not w.walkable(q) or not w.walkable(r):continue
			if not w.SpatialMotion.landing_clear(w,probe,q) or not w.SpatialMotion.landing_clear(w,probe,r):continue
			if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<3):continue
			if sites.any(func(at):return at.distance_to(q)<4):continue
			sites.append(q)
			if sites.size()>=2:break
		if sites.size()>=2:break
	check(sites.size()==2,"two legal near-world fixture sites")
	if sites.size()!=2:quit(1);return
	for index in range(2):
		var site:Vector2i=sites[index]
		var a:=ready_actor(w,site,index==1);var b:=ready_actor(w,site+Vector2i.RIGHT,index==1)
		check(not a.is_empty() and not b.is_empty(),"real Pokemon pair "+str(index))
		if a.is_empty() or b.is_empty():continue
		a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
		w.set_meta("lod_motion_focus",site)
		game.camera.position_smoothing_enabled=false;game.camera.global_position=Vector2(site)*32.0+Vector2(16,16);game.camera.zoom=Vector2(2.5,2.5);game.camera.force_update_scroll()
		await process_frame
		var raw:Dictionary=recipe("free") if index==0 else {"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":10,"parts":{"wing":[2,180],"hand":[2,150]}}}
		if index==0:
			raw.delivery.construct.merge({"form":"RAPIDASH","width":24,"support":true},true);raw.delivery.interval=16
		var ed=load("res://runtime/ecology/ecology_skill_editor.gd").new();v.add_child(ed);ed.open_for(w,a);ed.set_recipe(P.compile(raw));ed.refresh()
		check(ed.draft()==P.compile(raw),"actual editor preserves shape recipe "+str(index))
		if ed.draft()!=P.compile(raw):print("EDITOR_DIAG ",ed.draft()," expected=",P.compile(raw)," moves=",a.moves," bases=",P.Capability.available_bases(a,w))
		ed.open_delivery()
		check(not ed.delivery_dialog.get_ok_button().disabled,"actual shape dialog validates "+str(index))
		ed.delivery_dialog.confirmed.emit();ed.delivery_dialog.hide();ed.hide();ed.queue_free()
		var configured:=P.configure(w,a,raw)
		check(configured,"actual native program "+str(index))
		if not configured:print("NATIVE_DIAG ",P.compile(raw)," knows=",P.knows(w,a,P.compile(raw))," moves=",a.moves);continue
		if index==0:P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]})
		var s:=start(w,a,b)
		check(not s.is_empty(),"real formal spar "+str(index))
		if s.is_empty():continue
		if index==0:
			var id:=wait_field(w,a,s);check(id!="","formal paid construct")
			if id=="":continue
			Combat.finish(w,s.id,"interrupted")
			var seated:=false;var frames:Dictionary={}
			for i in range(24):
				w.advance_realtime(Motor.DT);v.sync_actors(false);v.sync_field_views();v.animate_actors(Motor.DT)
				var n:Node2D=v.field_views.get("world:"+id+":body")
				if n==null:continue
				frames[n.get_node("Form").frame]=true
				seated=seated or v.actors.has(a.uid) and v.actors[a.uid].has_meta("construct_seat")
			check(seated and frames.size()>1,"formal mounted native movement with atlas gait")
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://.motion-unification/formal-construct-mount-dec10.png")==OK,"formal mount framebuffer")
			for i in range(120):
				if not w.world_fields.has(id):break
				w.advance_realtime(Motor.DT)
			v.sync_field_views();check(not v.field_views.has("world:"+id+":body"),"expired form removed")
		else:
			for i in range(350):
				w.advance_realtime(Motor.DT)
				if a.has("body_shape"):break
			check(a.has("body_shape") and w.Profiles.temporary_lift(a),"formal paid lift and limbs")
			if not a.has("body_shape"):continue
			Combat.finish(w,s.id,"interrupted")
			for i in range(12):Motor.move_air(w,a,Motor.point3(w,a)+Vector3(0,0,3.0))
			v.sync_actors(false);v.sync_realtime_actors();v.animate_actors(Motor.DT)
			var n:Node2D=v.actors.get(a.uid)
			check(n!=null and n.has_node("ShapeParts") and n.get_node("ShapeParts").get_child_count()==4 and Motor.point3(w,a).z>=36.0,"formal four articulated parts during native flight")
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://.motion-unification/formal-construct-wings-dec10.png")==OK,"formal wings framebuffer")
	var before:=norm(w.snapshot())
	v.sync_field_views();v.animate_actors(Motor.DT)
	check(norm(w.snapshot())==before,"actual formal rendering pure")
	check(game.autosave_store==null and not game.autosave_enabled,"official saves untouched")
	game.queue_free();await process_frame
	print("SHAPE_FORMAL_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
