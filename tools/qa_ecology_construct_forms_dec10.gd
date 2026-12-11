extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	for form in ["RAPIDASH","DRAGONITE","ONIX","MACHOP"]:
		var raw:=recipe("free");raw.delivery.construct.form=form
		var p:=P.compile(raw)
		check(not p.is_empty() and P.compile(P.graph_for(p))==p,"generic form roundtrip "+form)
	var invalid:=recipe("free");invalid.delivery.construct.form="MISSING_ATLAS"
	check(P.compile(invalid).is_empty(),"invalid form rejected")
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");u.learn_move("GUST");actor.merge(u.state,true)
	var raw:=recipe("free");raw.delivery.construct.width=24;raw.delivery.construct.support=true;raw.delivery.construct.form="RAPIDASH";raw.delivery.interval=16
	check(P.configure(w,a,raw),"paid native shaped support")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"native opponent")
	var s:=start(w,a,b);check(not s.is_empty(),"actual combat")
	if s.is_empty():quit(1);return
	var id:=wait_field(w,a,s);check(id!="","actual shaped carrier")
	if id=="":quit(1);return
	Combat.finish(w,s.id,"interrupted")
	var copy:=clone(w);check(copy!=null,"form save restore")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w;scene.save_enabled=false;scene.simulation_enabled=false;scene.player_cell=w.pos(a.cell)
	root.add_child(scene);await process_frame
	scene.set_process(false);scene.camera.zoom=Vector2(3.0,3.0);scene.camera.force_update_scroll()
	await process_frame
	var frames:Dictionary={};var positions:Array=[];var carried:=false
	for i in range(30):
		if not w.world_fields.has(id):break
		w.advance_realtime(Motor.DT)
		scene.sync_actors(false);scene.sync_field_views();scene.animate_actors(Motor.DT)
		var node:Node2D=scene.field_views.get("world:"+id+":body")
		if node==null:continue
		var sprite:Sprite2D=node.get_node("Form")
		frames[sprite.frame]=true;positions.append(node.position)
		if w.get_meta("construct_support",{}).get(a.uid,"")==id and scene.actors.has(a.uid):
			var rider:Node2D=scene.actors[a.uid]
			carried=carried or rider.has_meta("construct_seat") and rider.get_node("Sprite").z_index==2
		if i==12:
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			check(im!=null and not im.is_empty() and im.save_png("res://.motion-unification/construct-form-rapidash-dec10.png")==OK,"GPU frame capture")
	check(frames.size()>1,"real movement changes atlas gait")
	check(positions.size()>1 and positions[0].distance_to(positions[-1])>1.0,"visible form follows paid carrier")
	check(scene.field_views.has("world:"+id+":body"),"visible form allocated")
	check(carried,"actual paid carry lifts the visible rider onto the form")
	var before:=norm(w.snapshot())
	scene.camera.limit_left=-100000;scene.camera.limit_top=-100000;scene.camera.limit_right=100000;scene.camera.limit_bottom=100000
	scene.camera.global_position+=Vector2(2000,0);scene.camera.force_update_scroll()
	await process_frame;scene.sync_field_views()
	check(not scene.field_views.has("world:"+id+":body"),"offscreen form released")
	check(norm(w.snapshot())==before,"view never mutates ecology")
	scene.queue_free();await process_frame
	print("FORM_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
