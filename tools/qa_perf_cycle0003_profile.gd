extends SceneTree

func _initialize()->void: call_deferred("run")

func fixed(w)->int:
	return int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)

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
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	w.perf_collect=true;w.set_meta("detailed_perf",true)
	var admitted:=dispatch(w)
	var start:=Time.get_ticks_usec();var base:=fixed(w);var next_wave:=base+480
	game.set_ecology_speed(10.0);game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-start<8000000:
		await process_frame
		if fixed(w)>=next_wave and not w.biology_pending():
			admitted+=dispatch(w);next_wave=fixed(w)+480
	game.ecology_clock_enabled=false
	print("CYCLE0003_PROFILE ",JSON.stringify({"population":w.animals.size(),"admitted":admitted,"actual":(fixed(w)-base)/60.0/(float(Time.get_ticks_usec()-start)/1000000.0),"times":w.perf_times}))
	root.remove_child(game);game.free();quit()
