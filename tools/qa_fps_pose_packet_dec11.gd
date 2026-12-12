extends SceneTree
func _initialize():call_deferred("run")
func set_mode(d,enabled:bool)->void:
	d.shared_pose_enabled=enabled
	for row in d.proxies.values():d.material_pose(row)
	d.solar.sync(d.proxies)
func capture(d)->Array:
	await process_frame;await RenderingServer.frame_post_draw
	return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
	g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(5):await process_frame
	g.set_process(false);g.set_physics_process(false)
	Engine.time_scale=0.000001
	var d=g.native_orbit_depth;var before:Dictionary=g.ecology.snapshot()
	# Isolate the projection packet from the separate native batch optimization.
	d.batch_enabled=false;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
	var old_us:=0;var new_us:=0;var tested:=0;var bad:=[0,0];var pixels:=[0,0]
	for i in range(12):
		var yaw:=float(i)*0.19;var pitch:float=[0.74,0.35,0.12][i%3]
		var images:Dictionary={};var prior_bad:Array=bad.duplicate()
		for mode in ([false,true] if i%2==0 else [true,false]):
			set_mode(d,mode)
			g.orbit_set_pose(yaw-0.035,pitch);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			g.orbit_set_pose(yaw,pitch)
			var t:=Time.get_ticks_usec()
			d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			if mode:new_us+=Time.get_ticks_usec()-t
			else:old_us+=Time.get_ticks_usec()-t
			images[mode]=await capture(d)
		for j in range(2):
			var a:Image=images[true][j];var b:Image=images[false][j]
			for y in range(0,a.get_height(),4):
				for x in range(0,a.get_width(),4):
					var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y)
					pixels[j]+=1
					if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad[j]+=1
			if i==0:a.save_png("res://qa_reports/pose_packet_"+str(j)+"_dec11.png")
		print("POSE_PAIR ",i," ",bad[0]-prior_bad[0]," ",bad[1]-prior_bad[1])
		tested+=1
	var same:bool=before==g.ecology.snapshot()
	print("POSE_PACKET_RESULT ",JSON.stringify({"pairs":tested,"bad":bad,"pixels":pixels,"old_us":old_us,"new_us":new_us,"snapshot_same":same}))
	Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if same and tested==12 and float(bad[0])/pixels[0]<0.001 and float(bad[1])/pixels[1]<0.001 else 1)

