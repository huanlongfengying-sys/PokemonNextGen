extends SceneTree

const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not Dense.prepare(game):quit(1);return
	game.set_process(false)
	var state:Dictionary=JSON.parse_string(JSON.stringify(game.ecology.snapshot()))
	var region:String=game.region_active
	root.remove_child(game);game.free()
	var baseline=Session.restore_native(region,state.duplicate(true))
	var shared=Session.restore_native(region,state.duplicate(true))
	if baseline==null or shared==null:quit(1);return
	baseline.set_meta("exact_landing_search_context",false)
	shared.set_meta("exact_landing_search_context",true)
	var old_us:=0;var new_us:=0
	for i in range(16):
		var t:=Time.get_ticks_usec()
		if i%2==0:
			baseline.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();shared.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-t
		else:
			shared.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();baseline.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
		var x:Dictionary=baseline.snapshot();var y:Dictionary=shared.snapshot()
		if x!=y or baseline.rt_subtick!=shared.rt_subtick:
			print("HUNT_CONTEXT_DIFF snapshot=",i)
			for key in x:
				if x[key]!=y.get(key):print("DIFF_KEY ",key)
			quit(1);return
	print("HUNT_CONTEXT_EXACT population=",shared.animals.size()," steps=480 snapshots=16 baseline_ms=",old_us/1000.0," shared_ms=",new_us/1000.0)
	quit(0 if shared.animals.size()==296 else 1)
