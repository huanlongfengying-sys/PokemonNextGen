extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	game.set_process(false)
	var P=w.Realtime.Program
	var checked:=0
	for actor in w.animals.values():
		for venue in [{},{"cave":true},{"airborne_combat":true},{"water_combat":true},{"group":true}]:
			w.set_meta("exact_native_skill_cache",false)
			var old:Array=P.native_combat_choices(w,venue,actor)
			w.set_meta("exact_native_skill_cache",true)
			var new:Array=P.native_combat_choices(w,venue,actor)
			if old!=new:print("CHOICE_DIFF ",actor.uid," ",venue);quit(1);return
			checked+=1
	print("CHOICE_EXACT ",checked)
	while w.duels.is_empty() and w.minute<60:w.advance_realtime(1.0)
	if w.duels.is_empty():print("NO_NATURAL_DUEL");quit(1);return
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=S.restore_native(game.region_active,state)
	var b:=S.restore_native(game.region_active,state)
	if a==null or b==null:print("RESTORE_FAIL");quit(1);return
	a.set_meta("exact_native_skill_cache",false);b.set_meta("exact_native_skill_cache",true)
	a.set_meta("exact_combat_probe_grid",false);b.set_meta("exact_combat_probe_grid",true)
	a.perf_collect=true;b.perf_collect=true
	var old_us:=0;var new_us:=0;var duels:=a.duels.size()
	for i in range(12):
		var t:=Time.get_ticks_usec();a.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();b.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-t
		if a.snapshot()!=b.snapshot() or a.rt_subtick!=b.rt_subtick:
			print("COMBAT_DIFF ",i)
			var x:=a.snapshot();var y:=b.snapshot()
			for k in x:
				if x[k]!=y.get(k):print("DIFF_KEY ",k)
			quit(1);return
	print("COMBAT_EXACT steps=360 snapshots=12 duels=",duels," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," old_profile=",JSON.stringify(a.perf_times)," new_profile=",JSON.stringify(b.perf_times))
	root.remove_child(game);game.free();quit(0)
