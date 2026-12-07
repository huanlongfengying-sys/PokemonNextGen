extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const Stress=preload("res://tools/qa_perf_high_activity_dec06.gd")
func _initialize()->void:call_deferred("run")
func make()->W:
	var w:=W.new();w.configure_kanto_test_profile(true);w.formal_predation_enabled=true;w.environment_enabled=true;w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;return w
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	game.set_process(false)
	var stress:=Stress.new()
	var s:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=make();var b:=make()
	if not a.restore(s.duplicate(true)) or not b.restore(s.duplicate(true)):print("CONTEXT_RESTORE_FAIL");quit(1);return
	a.set_meta("exact_motion_context",false);b.set_meta("exact_motion_context",true)
	a.set_meta("exact_lazy_proxy",false);b.set_meta("exact_lazy_proxy",true)
	a.set_meta("exact_admission_context",false);b.set_meta("exact_admission_context",true)
	var stamp:=Time.get_ticks_usec();var old_admitted:=stress.dispatch(a);var old_dispatch:=Time.get_ticks_usec()-stamp
	stamp=Time.get_ticks_usec();var admitted:=stress.dispatch(b);var new_dispatch:=Time.get_ticks_usec()-stamp
	if old_admitted!=admitted or a.snapshot()!=b.snapshot():print("ADMISSION_DIFF ",old_admitted," ",admitted);quit(1);return
	print("ADMISSION_EXACT admitted=",admitted," old_ms=",old_dispatch/1000.0," new_ms=",new_dispatch/1000.0)
	var old_us:=0;var new_us:=0;var peak:=0
	for i in range(20):
		stamp=Time.get_ticks_usec();a.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec();b.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-stamp
		peak=maxi(peak,stress.busy(b))
		if a.snapshot()!=b.snapshot() or a.rt_subtick!=b.rt_subtick:print("CONTEXT_DIFF ",i);quit(1);return
	print("MOTION_CONTEXT_EXACT admitted=",admitted," peak=",peak," steps=600 snapshots=20 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," native_queries=",b.native_index_queries)
	stress.free();root.remove_child(game);game.free();quit(0 if admitted>=100 else 1)
