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
	if OS.get_environment("HABITAT_OWNER_QA") in ["0","1"]:game.habitat_owner_mode_enabled=OS.get_environment("HABITAT_OWNER_QA")=="1"
	print("HABITAT_OWNER_MODE enabled=",game.habitat_owner_mode_enabled," override=",OS.get_environment("HABITAT_OWNER_QA"))
	root.add_child(game);await process_frame
	if OS.get_environment("ECOLOGY_QA_CURRENT")!="1" and not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	var target:=float(OS.get_environment("ECOLOGY_QA_SPEED"))
	if target not in [1.0,3.0,5.0,10.0]:target=3.0
	var stress:=OS.get_environment("ECOLOGY_QA_STRESS")=="1"
	if stress:w.set_meta("work_limits_enabled",false)
	game.live_adaptive_budget_enabled=OS.get_environment("ECOLOGY_QA_ADAPTIVE")!="0"
	game.frame_profile_enabled=true;w.perf_collect=true
	var admitted:=dispatch(w) if stress else 0
	var max_busy:=busy(w);var first:=Time.get_ticks_usec();var last:=first;var base:=fixed(w);var window:=first;var window_fixed:=base;var next_wave:=base+480
	var rates:Array=[];var frames:Array=[];var peak_debt:=0.0;var budget_sum:=0;var stages:Dictionary={};var total_profile:Dictionary={};var severe:=0;var slow:=0
	var duration:=maxf(20.0,float(OS.get_environment("ECOLOGY_QA_SECONDS")))
	game.set_ecology_speed(target);game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-first<int(duration*1000000.0):
		await process_frame
		var now:=Time.get_ticks_usec();var elapsed:=float(now-last)/1000.0;last=now
		frames.append(elapsed);budget_sum+=game.live_last_sim_budget_usec
		peak_debt=maxf(peak_debt,w.rt_fraction);max_busy=maxi(max_busy,busy(w))
		if elapsed>500:severe+=1
		if elapsed>100:slow+=1
		for k in game.frame_profile:stages[k]=int(stages.get(k,0))+int(game.frame_profile[k])
		for k in w.perf_times:total_profile[k]=int(total_profile.get(k,0))+int(w.perf_times[k])
		w.perf_times.clear()
		if stress and fixed(w)>=next_wave and not w.biology_pending():
			admitted+=dispatch(w);next_wave=fixed(w)+480;max_busy=maxi(max_busy,busy(w))
		if now-window>=5000000:
			rates.append((fixed(w)-window_fixed)/60.0/(float(now-window)/1000000.0));window=now;window_fixed=fixed(w)
	game.ecology_clock_enabled=false
	frames.sort();var seconds:=float(last-first)/1000000.0;var actual:float=(fixed(w)-base)/60.0/seconds
	var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)]
	print("RESTORE_SPEED ",JSON.stringify({"target":target,"actual":actual,"seconds":seconds,"population":w.total_population(),"active":w.animals.size(),"archived":w.habitat_records.size(),"habitat_groups":w.habitat_groups.size(),"habitat_events":w.habitat_group_events,"habitat_meals":w.habitat_meals,"habitat_drinks":w.habitat_drinks,"habitat_births":w.habitat_births,"habitat_admissions":w.habitat_admissions,"habitat_wakes":w.habitat_wakes,"stress":stress,"admitted":admitted,"max_motors":max_busy,"adaptive":game.live_adaptive_budget_enabled,"average_budget_ms":float(budget_sum)/maxi(1,frames.size())/1000.0,"fps":frames.size()/seconds,"p95_ms":p95,"p99_ms":frames[clampi(ceili(frames.size()*0.99)-1,0,frames.size()-1)],"max_ms":frames.back(),"over100":slow,"over500":severe,"debt":w.rt_fraction,"peak_debt":peak_debt,"five_second_rates":rates,"remote_commits":game.region_background_commits,"remote_failures":game.region_background_failures,"frame_profile":stages,"world_profile":total_profile}))
	if w.biology_pending():w.advance_biology()
	var saved:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var retained:bool=saved.animals.size()==w.total_population();var valid:bool=preload("res://runtime/ecology/ecology_kanto_region_session.gd").restore_native(str(w.get_meta("region_id","3,3")),saved)!=null;print("HABITAT_GPU_SAVE retained=",retained," restore=",valid)
	if not valid:
		var id:String=str(w.get_meta("region_id","3,3"))
		var session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
		var probe=preload("res://tools/qa_river_restore_probe_dec09.gd").new()
		probe.configure_kanto_test_profile(true)
		probe.set_meta("region_id",id);probe.set_meta("regional_migration_enabled",true)
		probe.formal_predation_enabled=true;probe.spatial_motion_enabled=true;probe.size_variation_enabled=true;probe.realtime_combat_enabled=true;probe.continuous_ground_enabled=true;probe.continuous_space_enabled=true
		probe.bird_family_enabled=true;probe.caves_enabled=true;probe.environment_enabled=true;probe.rodent_family_enabled=true
		var dims:Vector2i=session.Atlas.dimensions(id);probe.map_width=dims.x;probe.map_height=dims.y
		if id!=session.Atlas.ANCHOR:probe.set_meta("regional_climate",session.Atlas.tile(id))
		var file:=FileAccess.open("res://.motion-unification/migration-replan-dec09/failed-speed-"+str(int(target))+".json",FileAccess.WRITE)
		if file!=null:file.store_string(JSON.stringify(saved));file.close()
		print("RESTORE_PROBE_RESULT ",probe.restore(saved)," minute=",saved.minute," region=",id)
	root.remove_child(game);game.free()
	var required:float=9.8 if target==10.0 else 4.95 if target==5.0 else 2.95 if target==3.0 else 0.98
	print("REQUESTED_SPEED_GATE target=",target," required=",required," met=",actual>=required)
	quit(0 if retained and valid and actual>=required and severe==0 and p95<=(33.3 if target==10.0 else 50.0) and (not stress or max_busy>=100) else 1)
