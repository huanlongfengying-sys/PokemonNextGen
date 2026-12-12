extends SceneTree
func _initialize():call_deferred("run")
func shot(d)->Array:
	await process_frame;await RenderingServer.frame_post_draw
	await process_frame;await RenderingServer.frame_post_draw
	return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image(),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
	g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(8):await process_frame
	g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
	var d=g.native_orbit_depth;var before:Dictionary=g.ecology.snapshot()
	var bad:=[0,0];var pixels:=[0,0];var old_draws:=0;var new_draws:=0;var counts:=0;var groups:=0;var old_us:=0;var new_us:=0;var pick_count:=0;var pick_bad:=0;var direct_records:=0;var duplicate_gpu:=0
	for i in range(12):
		g.orbit_set_pose(float(i)*0.31,[0.74,0.35,0.12][i%3])
		var captures:Dictionary={}
		for mode in ([false,true] if i%2==0 else [true,false]):
			d.batch_enabled=mode;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			var t:=Time.get_ticks_usec();d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			if mode:
				new_us+=Time.get_ticks_usec()-t;counts+=d.batch.instances;groups+=d.batch.draws
				for id in d.proxies:
					var row:Dictionary=d.proxies[id]
					if not row.batched:continue
					direct_records+=1
					if row.node!=null or row.material!=null or d.solar.casters.has(id):duplicate_gpu+=1
			else:old_us+=Time.get_ticks_usec()-t
			captures[mode]=await shot(d)
			if mode:new_draws+=int(captures[mode][2])
			else:old_draws+=int(captures[mode][2])
		for j in range(2):
			var a:Image=captures[false][j];var b:Image=captures[true][j];var errors:=0
			for y in range(0,a.get_height(),4):
				for x in range(0,a.get_width(),4):
					var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);pixels[j]+=1
					if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad[j]+=1;errors+=1
			if i==0:
				a.save_png("res://qa_reports/multimesh_reference_"+str(j)+"_dec11.png")
				b.save_png("res://qa_reports/multimesh_native_"+str(j)+"_dec11.png")
			print("BATCH_PIXEL ",i," ",j," ",errors)
		# Sample actual visible opaque batched resource centers. Compare GPU
		# pixels and hit ownership with the unchanged reference path.
		if i%4==0:
			d.batch_enabled=true;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			var samples:Array=[];var attempts:=0
			for row in d.proxies.values():
				if not row.get("batched",false):continue
				var parent:Node=row.source.get_parent()
				if not parent.has_meta("depth_target"):continue
				var owner:Dictionary=parent.get_meta("depth_target")
				if not owner.has("resource"):continue
				var v:Vector3=d.pick_vertex((row.vertices[0]+row.vertices[2])*0.5,true,row)
				var pt:Vector2=d.transform_to_screen*Vector2(v.x,v.y)
				var pixel:=Vector2i(pt.floor());var image:Image=captures[true][0]
				if not Rect2i(Vector2i.ZERO,image.get_size()).has_point(pixel):continue
				attempts+=1
				var hit:Dictionary=d.pick(pt)
				if hit.get("resource","")==owner.resource:samples.append([pt,pixel,owner.resource])
				if samples.size()>=4 or attempts>=18:break
			d.batch_enabled=false;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			for sample in samples:
				var hit:Dictionary=d.pick(sample[0]);var a:Color=captures[false][0].get_pixelv(sample[1]);var b:Color=captures[true][0].get_pixelv(sample[1])
				pick_count+=1
				if hit.get("resource","")!=sample[2] or absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)+absf(a.a-b.a)>0.08:pick_bad+=1
	var same:bool=before==g.ecology.snapshot()
	print("MULTIMESH_RESULT ",JSON.stringify({"bad":bad,"pixels":pixels,"old_draws":old_draws,"new_draws":new_draws,"instances":counts,"groups":groups,"old_us":old_us,"new_us":new_us,"snapshot_same":same,"pick_count":pick_count,"pick_bad":pick_bad,"direct_records":direct_records,"duplicate_gpu":duplicate_gpu}))
	Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if same and counts>0 and direct_records==counts and duplicate_gpu==0 and pick_count>0 and pick_bad==0 and new_draws<old_draws and float(bad[0])/pixels[0]<0.001 and float(bad[1])/pixels[1]<0.001 else 1)

