extends SceneTree
func _initialize():call_deferred("run")
func mesh_ids(d)->Dictionary:
	var ids:Dictionary={}
	for k in d.proxies:
		var row:Dictionary=d.proxies[k]
		if row.node is MeshInstance3D and row.node.mesh!=null:ids[k]=row.node.mesh.get_instance_id()
	return ids
func invalidate(d)->void:
	for row in d.proxies.values():
		row.dynamic_vertex=false;row.params.clear();row.pose_revision=-1
func inspect_buffers(d)->int:
	var bad:=0
	for row in d.proxies.values():
		if not row.get("dynamic_vertex",false):continue
		var mesh:Mesh=row.node.mesh
		var actual:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		if actual!=row.vertices:bad+=1
	return bad
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(4):await process_frame
	g.set_process(false);g.set_physics_process(false)
	var d=g.native_orbit_depth;d.batch_enabled=false;d.sync(g.region_surface_nodes,g.trainer_ball_flight)
	var before:Dictionary=g.ecology.snapshot()
	var stats:Dictionary={"cached":{"replaced":0,"time":0},"rebuild":{"replaced":0,"time":0}}
	var bad:=0;var delta:=0;var pixels:=0
	for i in range(12):
		var a:=float(i)*0.07;var b:=a+0.045
		var images:Dictionary={}
		for mode in (["cached","rebuild"] if i%2==0 else ["rebuild","cached"]):
			g.orbit_set_pose(a,0.74);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			if mode=="rebuild":invalidate(d)
			var old:=mesh_ids(d);var t:=Time.get_ticks_usec()
			g.orbit_set_pose(b,0.74);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			stats[mode].time+=Time.get_ticks_usec()-t
			var now:=mesh_ids(d)
			for k in now:
				if old.has(k) and old[k]!=now[k]:stats[mode].replaced+=1
			bad+=inspect_buffers(d)
			await process_frame;await RenderingServer.frame_post_draw
			images[mode]=d.buffer.get_texture().get_image()
		var x:Image=images.cached;var y:Image=images.rebuild
		for py in range(0,x.get_height(),4):
			for px in range(0,x.get_width(),4):
				var c:=x.get_pixel(px,py);var e:=y.get_pixel(px,py);pixels+=1
				if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:delta+=1
		if i==0:
			x.save_png("res://qa_reports/fps_depth_cached_dec11.png");y.save_png("res://qa_reports/fps_depth_rebuild_dec11.png")
	var unchanged:bool=before==g.ecology.snapshot()
	print("DEPTH_CACHE_RESULT ",JSON.stringify({"stats":stats,"buffer_mismatch":bad,"image_delta":float(delta)/maxi(1,pixels),"snapshot_same":unchanged,"samples":12,"proxies":d.proxies.size()}))
	root.remove_child(g);g.free();quit(0 if bad==0 and unchanged and stats.cached.replaced<stats.rebuild.replaced and float(delta)/maxi(1,pixels)<0.01 else 1)
