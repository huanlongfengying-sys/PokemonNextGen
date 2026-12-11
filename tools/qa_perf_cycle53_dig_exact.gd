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
	var id:String=game.region_active
	root.remove_child(game);game.free();game=null
	var old:=S.restore_native(id,state.duplicate(true))
	var candidate:=S.restore_native(id,state.duplicate(true))
	state.clear()
	if old==null or candidate==null:print("DIG_RESTORE_FAIL");quit(1);return
	old.set_meta("shared_dig_route_inputs",false)
	candidate.set_meta("shared_dig_route_inputs",true)
	var old_us:=0;var candidate_us:=0
	for i in range(16):
		var t:=Time.get_ticks_usec()
		if i%2==0:
			old.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();candidate.advance_realtime(0.5);candidate_us+=Time.get_ticks_usec()-t
		else:
			candidate.advance_realtime(0.5);candidate_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();old.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
		var a:Dictionary=old.snapshot();var b:Dictionary=candidate.snapshot()
		if a!=b or old.rt_subtick!=candidate.rt_subtick:
			for k in a:
				if a[k]!=b.get(k):print("DIG_ROUTE_DIFF sample=",i," key=",k)
			print("DIG_ROUTE_EXACT_FAIL sample=",i," old_clock=",old.minute,":",old.rt_subtick," new_clock=",candidate.minute,":",candidate.rt_subtick)
			quit(1);return
	print("DIG_ROUTE_EXACT population=",old.animals.size()," steps=480 snapshots=16 old_ms=",old_us/1000.0," candidate_ms=",candidate_us/1000.0)
	quit(0)

