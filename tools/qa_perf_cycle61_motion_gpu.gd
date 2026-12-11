extends SceneTree
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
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
	if not Dense.prepare(game):quit(1);return
	var w=game.ecology
	w.set_meta("work_limits_enabled",false)
	w.set_meta("motion_admission_rows",true)
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	var admitted:=dispatch(w)
	var max_busy:=busy(w);var first:=Time.get_ticks_usec();var last:=first;var base:=fixed(w);var window:=first;var window_fixed:=base;var next_wave:=base+480
	var rates:Array=[];var frames:Array=[]
	game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-first<20000000:
		await process_frame
		var now:=Time.get_ticks_usec();frames.append(float(now-last)/1000.0);last=now
		max_busy=maxi(max_busy,busy(w))
		if fixed(w)>=next_wave and not w.biology_pending():
			admitted+=dispatch(w);next_wave=fixed(w)+480;max_busy=maxi(max_busy,busy(w))
		if now-window>=2000000:
			rates.append((fixed(w)-window_fixed)/60.0/(float(now-window)/1000000.0));window=now;window_fixed=fixed(w)
	game.ecology_clock_enabled=false
	frames.sort();var elapsed:=float(last-first)/1000000.0;var actual:float=(fixed(w)-base)/60.0/elapsed
	var p95:float=frames[clampi(ceili(frames.size()*0.95)-1,0,frames.size()-1)]
	var p99:float=frames[clampi(ceili(frames.size()*0.99)-1,0,frames.size()-1)]
	var slow:=0;var severe:=0
	for ms in frames:
		if ms>100.0:slow+=1
		if ms>500.0:severe+=1
	print("MOTION_ADMISSION_GPU ",JSON.stringify({"population":w.animals.size(),"admitted_moves":admitted,"max_motors":max_busy,"actual":actual,"min_two_second_rate":rates.min() if not rates.is_empty() else 0.0,"p95_ms":p95,"p99_ms":p99,"max_ms":frames.back(),"over100":slow,"over500":severe,"debt_seconds":w.rt_fraction,"elapsed":elapsed,"reused":w.get_meta("motion_admission_rows_uses",0)}))
	root.remove_child(game);game.free()
	quit(0 if max_busy>=100 and actual>=9.8 and (rates.min() if not rates.is_empty() else 0.0)>=9.5 and p95<=33.3 and slow==0 and severe==0 else 1)
