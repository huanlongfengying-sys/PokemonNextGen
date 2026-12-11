extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");u.learn_move("GUST");actor.merge(u.state,true)
	var raw:=recipe("tether")
	raw.delivery.construct.width=8;raw.delivery.construct.bend=45;raw.delivery.construct.length=128
	raw.delivery.interval=16
	raw.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":100}]
	check(P.configure(w,a,raw),"real tether recipe")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"native opponent")
	var s:=start(w,a,b);check(not s.is_empty(),"native combat")
	if s.is_empty():quit(1);return
	var id:=wait_field(w,a,s);check(id!="","actual paid tether")
	if id=="":quit(1);return
	for i in range(10):w.advance_realtime(Motor.DT)
	if not w.world_fields.has(id):check(false,"tether alive for rendering");quit(1);return
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w;scene.save_enabled=false;scene.simulation_enabled=false;scene.player_cell=w.pos(a.cell)
	root.add_child(scene);await process_frame
	scene.set_process(false);scene.camera.zoom=Vector2(3.0,3.0);scene.camera.force_update_scroll()
	await process_frame
	scene.sync_actors(false);scene.sync_field_views()
	await RenderingServer.frame_post_draw
	var keys:Array=scene.field_views.keys().filter(func(k):return str(k).begins_with("world:"+id+":segment:"))
	check(keys.size()>=2,"visible segmented native construct")
	check(keys.all(func(k):return scene.field_views[k].visible and scene.field_views[k].texture!=null),"real local donor textures on segments")
	check(scene.actors.has(a.uid) and scene.actors.has(b.uid),"actual Pokemon in shot")
	var im:=root.get_texture().get_image()
	check(im!=null and not im.is_empty() and im.save_png("res://.motion-unification/construct-gpu-dec10.png")==OK,"GPU framebuffer capture")
	var before:=norm(w.snapshot())
	scene.camera.limit_left=-100000;scene.camera.limit_top=-100000;scene.camera.limit_right=100000;scene.camera.limit_bottom=100000
	scene.camera.global_position+=Vector2(2000,0);scene.camera.force_update_scroll()
	await process_frame
	scene.sync_field_views()
	check(not scene.field_views.keys().any(func(k):return str(k).begins_with("world:"+id+":segment:")),"offscreen segments released")
	check(norm(w.snapshot())==before,"rendering does not mutate ecology")
	scene.queue_free();await process_frame
	print("GPU_CONSTRUCT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
