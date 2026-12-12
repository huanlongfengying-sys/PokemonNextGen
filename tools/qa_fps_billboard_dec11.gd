extends SceneTree
func _initialize():call_deferred("run")
func image_pair(d,legacy:bool)->Image:
	var saved:Dictionary={}
	if legacy:
		for id in d.proxies:
			var row:Dictionary=d.proxies[id]
			if not row.params.get("billboard_local",false):continue
			var mesh:Mesh=row.node.mesh
			var arrays:Array=mesh.surface_get_arrays(0)
			var verts:=PackedVector3Array()
			for v in row.vertices:verts.append(d.pick_vertex(v,true,row))
			arrays[Mesh.ARRAY_VERTEX]=verts
			var old:=ArrayMesh.new();old.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			saved[id]=mesh;row.node.mesh=old;d.param(row,"billboard_local",false)
		if is_instance_valid(d.solar):d.solar.sync(d.proxies)
	await process_frame;await RenderingServer.frame_post_draw
	var im:Image=d.buffer.get_texture().get_image()
	for id in saved:
		var row:Dictionary=d.proxies[id];row.node.mesh=saved[id];d.param(row,"billboard_local",true)
	if not saved.is_empty() and is_instance_valid(d.solar):d.solar.sync(d.proxies)
	return im
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(5):await process_frame
	g.set_process(false);g.set_physics_process(false)
	var d=g.native_orbit_depth
	if not is_instance_valid(d) or not d.active:quit(2);return
	# Compare individual mesh buffers, not combined instance geometry.
	d.batch_enabled=false;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
	var before:Dictionary=g.ecology.snapshot()
	var previous:Dictionary={};var pairs:=0;var stable:=0;var changed:=0;var pixel_bad:=0;var pixels:=0;var buffers_bad:=0;var total_us:=0;var positions_changed:=0
	for i in range(12):
		g.orbit_set_pose(float(i)*0.19,[0.74,0.35,0.12][i%3])
		var t:=Time.get_ticks_usec();d.sync(g.region_surface_nodes,g.trainer_ball_flight);total_us+=Time.get_ticks_usec()-t
		var current:Dictionary={}
		for id in d.proxies:
			var row:Dictionary=d.proxies[id]
			if not row.params.get("billboard_local",false):continue
			var mesh:Mesh=row.node.mesh
			var verts:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			if verts!=row.vertices:buffers_bad+=1
			var info:Array=[mesh.get_instance_id(),row.vertices,row.uv,row.params.billboard_anchor]
			current[id]=info
			if previous.has(id):
				if previous[id][3]!=info[3]:positions_changed+=1
				if previous[id][1]==info[1] and previous[id][2]==info[2]:
					stable+=int(previous[id][0]==info[0]);changed+=int(previous[id][0]!=info[0])
		previous=current
		var a:Image;var b:Image
		if i%2==0:a=await image_pair(d,false);b=await image_pair(d,true)
		else:b=await image_pair(d,true);a=await image_pair(d,false)
		for py in range(0,a.get_height(),4):
			for px in range(0,a.get_width(),4):
				var x:=a.get_pixel(px,py);var y:=b.get_pixel(px,py);pixels+=1
				if absf(x.r-y.r)+absf(x.g-y.g)+absf(x.b-y.b)+absf(x.a-y.a)>0.08:pixel_bad+=1
		if i==0:
			a.save_png("res://qa_reports/fps_billboard_local_dec11.png");b.save_png("res://qa_reports/fps_billboard_reference_dec11.png")
		pairs+=1
	var same:bool=before==g.ecology.snapshot()
	var fraction:=float(pixel_bad)/maxi(1,pixels)
	print("LOCAL_BILLBOARD_RESULT ",JSON.stringify({"pairs":pairs,"stable_mesh":stable,"replaced_same_geometry":changed,"anchor_changes":positions_changed,"buffer_mismatch":buffers_bad,"image_delta":fraction,"sync_us":total_us,"snapshot_same":same}))
	root.remove_child(g);g.free();quit(0 if pairs==12 and stable>0 and changed==0 and positions_changed>0 and buffers_bad==0 and fraction<0.01 and same else 1)
