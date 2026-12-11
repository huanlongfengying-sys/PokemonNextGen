extends "res://tools/qa_formal_live_speed_gpu.gd"
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.input_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	if not g.native_avatar.active():quit(1);return
	g.input_enabled=true;g.orbit_capture(true);g.orbit_set_pose(0.3,0.85)
	for i in range(5):await process_frame
	g.set_ecology_speed(10.0);g.ecology_clock_enabled=true
	var first:=Time.get_ticks_usec();var last:=first;var beginning:=fixed(w);var window:=first;var window_start:=beginning
	var times:Array=[];var rates:Array=[];var max_actors:=0;var error:=0.0
	while Time.get_ticks_usec()-first<20000000:
		var elapsed:=float(Time.get_ticks_usec()-first)/1000000.0
		g.orbit_set_pose(0.3+elapsed*0.7,0.85)
		await process_frame
		var now:=Time.get_ticks_usec();times.append(float(now-last)/1000.0);last=now
		max_actors=maxi(max_actors,g.ecology_view.actors.size())
		error=maxf(error,g.player.get_global_transform_with_canvas().origin.distance_to(root.get_visible_rect().size/2.0))
		if now-window>=2000000:
			var rate:float=(fixed(w)-window_start)/60.0/(float(now-window)/1000000.0)
			rates.append(rate);print("ORBIT_10X_WINDOW ",rate," minute=",w.minute," actors=",g.ecology_view.actors.size())
			window=now;window_start=fixed(w)
	g.ecology_clock_enabled=false
	var seconds:float=float(last-first)/1000000.0;times.sort()
	var actual:float=(fixed(w)-beginning)/60.0/seconds;var p95:=percentile(times,0.95);var min_rate:float=rates.min()
	print("ORBIT_10X_RESULT ",JSON.stringify({"actual":actual,"min_two_second_rate":min_rate,"p95_ms":p95,"max_ms":times.back(),"frames":times.size(),"seconds":seconds,"max_visible_actors":max_actors,"population":w.animals.size(),"center_error":error,"debt_seconds":w.rt_fraction}))
	root.remove_child(g);g.free();quit(0 if actual>=9.8 and min_rate>=9.5 and p95<=33.3 and max_actors>0 and error<1.0 else 1)
