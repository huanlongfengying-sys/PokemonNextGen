extends "res://tools/qa_building_orbit_dec10.gd"
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;g.orbit_capture(true);g.orbit_set_pose(0.0,0.7)
	var id:=H.Atlas.key(H.Atlas.point(g.region_active)+Vector2i.RIGHT);var deadline:=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline and not g.region_terrain_prepared.has(id):await process_frame
	check(g.region_terrain_prepared.has(id),"actual background preparation of unseen eastern region")
	if not g.region_terrain_prepared.has(id):root.remove_child(g);g.free();result();return
	var payload:Dictionary=g.region_terrain_prepared[id];var before:Dictionary=w.snapshot()
	check(not g.region_dormant.has(id),"static prefetch does not create an ecological owner")
	check(not g.region_surface_nodes.has(id),"static prefetch does not create offscreen visual actors or mesh")
	var edge:=Vector2i(-1,-1)
	for y in range(w.map_height/2-20,w.map_height/2+20):
		for x in range(w.map_width-4,w.map_width-1):
			if stand(g,Vector2i(x,y)):edge=g.cell;break
		if edge.x>=0:break
	check(edge.x>=0,"native eastern edge")
	if edge.x>=0:
		g.orbit_set_pose(-PI/2.0,0.12);g.region_surface_clock=0.0
		g.frame_profile_enabled=true;var start:=Time.get_ticks_msec()
		# run() resumed on process_frame, before the formal scene's _process.
		# The first post_draw after the request is the actual first frame;
		# waiting for another process_frame first measures a second frame.
		await RenderingServer.frame_post_draw
		var gpu:=Time.get_ticks_msec()-start
		var cpu:=ceili(float(g.frame_profile.get("region_surface",0))/1000.0)
		var strip:Variant=g.region_surface_nodes.get(id)
		var submitted:=0
		if is_instance_valid(strip):
			for node in strip.mesh.get_children():
				if g.native_orbit_depth.proxies.has(node.get_instance_id()):submitted+=1
		var im:Image=g.native_orbit_depth.buffer.get_texture().get_image()
		print("PREFETCH_EDGE cpu_ms=",cpu," first_draw_ms=",gpu," prepared=",g.region_terrain_prepared.size()," submitted=",submitted," image=",im.get_size())
		check(is_instance_valid(strip) and strip.mesh.triangles>0,"prepared real terrain submitted")
		check(gpu<250 and submitted>0 and not im.is_empty(),"prepared region first draw under 250ms")
		check(g.region_surface_cache.get(id,{}).get("payload",{}).get("heights","")==payload.heights,"prepared height bytes preserved")
		await shot("region_prefetch_dec11")
	check(g.region_terrain_prepared.size()<=8,"bounded eight-neighbor static cache")
	print("REGION_PREFETCH_RESULT ",count-failed,"/",count);root.remove_child(g);g.free();result()
