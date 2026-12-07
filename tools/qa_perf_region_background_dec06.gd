extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if game.ecology==null or game.ecology.animals.size()!=296 or not game.region_worker.available():print("REMOTE_UNAVAILABLE");quit(1);return
	var goal:=S.clock(game.ecology)+480
	while not S.advance_toward(game.ecology,goal,0):pass
	var start:=Time.get_ticks_usec();var peak:=0
	while game.region_background_commits<2 and Time.get_ticks_usec()-start<45000000:
		var t:=Time.get_ticks_usec()
		game.pump_region_background(0.4)
		peak=maxi(peak,Time.get_ticks_usec()-t)
		if game.region_background_failures>0:break
		await process_frame
		OS.delay_msec(2)
	print("REMOTE_ASYNC commits=",game.region_background_commits," failures=",game.region_background_failures," main_peak_ms=",peak/1000.0," setup_ms=",game.region_background_setup_usec/1000.0," worker_ms=",game.region_background_total_usec/1000.0)
	if game.region_background_commits!=2 or game.region_background_failures>0:root.remove_child(game);game.free();quit(1);return
	var count:=0
	for id in game.region_dormant:
		var saved:Variant=S.decode(game.region_dormant[id])
		if not saved is Dictionary or S.snapshot_clock(saved)!=goal or not saved.animals.values().any(func(a):return a.age>=5):print("REMOTE_INVALID ",id);quit(1);return
		var ids:Dictionary={}
		for uid in saved.animals:ids[uid]=true
		for trainer in saved.get("trainers",{}):ids[trainer]=true
		if game.region_identity_cache.get(id,{})!=ids or game.region_identity_source.get(id,"")!=game.region_dormant[id]:
			print("REMOTE_IDENTITY_INDEX_DIFF ",id);quit(1);return
		var direct:=S.create_at_epoch(id,game.region_epoch)
		if direct==null:quit(1);return
		while not S.advance_toward(direct,goal,0):pass
		if JSON.parse_string(JSON.stringify(direct.snapshot()))!=saved:print("REMOTE_SNAPSHOT_DIFF ",id);quit(1);return
		count+=1
	var state:Dictionary=game.snapshot()
	if not S.validate_envelope(state.regional_world,state.ecology):print("REMOTE_ENVELOPE_FAIL");quit(1);return
	print("REMOTE_EXACT regions=",count," clock=",goal," envelope=true")
	if game.region_worker.launches!=1 or game.region_worker.completed_jobs!=2:
		print("REMOTE_REUSE_FAIL launches=",game.region_worker.launches," jobs=",game.region_worker.completed_jobs)
		root.remove_child(game);game.free();quit(1);return
	print("REMOTE_PROCESS_REUSE launches=1 jobs=2 pid=",game.region_worker.last_pid)
	# Kill only this test's own newly submitted child job, then require
	# a real retry through the production scheduler without sync fallback.
	var retry_start:=Time.get_ticks_usec()
	while not game.region_worker.active() and Time.get_ticks_usec()-retry_start<10000000:
		game.pump_region_background(0.4);await process_frame
	if not game.region_worker.active():print("RETRY_START_FAIL");root.remove_child(game);game.free();quit(1);return
	var before:Dictionary=game.region_dormant.duplicate()
	game.region_worker.cancel()
	while game.region_background_failures==0 and Time.get_ticks_usec()-retry_start<25000000:
		game.pump_region_background(0.4);await process_frame;OS.delay_msec(3)
	if game.region_background_failures!=1 or game.region_dormant!=before or not game.region_async_enabled:
		print("RETRY_OWNER_FAIL");root.remove_child(game);game.free();quit(1);return
	while game.region_background_commits<3 and Time.get_ticks_usec()-retry_start<75000000:
		game.pump_region_background(0.4);await process_frame;OS.delay_msec(3)
	var retry_ok:bool=game.region_background_commits==3 and game.region_background_failures==1 and game.region_background_retry_streak==0 and game.region_async_enabled and game.region_dormant.size()==3
	print("REMOTE_RETRY_REAL cancelled_owner_retained=true commits=",game.region_background_commits," failures=",game.region_background_failures," async=",game.region_async_enabled," ok=",retry_ok)
	if not retry_ok:root.remove_child(game);game.free();quit(1);return
	root.remove_child(game);game.free();quit(0 if count==2 else 1)
