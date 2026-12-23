extends "res://tools/qa_perf_high_activity_dec06.gd"
## Real scene, ordinary ecology and optional legal high-activity admissions.
## Retain actual wall-clock debt and report measured speed, not the target.
func dispatch(w)->int:
	if OS.get_environment("ECOLOGY_QA_ORDERED")!="1":return super.dispatch(w)
	var requests:Array=[]
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or not w.visible_body(a) or a.attached!="" or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.duel_of(a.uid)!="" or w.Profiles.aquatic_resident(a):continue
		var p:Vector2i=w.pos(a.cell);var goals:Array=[]
		for d in w.DIRS:
			if w.walkable(p+d):goals.append(p+d)
		requests.append({"uid":a.uid,"goals":goals,"activity":"seek_play"})
	return w.Motor.queue_ground_ordered(w,requests).size()
func run()->void:
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if OS.get_environment("ECOLOGY_QA_CURRENT")!="1" and not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	var target:=float(OS.get_environment("ECOLOGY_QA_SPEED"))
	if target not in [1.0,3.0,5.0,10.0]:target=3.0
	var stress:=OS.get_environment("ECOLOGY_QA_STRESS")=="1"
	if stress and not "--keep-work-limits" in OS.get_cmdline_user_args():w.set_meta("work_limits_enabled",false)
	game.live_adaptive_budget_enabled=OS.get_environment("ECOLOGY_QA_ADAPTIVE")!="0"
	game.frame_profile_enabled=true;w.perf_collect=true;w.set_meta("detailed_perf",true)
	var admitted:=dispatch(w) if stress else 0
	var max_busy:=busy(w);var first:=Time.get_ticks_usec();var last:=first;var base:=fixed(w);var window:=first;var window_fixed:=base;var next_wave:=base+480
	var rates:Array=[];var frames:Array=[];var peak_debt:=0.0;var budget_sum:=0;var stages:Dictionary={};var total_profile:Dictionary={};var severe:=0;var slow:=0
	var duration:=maxf(20.0,float(OS.get_environment("ECOLOGY_QA_SECONDS")))
	game.set_ecology_speed(target);game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-first<int(duration*1000000.0):
		await process_frame
		var now:=Time.get_ticks_usec();var elapsed:=float(now-last)/1000.0;last=now
		frames.append(elapsed);budget_sum+=game.live_last_sim_budget_usec
		if elapsed>500:severe+=1
		if elapsed>100:slow+=1
		for k in game.frame_profile:stages[k]=int(stages.get(k,0))+int(game.frame_profile[k])
		if game.simulation_owner.active():continue
		peak_debt=maxf(peak_debt,w.rt_fraction);max_busy=maxi(max_busy,busy(w))
		for k in w.perf_times:total_profile[k]=int(total_profile.get(k,0))+int(w.perf_times[k])
		w.perf_times.clear()
		if stress and fixed(w)>=next_wave and not w.biology_pending():
			admitted+=dispatch(w);next_wave=fixed(w)+480;max_busy=maxi(max_busy,busy(w))
		if now-window>=5000000:
			rates.append(float(fixed(w)-window_fixed)*w.Motor.DT/(float(now-window)/1000000.0));window=now;window_fixed=fixed(w)
	game.ecology_clock_enabled=false
	game.simulation_finish();w=game.ecology
	if w.biology_pending():w.advance_biology()
	peak_debt=maxf(peak_debt,w.rt_fraction)
	frames.sort();var seconds:=float(Time.get_ticks_usec()-first)/1000000.0;var actual:float=float(fixed(w)-base)*w.Motor.DT/seconds
	var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)]
	print("MOTOR_DETAIL ",JSON.stringify({"target":target,"actual":actual,"seconds":seconds,"population":w.animals.size(),"stress":stress,"admitted":admitted,"max_motors":max_busy,"adaptive":game.live_adaptive_budget_enabled,"average_budget_ms":float(budget_sum)/maxi(1,frames.size())/1000.0,"fps":frames.size()/seconds,"p95_ms":p95,"p99_ms":frames[clampi(ceili(frames.size()*0.99)-1,0,frames.size()-1)],"max_ms":frames.back(),"over100":slow,"over500":severe,"debt":w.rt_fraction,"observed_peak_debt_lower_bound":peak_debt,"five_second_rates":rates,"remote_commits":game.region_background_commits,"remote_failures":game.region_background_failures,"frame_profile":stages,"world_profile":total_profile,"path_queries":w.path_queries,"path_cursor_hits":w.path_cursor_hits,"immediate_route_reuses":w.immediate_route_reuses,"native_path_full_retries":w.native_path_full_retries,"activity_queue_scans":w.activity_queue_scans,"combat_grid_refreshes":w.combat_grid_refreshes,"combat_grid_reuses":w.combat_grid_reuses,"route_links":w.totals.get("continuous_route_links",0)}))
	root.remove_child(game);game.free()
	var required:float=9.8 if target==10.0 else 4.95 if target==5.0 else 2.95 if target==3.0 else 0.98
	print("REQUESTED_SPEED_GATE target=",target," required=",required," met=",actual>=required)
	quit(0 if actual>=required and severe==0 and p95<=(33.3 if target==10.0 else 50.0) and (not stress or max_busy>=100) else 1)
