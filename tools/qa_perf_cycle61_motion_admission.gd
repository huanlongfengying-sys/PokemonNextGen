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
	var w=game.ecology
	w.set_meta("work_limits_enabled",false)
	# A biological turn starts actual resource journeys from urgent needs.
	# The paired worlds then pay every movement and interaction themselves.
	for actor in w.animals.values():
		if actor.alive and not actor.is_egg:actor.hunger=80.0
	w.tick()
	var admitted:=0
	for actor in w.animals.values():
		if actor.has("rt_walk") or actor.has("rt_space") or actor.has("rt_air"):admitted+=1
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var id:String=game.region_active
	root.remove_child(game);game.free();game=null;w=null
	var baseline:=S.restore_native(id,state.duplicate(true))
	var candidate:=S.restore_native(id,state.duplicate(true))
	state.clear()
	if baseline==null or candidate==null:print("MOTION_ADMISSION_RESTORE_FAIL");quit(1);return
	baseline.set_meta("motion_admission_rows",false)
	candidate.set_meta("motion_admission_rows",true)
	var baseline_us:=0;var candidate_us:=0
	for i in range(16):
		var t:int
		if i%2==0:
			t=Time.get_ticks_usec();baseline.advance_realtime(0.5);baseline_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();candidate.advance_realtime(0.5);candidate_us+=Time.get_ticks_usec()-t
		else:
			t=Time.get_ticks_usec();candidate.advance_realtime(0.5);candidate_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();baseline.advance_realtime(0.5);baseline_us+=Time.get_ticks_usec()-t
		var x:Dictionary=baseline.snapshot();var y:Dictionary=candidate.snapshot()
		if x!=y or baseline.rt_subtick!=candidate.rt_subtick:
			print("MOTION_ADMISSION_DIFF snapshot=",i)
			for key in x:
				if x[key]!=y.get(key):print("DIFF_KEY ",key)
			quit(1);return
	print("MOTION_ADMISSION_EXACT admitted=",admitted," steps=480 snapshots=16 baseline_ms=",baseline_us/1000.0," candidate_ms=",candidate_us/1000.0," reused=",candidate.get_meta("motion_admission_rows_uses",0))
	quit(0 if int(candidate.get_meta("motion_admission_rows_uses",0))>0 else 1)
