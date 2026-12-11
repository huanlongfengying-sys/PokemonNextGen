extends SceneTree
func _initialize()->void: call_deferred("run")
func run()->void:
	if DisplayServer.get_name()=="headless": quit(1); return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.input_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game): quit(1); return
	var w=game.ecology
	w.perf_collect=true; w.set_meta("detailed_perf",true)
	game.set_ecology_speed(10.0); game.ecology_clock_enabled=true
	var started:=Time.get_ticks_usec(); var times:Dictionary={}; var frames:=0
	while Time.get_ticks_usec()-started<5000000:
		await process_frame
		frames+=1
		for k in w.perf_times: times[k]=int(times.get(k,0))+int(w.perf_times[k])
		w.perf_times.clear()
	game.ecology_clock_enabled=false
	print("FOOD_PROFILE ",JSON.stringify({"frames":frames,"minute":w.minute,"times_us":times}))
	root.remove_child(game); game.free(); quit(0)
