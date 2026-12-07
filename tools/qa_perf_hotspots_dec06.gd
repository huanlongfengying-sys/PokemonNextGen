extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if OS.get_environment("ECOLOGY_QA_CURRENT")!="1" and not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w): quit(1);return
	game.set_process(false)
	w.perf_collect=true
	var duration:=15.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="): duration=float(arg.get_slice("=",1))
	var start:=Time.get_ticks_usec()
	var n:=0
	while (Time.get_ticks_usec()-start)/1000000.0<duration:
		var t:=Time.get_ticks_usec()
		w.perf_times.clear()
		var before:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
		w.advance_realtime(0.5)
		var after:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
		var movers:=0
		for a in w.animals.values():
			if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.cave_motion_active(a): movers+=1
		n+=1
		print("HOTSPOT ",JSON.stringify({"minute":w.minute,"steps":after-before,"movers":movers,"duels":w.duels.size(),"elapsed_us":Time.get_ticks_usec()-t,"sections":w.perf_times}))
	print("HOTSPOT_END calls=",n," minute=",w.minute," seconds=",(Time.get_ticks_usec()-start)/1000000.0)
	root.remove_child(game);game.free();quit()
