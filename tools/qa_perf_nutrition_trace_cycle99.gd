extends SceneTree
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not Dense.prepare(game):root.remove_child(game);game.free();quit(2);return
	var w=game.ecology
	w.perf_collect=true;w.set_meta("detailed_perf",true)
	game.set_ecology_speed(10.0)
	var before:int=w.minute*96+w.rt_subtick
	var frames:Array=[];var totals:Dictionary={};var started:=Time.get_ticks_usec();var previous:=started
	game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-started<10000000:
		await process_frame
		var now:=Time.get_ticks_usec();frames.append(float(now-previous)/1000.0);previous=now
		for k in w.perf_times:totals[k]=int(totals.get(k,0))+int(w.perf_times[k])
		w.perf_times.clear()
	game.ecology_clock_enabled=false
	var elapsed:=float(Time.get_ticks_usec()-started)/1000000.0
	frames.sort()
	var after:int=w.minute*96+w.rt_subtick
	print("NUTRITION_TRACE_CYCLE99 ",JSON.stringify({"population":w.animals.size(),"seconds":elapsed,"actual":float(after-before)/96.0/elapsed,"minute":w.minute,"p95_ms":frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)],"p99_ms":frames[clampi(ceili(frames.size()*0.99)-1,0,frames.size()-1)],"max_ms":frames[-1],"times_us":totals}))
	root.remove_child(game);game.free();quit()
