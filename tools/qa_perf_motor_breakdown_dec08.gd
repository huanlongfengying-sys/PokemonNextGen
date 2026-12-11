extends "res://tools/qa_perf_high_activity_dec06.gd"
## Short, transient diagnostic on the production scene and explicit dense load.
## It never advances a separate save or changes the production work limit.
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(2);return
	var w=game.ecology
	w.set_meta("work_limits_enabled",false)
	w.set_meta("detailed_perf",true)
	w.perf_collect=true
	var admitted:=dispatch(w)
	var first:=Time.get_ticks_usec();var base:=fixed(w);var next_wave:=base+480
	var max_motors:=busy(w);var profile:Dictionary={};var frames:Array=[];var last:=first
	game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-first<8000000:
		await process_frame
		var now:=Time.get_ticks_usec();frames.append(float(now-last)/1000.0);last=now
		max_motors=maxi(max_motors,busy(w))
		for key in w.perf_times:profile[key]=int(profile.get(key,0))+int(w.perf_times[key])
		w.perf_times.clear()
		if fixed(w)>=next_wave and not w.biology_pending():
			admitted+=dispatch(w);next_wave=fixed(w)+480
	game.ecology_clock_enabled=false
	frames.sort()
	print("MOTOR_BREAKDOWN ",JSON.stringify({"seconds":float(last-first)/1000000.0,"actual":float(fixed(w)-base)/60.0/(float(last-first)/1000000.0),"population":w.animals.size(),"admitted":admitted,"max_motors":max_motors,"p95_ms":frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)],"max_ms":frames.back(),"debt":w.rt_fraction,"profile_us":profile}))
	root.remove_child(game);game.free();quit(0)
