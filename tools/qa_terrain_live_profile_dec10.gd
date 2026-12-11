extends SceneTree
## Actual wall-clock process loop and normal production view, not a fake
## delta or direct model.advance_realtime benchmark.
func _initialize()->void:call_deferred("run")
func fixed(w)->int:return int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
func percentile(rows:Array,f:float)->float:return float(rows[clampi(ceili(rows.size()*f)-1,0,rows.size()-1)])
func run()->void:
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	var found:=false
	for a in w.animals.values():
		if not a.alive or not w.visible_body(a):continue
		var at:Vector2i=w.pos(a.cell)
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var cell:Vector2i=at+d*3
			if not w.walkable(cell) or not w.SpatialMotion.player_clear(w,cell,cell):continue
			if not game.enter_forest(w.region_id(cell),cell,2):continue
			found=true;break
		if found:break
	if not found:print("LIVE_GPU_NO_FOUNDER_VIEW");quit(1);return
	await process_frame
	game.camera.force_update_scroll()
	game.ecology_view.sync_actors(false)
	game.frame_profile_enabled=true;w.perf_collect=true;game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
	var first:=Time.get_ticks_usec();var last:=first;var beginning:=fixed(w);var window:=first;var window_start:=beginning
	var frame_times:Array=[];var rates:Array=[];var max_actors:=0
	while Time.get_ticks_usec()-first<20000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		if now-last>100000:print("SLOW_FRAME ",float(now-last)/1000.0," stages=",JSON.stringify(game.frame_profile)," bio=",JSON.stringify(w.perf_times)," stage=",w.bio_stage," minute=",w.minute)
		w.perf_times.clear()
		frame_times.append(float(now-last)/1000.0);last=now
		max_actors=maxi(max_actors,game.ecology_view.actors.size())
		if now-window>=2000000:
			var rate:float=(fixed(w)-window_start)/60.0/(float(now-window)/1000000.0)
			rates.append(rate);print("LIVE_GPU_WINDOW x=",rate," debt=",w.rt_fraction," minute=",w.minute," actors=",game.ecology_view.actors.size())
			window=now;window_start=fixed(w)
	game.ecology_clock_enabled=false
	var seconds:float=float(last-first)/1000000.0
	frame_times.sort()
	var measured:float=(fixed(w)-beginning)/60.0/seconds
	var p95:=percentile(frame_times,0.95)
	var min_rate:float=rates.min() if not rates.is_empty() else 0.0
	var slow:=0;var severe:=0
	for ms in frame_times:
		if ms>100.0:slow+=1
		if ms>500.0:severe+=1
	var out={"max_ms":frame_times.back(),"over100":slow,"over500":severe,"seconds":seconds,"frames":frame_times.size(),"fps":frame_times.size()/seconds,"p50_ms":percentile(frame_times,0.5),"p95_ms":p95,"p99_ms":percentile(frame_times,0.99),"requested":10.0,"actual":measured,"min_two_second_rate":min_rate,"debt_seconds":w.rt_fraction,"max_visible_actors":max_actors,"minute":w.minute}
	print("LIVE_GPU_RESULT ",JSON.stringify(out))
	root.remove_child(game);game.free()
	quit(0 if measured>=9.8 and min_rate>=9.5 and p95<=33.3 and max_actors>0 else 1)
