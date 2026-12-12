extends SceneTree
func _initialize():call_deferred("run")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74)
	g.ensure_climate_weather();g.refresh_climate_visual()
	g.set_process(false)
	var rain=g.climate_rain
	var region:=Rect2i(0,0,w.map_width,w.map_height)
	var before:Dictionary=w.snapshot()
	for kind in ["rain","storm"]:
		rain.configure(w,g.camera,kind,0.2,region)
		rain.set_process(false);rain.rng.seed=76291
		var start_hits:int=rain.ground_hits+rain.water_hits+rain.roof_hits
		var elapsed:=0;var drops:=0;var hits:=0;var spray:=0;var peak:=0
		for i in range(180):
			var t:=Time.get_ticks_usec()
			rain._process(1.0/60.0)
			elapsed+=Time.get_ticks_usec()-t
			drops+=rain.last_drops;hits+=rain.last_ground+rain.last_water;spray+=rain.last_spray
			peak=maxi(peak,rain.impacts.size())
		print("RAIN_PROFILE ",JSON.stringify({"weather":kind,"cpu_ms":elapsed/180000.0,"drops":drops/180.0,"impacts":hits/180.0,"spray":spray/180.0,"peak":peak,"landed_effects":rain.ground_hits+rain.water_hits+rain.roof_hits-start_hits,"capacity":rain.MAX_HITS}))
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/fps_rain_"+kind+"_"+str(rain.MAX_HITS)+".png")
	var same:bool=before==w.snapshot()
	rain.configure(w,g.camera,"clear",0.0,region)
	var cleared:bool=rain.drop_mesh.multimesh.visible_instance_count==0 and rain.spray_mesh.multimesh.visible_instance_count==0
	print("RAIN_INVARIANTS snapshot=",same," cleared=",cleared)
	quit(0 if same and cleared else 1)
