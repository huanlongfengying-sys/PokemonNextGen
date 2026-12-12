extends SceneTree
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
	g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(6):await process_frame
	g.set_process(false);g.set_physics_process(false);Engine.time_scale=0.000001
	var v=g.ecology_view;var d=g.native_orbit_depth;var before:Dictionary=g.ecology.snapshot();var stats:Dictionary={};var captures:Dictionary={};var sections:Dictionary={}
	for mode in [false,true]:
		v.section_retention_enabled=mode;g.orbit_set_pose(0.0,0.74);v.reorient_view()
		var cells:int=v.terrain_cells_written;var rebuilt:int=v.orbit_mesh.rebuild_count;var elapsed:=0;var peak:=0
		var shots:Array=[];var states:Array=[]
		for i in range(36):
			g.orbit_set_pose(float(i)*TAU/18.0,0.74)
			var t:=Time.get_ticks_usec();v.refresh_sections();elapsed+=Time.get_ticks_usec()-t
			d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			peak=maxi(peak,v.loaded_sections.size())
			states.append(v.loaded_sections.duplicate())
			if i%6==0:
				await process_frame;await RenderingServer.frame_post_draw
				shots.append(d.buffer.get_texture().get_image())
		stats[mode]={"cells":v.terrain_cells_written-cells,"rebuilds":v.orbit_mesh.rebuild_count-rebuilt,"stream_us":elapsed,"peak_sections":peak};captures[mode]=shots;sections[mode]=states
	var bad:=0;var pixels:=0;var missing:=0
	for i in range(36):
		for k in sections[false][i]:
			if not sections[true][i].has(k):missing+=1
	for i in range(6):
		var a:Image=captures[false][i];var b:Image=captures[true][i]
		for y in range(0,a.get_height(),4):
			for x in range(0,a.get_width(),4):
				pixels+=1;var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y)
				if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad+=1
	var same:bool=before==g.ecology.snapshot()
	print("SECTION_RETENTION_RESULT ",JSON.stringify({"stats":stats,"missing":missing,"bad":bad,"pixels":pixels,"snapshot_same":same}))
	Engine.time_scale=1.0;root.remove_child(g);g.free();quit(0 if same and missing==0 and stats[true].cells<stats[false].cells and float(bad)/pixels<0.005 else 1)

