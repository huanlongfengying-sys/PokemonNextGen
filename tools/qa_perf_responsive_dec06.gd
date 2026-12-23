extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	if game.ecology==null:quit(1);return
	game.frame_profile_enabled=true
	if OS.get_environment("ECOLOGY_QA_SPAN")!="":game.ecology.native_ground_span_enabled=OS.get_environment("ECOLOGY_QA_SPAN")=="1"
	game.ecology.perf_collect=true
	var args:=OS.get_cmdline_user_args()
	if "--profile-detail" in args:game.ecology.set_meta("detailed_perf",true)
	if "--legacy-dig-route" in args:game.ecology.set_meta("shared_dig_route_inputs",false)
	if "--dig-context" in args:game.ecology.set_meta("shared_dig_context",OS.get_environment("ECOLOGY_QA_DIG_CONTEXT")!="0")
	game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
	var start:=Time.get_ticks_usec();var last:=start
	var base:int=game.fixed_clock_position()
	var frames:Array=[];var slow:=0;var severe:=0;var stages:Dictionary={};var peak:Dictionary={};var max_frame:=0.0
	var duration:=maxf(20.0,float(OS.get_environment("ECOLOGY_QA_SECONDS")))
	while Time.get_ticks_usec()-start<int(duration*1000000.0):
		await process_frame
		var now:=Time.get_ticks_usec();var elapsed:=float(now-last)/1000.0;last=now
		frames.append(elapsed)
		if elapsed>100.0:slow+=1
		if elapsed>500.0:severe+=1
		for k in game.frame_profile:stages[k]=maxi(int(stages.get(k,0)),int(game.frame_profile[k]))
		if elapsed>max_frame:
			max_frame=elapsed;peak=game.frame_profile.duplicate()
		if not game.simulation_owner.active() and elapsed>100.0:print("LONG_FRAME ms=",elapsed," stages_us=",JSON.stringify(game.frame_profile)," bio_us=",JSON.stringify(game.ecology.perf_times)," minute=",game.ecology.minute," bio_stage=",game.ecology.bio_stage," debt=",game.ecology.rt_fraction)
		if not game.simulation_owner.active():game.ecology.perf_times.clear()
	game.ecology_clock_enabled=false;game.simulation_finish()
	frames.sort()
	var actual:float=(game.fixed_clock_position()-base)*game.ecology.Motor.DT/(float(Time.get_ticks_usec()-start)/1000000.0)
	var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)]
	var p99:float=frames[clampi(ceili(frames.size()*0.99)-1,0,frames.size()-1)]
	print("RESPONSIVE_GPU ",JSON.stringify({"seconds":float(last-start)/1000000.0,"frames":frames.size(),"p95_ms":p95,"p99_ms":p99,"max_ms":max_frame,"over100":slow,"over500":severe,"actual":actual,"debt":game.ecology.rt_fraction,"population":game.ecology.animals.size(),"remote_commits":game.region_background_commits,"remote_failures":game.region_background_failures,"peak_stages_us":stages,"worst_frame_stages_us":peak}))
	root.remove_child(game);game.free()
	quit(0 if severe==0 and actual>=9.8 and p95<=33.3 else 1)
