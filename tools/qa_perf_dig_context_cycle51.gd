extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not Dense.prepare(game):quit(1);return
	game.set_process(false)
	var state:Dictionary=JSON.parse_string(JSON.stringify(game.ecology.snapshot()))
	var region:String=game.region_active
	root.remove_child(game);game.free()
	var baseline=S.restore_native(region,state.duplicate(true))
	var candidate=S.restore_native(region,state.duplicate(true))
	if baseline==null or candidate==null:print("DIG_RESTORE_FAIL");quit(1);return
	baseline.set_meta("shared_dig_context",false)
	candidate.set_meta("shared_dig_context",true)
	var old_us:=0;var new_us:=0
	for i in range(16):
		var stamp:=Time.get_ticks_usec()
		if i%2==0:
			baseline.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-stamp
			stamp=Time.get_ticks_usec();candidate.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-stamp
		else:
			candidate.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-stamp
			stamp=Time.get_ticks_usec();baseline.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-stamp
		var left:Dictionary=baseline.snapshot();var right:Dictionary=candidate.snapshot()
		if left!=right or baseline.rt_subtick!=candidate.rt_subtick:
			for key in left:
				if left[key]!=right.get(key):print("DIG_CONTEXT_DIFF interval=",i," key=",key)
			quit(1);return
	print("DIG_CONTEXT_EXACT population=",candidate.animals.size()," steps=480 snapshots=16 minute=",candidate.minute," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	quit(0 if candidate.animals.size()==296 else 1)
