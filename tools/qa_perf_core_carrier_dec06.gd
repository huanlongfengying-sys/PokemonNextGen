extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	w.motion_grid=w.SpatialMotion.grid_build(w)
	if not ClassDB.class_has_method("NextGenMotionNative","sweep_candidates"):print("NATIVE_NOT_LOADED");quit(1);return
	var rng:=RandomNumberGenerator.new();rng.seed=20261206
	var actors:Array=w.animals.values();var old_us:=0;var new_us:=0;var hits:=0
	for i in range(480):
		var a:Dictionary=actors[rng.randi_range(0,actors.size()-1)]
		var b:Dictionary=actors[rng.randi_range(0,actors.size()-1)]
		var center:Vector2=w.Motor.point(actors[rng.randi_range(0,actors.size()-1)])
		var f:=center+Vector2(rng.randf_range(-64,64),rng.randf_range(-64,64))
		var t:=center+Vector2(rng.randf_range(-64,64),rng.randf_range(-64,64))
		var shape:String=["net","ball","line","cloud"][i%4]
		var f3:=Vector3(f.x,f.y,rng.randf_range(0,100));var t3:=Vector3(t.x,t.y,rng.randf_range(0,100))
		w.set_meta("exact_native_carrier_candidates",false)
		var stamp:=Time.get_ticks_usec()
		var old:Array=[w.Realtime.Carrier.first_blocker(w,a,b,f,t,shape),w.Realtime.AirSkill.obstacle(w,a,b,f3,t3,shape),w.Realtime.AirSkill.blocked(w,a,b,f3,f3,t3,shape)]
		old_us+=Time.get_ticks_usec()-stamp
		w.set_meta("exact_native_carrier_candidates",true)
		stamp=Time.get_ticks_usec()
		var new:Array=[w.Realtime.Carrier.first_blocker(w,a,b,f,t,shape),w.Realtime.AirSkill.obstacle(w,a,b,f3,t3,shape),w.Realtime.AirSkill.blocked(w,a,b,f3,f3,t3,shape)]
		new_us+=Time.get_ticks_usec()-stamp
		if old!=new:print("CARRIER_NATIVE_DIFF ",i," ",old," ",new);quit(1);return
		if new[0]>=0 or not new[1].is_empty():hits+=1
	print("CARRIER_NATIVE_EXACT checks=1440 hits=",hits," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	w.motion_grid={}
	root.remove_child(game);game.free();quit(0 if hits>0 else 1)
