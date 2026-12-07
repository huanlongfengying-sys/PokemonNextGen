extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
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
	var random:=RandomNumberGenerator.new();random.seed=20261206
	var checks:=0
	for i in range(256):
		var cell:=Vector2i(random.randi_range(0,w.map_width-1),random.randi_range(0,w.map_height-1))
		w.regional_resource_enabled=false
		var old_clear:bool=w.Caves.clear_surface(w,cell)
		w.regional_resource_enabled=true
		if old_clear!=w.Caves.clear_surface(w,cell):print("CAVE_INDEX_DIFF ",cell);quit(1);return
		checks+=1
	print("CAVE_INDEX_EXACT checks=",checks)
	while w.duels.is_empty() and w.minute<60:w.advance_realtime(1.0)
	if w.duels.is_empty():print("EXACT_NO_NATURAL_DUEL");quit(1);return
	var s:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=make();var b:=make()
	if not a.restore(s.duplicate(true)) or not b.restore(s.duplicate(true)):print("EXACT_RESTORE_FAIL");quit(1);return
	a.exact_combat_grid_enabled=false;a.exact_general_grid_enabled=false;a.exact_grid_reuse_enabled=false;a.crown_index_enabled=false
	var duel_count:=a.duels.size()
	var t:=Time.get_ticks_usec();a.advance_realtime(2.0);var old:=Time.get_ticks_usec()-t
	t=Time.get_ticks_usec();b.advance_realtime(2.0);var new:=Time.get_ticks_usec()-t
	var x:=a.snapshot();var y:=b.snapshot();var exact:bool=x==y and a.rt_subtick==b.rt_subtick
	if not exact:
		for k in x:
			if x[k]!=y.get(k):print("EXACT_DIFF_KEY ",k)
	print("PERF_EXACT duels=",duel_count," exact=",exact," baseline_ms=",old/1000.0," optimized_ms=",new/1000.0," grid_reuses=",b.combat_grid_reuses)
	root.remove_child(game);game.free();quit(0 if exact else 1)
