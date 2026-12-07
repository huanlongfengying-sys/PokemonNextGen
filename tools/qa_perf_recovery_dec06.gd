extends SceneTree
const Stress=preload("res://tools/qa_perf_high_activity_dec06.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void:call_deferred("run")
func make()->W:
	var w:=W.new();w.configure_kanto_test_profile(true);w.formal_predation_enabled=true;w.environment_enabled=true;w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;return w
func run()->void:
	if not ClassDB.class_exists("NextGenMotionNative"):GDExtensionManager.load_extension("res://runtime/native/ecology_motion/ecology_motion.gdextension")
	if not ClassDB.class_has_method("NextGenMotionNative","permits_index_local"):quit(1);return
	var rng:=RandomNumberGenerator.new();rng.seed=62126
	var checks:=0;var old_us:=0;var new_us:=0
	for trial in range(80):
		var rows:=PackedVector3Array()
		var n:=296
		var spread:=80.0 if trial%3==0 else 3000.0
		for i in range(n):
			rows.append(Vector3(rng.randf_range(-spread,spread),rng.randf_range(-spread,spread),rng.randf_range(-20,240)))
			rows.append(Vector3(rng.randf_range(1,75),rng.randf_range(1,75),rng.randf_range(1,40)))
			var body:=Vector3(rng.randf_range(2,150),rng.randf_range(2,150),0);body.z=body.x*body.y*rng.randf_range(0.15,0.95);rows.append(body)
		for i in range(40):
			var f:=rows[i*3];var t:=f+Vector3(rng.randf_range(-8,8),rng.randf_range(-8,8),rng.randf_range(-8,8))
			var ext:=rows[i*3+1];var own:=rows[i*3+2]
			var stamp:=Time.get_ticks_usec()
			var old:bool=ClassDB.class_call_static("NextGenMotionNative","permits_index",own,ext,f,t,rows,i);old_us+=Time.get_ticks_usec()-stamp
			stamp=Time.get_ticks_usec()
			var new:bool=ClassDB.class_call_static("NextGenMotionNative","permits_index_local",own,ext,f,t,rows,i);new_us+=Time.get_ticks_usec()-stamp
			if old!=new:print("LOCAL_DIFF ",trial," ",i);quit(1);return
			checks+=1
	print("LOCAL_EXACT checks=",checks," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	game.set_process(false)
	var stress:=Stress.new()
	var stamp:=Time.get_ticks_usec()
	var admitted:=stress.dispatch(w)
	print("DISPATCH admitted=",admitted," ms=",(Time.get_ticks_usec()-stamp)/1000.0," resources=",w.resources.size()," map=",w.map_width,"x",w.map_height)
	var s:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=make();var b:=make()
	if not a.restore(s.duplicate(true)) or not b.restore(s.duplicate(true)):print("RESTORE_FAIL");quit(1);return
	a.set_meta("native_local_index",false);b.set_meta("native_local_index",true)
	old_us=0;new_us=0
	for i in range(20):
		a.perf_collect=true;b.perf_collect=true;a.perf_times.clear();b.perf_times.clear()
		stamp=Time.get_ticks_usec();a.advance_realtime(0.5);var old:=Time.get_ticks_usec()-stamp;old_us+=old
		stamp=Time.get_ticks_usec();b.advance_realtime(0.5);var new:=Time.get_ticks_usec()-stamp;new_us+=new
		if a.snapshot()!=b.snapshot() or a.rt_subtick!=b.rt_subtick:print("STRESS_DIFF ",i);quit(1);return
		print("STRESS_PAIR ",JSON.stringify({"i":i,"minute":b.minute,"motors":stress.busy(b),"duels":b.duels.size(),"old_us":old,"new_us":new,"old_sections":a.perf_times,"new_sections":b.perf_times}))
	print("STRESS_EXACT steps=600 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," native_queries=",b.native_index_queries)
	stress.free();root.remove_child(game);game.free();quit()
