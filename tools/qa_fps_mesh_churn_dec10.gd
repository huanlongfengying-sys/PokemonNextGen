extends SceneTree
func _initialize():call_deferred("run")
func meshes(d)->Dictionary:
	var ids:Dictionary={}
	for k in d.proxies:
		var row:Dictionary=d.proxies[k]
		if row.node is MeshInstance3D and row.node.mesh!=null:ids[k]=row.node.mesh.get_instance_id()
	return ids
func case_run(g,rotate:bool)->void:
	var d=g.native_orbit_depth
	var pose_us:=0;var sync_us:=0;var changed:=0;var admitted:=0;var removed:=0;var draw:=0;var max_draw:=0
	for i in range(60):
		await process_frame
		var old:=meshes(d)
		var t:=Time.get_ticks_usec()
		if rotate:g.orbit_set_pose(float(i)*0.012,0.74)
		pose_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();d.sync(g.region_surface_nodes,g.trainer_ball_flight);sync_us+=Time.get_ticks_usec()-t
		var new:=meshes(d)
		for k in new:
			if not old.has(k):admitted+=1
			elif old[k]!=new[k]:changed+=1
		for k in old:
			if not new.has(k):removed+=1
		var calls:=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		draw+=calls;max_draw=maxi(max_draw,calls)
	print("MESH_CHURN ",JSON.stringify({"rotate":rotate,"frames":60,"pose_ms_avg":pose_us/60000.0,"depth_ms_avg":sync_us/60000.0,"meshes_replaced":changed,"new_proxies":admitted,"removed_proxies":removed,"draw_calls_avg":draw/60.0,"draw_calls_max":max_draw,"proxies":d.proxies.size(),"casters":d.solar.casters.size()}))
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(8):await process_frame
	if not is_instance_valid(g.native_orbit_depth) or not g.native_orbit_depth.active:quit(2);return
	g.set_process(false)
	await case_run(g,false)
	await case_run(g,true)
	quit()
