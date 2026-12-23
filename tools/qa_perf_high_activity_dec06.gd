extends SceneTree
## Explicit stress workload, same formal world and paid physical motors.
## Test only: no saves, no teleports, no injected speed or skipped steps.
func _initialize()->void:call_deferred("run")
func fixed(w)->int:return int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
func busy(w)->int:
	var n:=0
	for a in w.animals.values():
		if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.cave_motion_active(a):n+=1
	return n
func dispatch(w)->int:
	var started:=0
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or not w.visible_body(a) or a.attached!="" or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.duel_of(a.uid)!="" or w.Profiles.aquatic_resident(a):continue
		var p:Vector2i=w.pos(a.cell)
		for d in w.DIRS:
			var q:Vector2i=p+d
			if w.walkable(q) and w.Motor.queue_ground(w,a,q,"seek_play"):
				started+=1;break
	return started
func run()->void:
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if OS.get_environment("ECOLOGY_QA_CURRENT")!="1" and not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	if OS.get_environment("ECOLOGY_QA_CURRENT")!="1":game.habitat_owner_mode_enabled=false
	var w=game.ecology
	w.set_meta("work_limits_enabled",false)
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	if OS.get_environment("ECOLOGY_QA_BATCH")=="0":w.native_batch_enabled=false
	elif OS.get_environment("ECOLOGY_QA_BATCH")=="1":w.native_batch_enabled=true
	if OS.get_environment("ECOLOGY_QA_LOCAL")!="":w.set_meta("native_local_index",OS.get_environment("ECOLOGY_QA_LOCAL")=="1")
	if OS.get_environment("ECOLOGY_QA_REMOTE_ASYNC")!="":game.region_async_enabled=OS.get_environment("ECOLOGY_QA_REMOTE_ASYNC")=="1"
	if OS.get_environment("ECOLOGY_QA_SPAN")!="":w.native_ground_span_enabled=OS.get_environment("ECOLOGY_QA_SPAN")=="1"
	game.orbit_set_pose(0.0,0.74)
	for warm_frame in range(8):await process_frame
	w.perf_collect=true;game.frame_profile_enabled=true
	var dispatch_stamp:=Time.get_ticks_usec()
	var admitted:=dispatch(w)
	var dispatch_us:=Time.get_ticks_usec()-dispatch_stamp
	var max_busy:=busy(w);var first:=Time.get_ticks_usec();var last:=first;var base:=fixed(w);var window:=first;var window_fixed:=base;var waves:=1;var next_wave:=base+480
	var last_probe:=first;var rates:Array=[];var frames:Array=[]
	game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-first<20000000:
		await process_frame
		var now:=Time.get_ticks_usec();frames.append(float(now-last)/1000.0);last=now
		if frames.back()>100:print("HIGH_SLOW ",frames.back(),game.frame_profile)
		if game.simulation_owner.active():
			if now-window<2000000 and now-last_probe<100000:continue
			if not game.simulation_try_acquire():continue
			last_probe=now
		max_busy=maxi(max_busy,busy(w))
		if fixed(w)>=next_wave and not w.biology_pending():
			dispatch_stamp=Time.get_ticks_usec()
			admitted+=dispatch(w);dispatch_us+=Time.get_ticks_usec()-dispatch_stamp;waves+=1;next_wave=fixed(w)+480;max_busy=maxi(max_busy,busy(w))
		if now-window>=2000000:
			rates.append((fixed(w)-window_fixed)/60.0/(float(now-window)/1000000.0));window=now;window_fixed=fixed(w)
	game.ecology_clock_enabled=false;game.simulation_finish()
	frames.sort();var elapsed:=float(Time.get_ticks_usec()-first)/1000000.0;var actual:float=(fixed(w)-base)/60.0/elapsed
	var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)]
	var min_rate:float=rates.min() if not rates.is_empty() else 0.0
	var p99:float=frames[clampi(ceili(frames.size()*0.99)-1,0,frames.size()-1)]
	var slow:=0;var severe:=0
	for ms in frames:
		if ms>100.0:slow+=1
		if ms>500.0:severe+=1
	print("ACTIVE_COST ",JSON.stringify(w.perf_times))
	print("HIGH_ACTIVITY ",JSON.stringify({"population":w.animals.size(),"admitted_moves":admitted,"waves":waves,"max_motors":max_busy,"actual":actual,"min_two_second_rate":min_rate,"p95_ms":p95,"p99_ms":p99,"max_ms":frames.back(),"over100":slow,"over500":severe,"debt_seconds":w.rt_fraction,"elapsed":elapsed,"batch_enabled":w.native_batch_enabled,"batch_calls":w.native_batch_calls,"batch_proposals":w.native_batch_proposals,"batch_accepted":w.native_batch_accepted,"local_index":w.get_meta("native_local_index",false),"dispatch_ms":dispatch_us/1000.0,"remote_async":game.region_async_enabled,"remote_commits":game.region_background_commits,"remote_failures":game.region_background_failures,"remote_setup_ms":game.region_background_setup_usec/1000.0,"native_span":w.native_ground_span_enabled,"span_calls":w.native_ground_span_calls,"span_steps":w.native_ground_span_steps,"span_actor_steps":w.native_ground_span_actor_steps,"queue_scans":w.activity_queue_scans,"queue_merges":w.activity_queue_battle_merges,"timer_steps":w.timer_steps_batched}))
	root.remove_child(game);game.free();quit(0 if w.animals.size()>=296 and max_busy>=100 and actual>=9.8 and min_rate>=9.5 and p95<=33.3 else 1)
