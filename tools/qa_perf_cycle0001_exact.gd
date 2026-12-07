extends SceneTree
const Stress=preload("res://tools/qa_perf_high_activity_dec06.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void:call_deferred("run")
func make()->W:
	var w:=W.new();w.configure_kanto_test_profile(true);w.formal_predation_enabled=true;w.environment_enabled=true;w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;return w
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	game.set_process(false)
	var stress:=Stress.new();var admitted:=stress.dispatch(game.ecology)
	var state:Dictionary=game.ecology.snapshot()
	var old:=make();var current:=make()
	if not old.restore(state.duplicate(true)) or not current.restore(state.duplicate(true)):quit(1);return
	old.set_meta("motor_hp_cache_enabled",false)
	var old_us:=0;var new_us:=0
	for i in range(20):
		var t:=Time.get_ticks_usec();old.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();current.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-t
		if old.snapshot()!=current.snapshot() or old.rt_subtick!=current.rt_subtick:
			print("CYCLE_EXACT_FAIL interval=",i);quit(1);return
	print("CYCLE_EXACT ",JSON.stringify({"actors":current.animals.size(),"admitted":admitted,"intervals":20,"fixed_steps":600,"old_ms":float(old_us)/1000.0,"new_ms":float(new_us)/1000.0,"cache_entries":current.motor_hp_max_cache.size()}))
	stress.free();root.remove_child(game);game.free();quit(0)
