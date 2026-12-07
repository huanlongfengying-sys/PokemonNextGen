extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void:call_deferred("run")
func make()->W:
	var w:=W.new();w.configure_kanto_test_profile(true);w.formal_predation_enabled=true;w.environment_enabled=true;w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;return w
func run()->void:
	if not ClassDB.class_exists("NextGenMotionNative"):GDExtensionManager.load_extension("res://runtime/native/ecology_motion/ecology_motion.gdextension")
	if not ClassDB.class_has_method("NextGenMotionNative","permits_batch"):print("BATCH_MISSING");quit(1);return
	var rng:=RandomNumberGenerator.new();rng.seed=600213
	var checks:=0
	for trial in range(160):
		var rows:=PackedVector3Array()
		var n:=32+trial%25
		for i in range(n):
			rows.append(Vector3(rng.randf_range(-250,250),rng.randf_range(-250,250),rng.randf_range(-20,60)))
			rows.append(Vector3(rng.randf_range(1,50),rng.randf_range(1,50),rng.randf_range(1,35)))
			var body:=Vector3(rng.randf_range(2,100),rng.randf_range(2,100),0)
			body.z=body.x*body.y*rng.randf_range(0.2,0.9);rows.append(body)
		var jobs:=PackedVector3Array();var expected:=0;var model:=rows.duplicate()
		for i in range(n):
			var f:=model[3*i];var t:=f+Vector3(rng.randf_range(-4,4),rng.randf_range(-4,4),rng.randf_range(-4,4))
			jobs.append(Vector3(i,0,0));jobs.append(t)
			var ok:bool=ClassDB.class_call_static("NextGenMotionNative","permits_index",model[3*i+2],model[3*i+1],f,t,model,i)
			if ok:expected|=1<<i;model[3*i]=t
		var result:Variant=ClassDB.class_call_static("NextGenMotionNative","permits_batch",rows,jobs)
		if result!=expected:print("BATCH_MATH_DIFF ",trial," expected=",expected," actual=",result);quit(1);return
		checks+=n
	print("BATCH_MATH_EXACT ",checks)
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	game.set_process(false)
	var admitted:=0
	for actor in w.animals.values():
		if not w.Profiles.mobile(actor) or not w.visible_body(actor) or actor.attached!="" or w.Profiles.aquatic_resident(actor):continue
		var cell:Vector2i=w.pos(actor.cell)
		for offset in w.DIRS:
			var q:Vector2i=cell+offset
			if w.walkable(q) and w.Motor.queue_ground(w,actor,q,"seek_play"):
				admitted+=1;break
	var s:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=make();var b:=make()
	if not a.restore(s.duplicate(true)) or not b.restore(s.duplicate(true)):print("BATCH_RESTORE_FAIL");quit(1);return
	a.native_batch_enabled=false
	b.native_batch_enabled=true
	var old:=0;var new:=0
	for i in range(4):
		var stamp:=Time.get_ticks_usec();a.advance_realtime(0.25);old+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec();b.advance_realtime(0.25);new+=Time.get_ticks_usec()-stamp
		var x:=a.snapshot();var y:=b.snapshot()
		if x!=y or a.rt_subtick!=b.rt_subtick:
			for k in x:
				if x[k]!=y.get(k):print("BATCH_WORLD_DIFF ",i," key=",k)
			quit(1);return
	print("BATCH_WORLD_EXACT admitted=",admitted," steps=60 calls=",b.native_batch_calls," proposals=",b.native_batch_proposals," accepted=",b.native_batch_accepted," baseline_ms=",old/1000.0," batch_ms=",new/1000.0)
	root.remove_child(game);game.free();quit(0 if admitted>=100 and b.native_batch_proposals>=100 and b.native_batch_accepted>0 else 1)
