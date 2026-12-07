extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void:call_deferred("run")
func make()->W:
	var w:=W.new();w.configure_kanto_test_profile(true);w.formal_predation_enabled=true;w.environment_enabled=true;w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;return w
func run()->void:
	if not ClassDB.class_exists("NextGenMotionNative"):GDExtensionManager.load_extension("res://runtime/native/ecology_motion/ecology_motion.gdextension")
	if not ClassDB.class_has_method("NextGenMotionNative","permits_index"):quit(1);return
	var rand:=RandomNumberGenerator.new();rand.seed=621240
	var math_checks:=0
	for trial in range(180):
		var rows:=PackedVector3Array()
		var n:=12+trial%20
		for i in range(n):
			var spread:=35.0 if trial%3==0 else 180.0
			rows.append(Vector3(rand.randf_range(-spread,spread),rand.randf_range(-spread,spread),rand.randf_range(-15,60)))
			rows.append(Vector3(rand.randf_range(1,45),rand.randf_range(1,45),rand.randf_range(1,20)))
			var body:=Vector3(rand.randf_range(2,90),rand.randf_range(2,90),0);body.z=body.x*body.y*rand.randf_range(0.15,0.95);rows.append(body)
		for i in range(n):
			var f:=rows[i*3];var t:=f+Vector3(rand.randf_range(-8,8),rand.randf_range(-8,8),rand.randf_range(-8,8))
			var ext:=rows[i*3+1];var own:=rows[i*3+2]
			var old_rows:=PackedVector3Array()
			for j in range(n):
				if i==j:continue
				var p:=rows[j*3];old_rows.append(p);old_rows.append(p);old_rows.append(p);old_rows.append(ext+rows[j*3+1]);old_rows.append(rows[j*3+2]);old_rows.append(Vector3.ZERO)
			var old:bool=ClassDB.class_call_static("NextGenMotionNative","permits",own,f,t,old_rows,true)
			var new:bool=ClassDB.class_call_static("NextGenMotionNative","permits_index",own,ext,f,t,rows,i)
			if old!=new:print("V4_INDEX_DIFF ",trial," ",i);quit(1);return
			math_checks+=1
	print("V4_INDEX_EXACT checks=",math_checks)
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	game.set_process(false)
	var rng:=RandomNumberGenerator.new();rng.seed=1230626
	var topology_checks:=0;var old_us:=0;var new_us:=0
	for i in range(1024):
		var p:=Vector2i(rng.randi_range(0,w.map_width-1),rng.randi_range(0,w.map_height-1))
		w.exact_topology_query_enabled=false
		var t:=Time.get_ticks_usec();var old:bool=w.Caves.clear_surface(w,p);old_us+=Time.get_ticks_usec()-t
		w.exact_topology_query_enabled=true
		t=Time.get_ticks_usec();var new:bool=w.Caves.clear_surface(w,p);new_us+=Time.get_ticks_usec()-t
		if old!=new:print("TOPOLOGY_DIFF ",p);quit(1);return
		topology_checks+=1
	print("TOPOLOGY_EXACT checks=",topology_checks," baseline_ms=",old_us/1000.0," optimized_ms=",new_us/1000.0)
	var land_checks:=0;old_us=0;new_us=0
	for a in w.animals.values():
		if not w.visible_body(a):continue
		var start:Vector2i=w.pos(a.cell)
		var t:=Time.get_ticks_usec();var ctx:Dictionary=w.SpatialMotion.landing_context(w,a);new_us+=Time.get_ticks_usec()-t
		if ctx.is_empty():print("LAND_CONTEXT_MISSING");quit(1);return
		for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(2,0),Vector2i(0,2)]:
			var p:=start+Vector2i(d)
			t=Time.get_ticks_usec();var old:bool=w.SpatialMotion.landing_clear(w,a,p);old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();var new:bool=w.SpatialMotion.landing_clear(w,a,p,ctx);new_us+=Time.get_ticks_usec()-t
			if old!=new:print("LAND_DIFF ",a.uid," ",p," ",old," ",new);quit(1);return
			land_checks+=1
	print("LAND_EXACT checks=",land_checks," baseline_ms=",old_us/1000.0," optimized_ms=",new_us/1000.0)
	var a:=make();var b:=make()
	var s:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	if not a.restore(s.duplicate(true)) or not b.restore(s.duplicate(true)):print("FOLLOW_RESTORE_FAIL");quit(1);return
	a.exact_topology_query_enabled=false;a.exact_landing_context_enabled=false;a.exact_combat_clock_queue_enabled=false;a.exact_fat_proxy_enabled=false
	var old_ms:=0;var new_ms:=0
	var peak_duels:=0
	for i in range(12):
		var stamp:=Time.get_ticks_usec();a.advance_realtime(2.0);old_ms+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec();b.advance_realtime(2.0);new_ms+=Time.get_ticks_usec()-stamp
		peak_duels=maxi(peak_duels,b.duels.size())
		var x:=a.snapshot();var y:=b.snapshot()
		if x!=y or a.rt_subtick!=b.rt_subtick:
			for k in x:
				if x[k]!=y.get(k):print("FOLLOW_DIFF checkpoint=",i," key=",k)
			quit(1);return
	print("FOLLOW_EXACT checkpoints=12 steps=1440 peak_duels=",peak_duels," baseline_ms=",old_ms/1000.0," optimized_ms=",new_ms/1000.0," topology_visits=",b.topology_query_visits," fat_hits=",b.fat_proxy_hits," fat_reinserts=",b.fat_proxy_reinserts)
	root.remove_child(game);game.free();quit(0 if peak_duels>0 else 1)
