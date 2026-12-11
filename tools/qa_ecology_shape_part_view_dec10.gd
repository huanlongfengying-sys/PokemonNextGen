extends "res://tools/qa_ecology_shape_support_dec10.gd"
func run()->void:
	var w:=fixture()
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var raw:Dictionary={"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":10,"parts":{"wing":[2,180],"hand":[2,160],"tail":[1,150]}}}
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	check(P.configure(w,a,raw),"actual composed shape program")
	b.cell=w.xy(point(w)+Vector2i(2,0))
	var s:=start(w,a,b);check(not s.is_empty(),"real morph spar")
	if s.is_empty():quit(1);return
	for i in range(350):
		w.advance_realtime(Motor.DT)
		if a.has("body_shape"):break
	check(a.has("body_shape") and w.Profiles.temporary_lift(a),"paid new limbs and lift")
	if not a.has("body_shape"):quit(1);return
	Combat.finish(w,s.id,"interrupted")
	w.continuous_ground_enabled=true;w.continuous_space_enabled=true
	for i in range(12):Motor.move_air(w,a,Motor.point3(w,a)+Vector3(0,0,3.0))
	check(Motor.point3(w,a).z>=36.0,"actual temporary-wing flight")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w;scene.save_enabled=false;scene.simulation_enabled=false;scene.player_cell=w.pos(a.cell)
	root.add_child(scene);await process_frame
	scene.set_process(false);scene.camera.zoom=Vector2(3.0,3.0);scene.camera.force_update_scroll()
	await process_frame
	scene.sync_actors(false);scene.sync_realtime_actors();scene.animate_actors(Motor.DT)
	var node:Node2D=scene.actors.get(a.uid)
	check(node!=null,"actual morphed body rendered")
	if node==null:quit(1);return
	var parts:Node2D=node.get_node_or_null("ShapeParts")
	check(parts!=null and parts.get_child_count()==5,"one view per paid component")
	if parts==null:quit(1);return
	var all_art:=true
	for role in scene.ConstructView.PART_ART:
		all_art=all_art and scene.ConstructView.part_texture(scene.animator,role,node.get_node("Sprite"))!=null
	check(all_art,"every anatomical role has real donor art")
	var wing:Sprite2D=parts.get_node_or_null("wing_0")
	check(wing!=null and wing.texture!=null,"original wing pixels")
	if wing==null:quit(1);return
	var angle:=wing.rotation
	var before:=norm(w.snapshot())
	for i in range(12):scene.animate_actors(Motor.DT)
	check(absf(wing.rotation-angle)>0.05,"actual wing pose articulates during flight")
	check(norm(w.snapshot())==before,"animation is presentation only")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://.motion-unification/construct-parts-flight-dec10.png")==OK,"GPU flight capture")
	scene.camera.limit_left=-100000;scene.camera.limit_top=-100000;scene.camera.limit_right=100000;scene.camera.limit_bottom=100000
	scene.camera.global_position+=Vector2(2000,0);scene.camera.force_update_scroll()
	await process_frame
	scene.refresh_actor_visibility()
	check(not scene.actors.has(a.uid) and not node.has_node("ShapeParts"),"offscreen temporary limbs released")
	w.minute=int(a.body_shape.until)
	for i in range(300):
		if not a.has("rt_air"):break
		Motor.recover_air(w,a)
	check(RT.Morph.try_restore(w,a) and not a.has("body_shape"),"native landing and morph expiry")
	check(clone(w)!=null,"restore after flight and visual cleanup")
	scene.queue_free();await process_frame
	print("SHAPE_PART_VIEW_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
