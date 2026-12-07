extends SceneTree
const Stress=preload("res://tools/qa_perf_high_activity_dec06.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	game.set_process(false)
	var w=game.ecology
	var stress:=Stress.new()
	var admitted:=stress.dispatch(w)
	var movers:Array=[]
	for a in w.animals.values():
		if a.has("rt_walk"):movers.append(a)
	var samples:=100
	var parts:Dictionary={}
	for name in ["point","speed","terrain","shape","vitals","stat","mobile"]:
		var t:=Time.get_ticks_usec()
		for repeat in range(samples):
			for a in movers:
				match name:
					"point":w.Motor.point(a)
					"speed":w.Motor.locomotion_speed(w,a,"crawl")
					"terrain":w.Entities.Next.speed_factor(w,a)
					"shape":w.SpatialMotion.cached_shape(w,a)
					"vitals":w.Motor.Vitals.percent(a)
					"stat":w.individual.speed_stat(a)
					"mobile":w.Profiles.mobile(a)
		parts[name]=float(Time.get_ticks_usec()-t)/1000.0
	print("CYCLE_COMPONENTS ",JSON.stringify({"movers":movers.size(),"samples":samples,"ms":parts}))
	w.perf_collect=true;w.set_meta("detailed_perf",true)
	var stamp:=Time.get_ticks_usec()
	w.advance_realtime(0.5)
	print("CYCLE_PROFILE ",JSON.stringify({"actors":w.animals.size(),"admitted":admitted,"elapsed_ms":float(Time.get_ticks_usec()-stamp)/1000.0,"sections_us":w.perf_times,"motors":stress.busy(w)}))
	stress.free();root.remove_child(game);game.free();quit(0)
