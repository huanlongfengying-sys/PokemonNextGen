extends SceneTree

var game
var path := "user://nextgen_realtime_qa_"+str(Time.get_ticks_usec())+".json"
var failed := 0
var checks := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label)
func start() -> void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=path
	game.input_enabled=false
	game.ecology_clock_enabled=false
	root.add_child(game)
func stop() -> void:
	root.remove_child(game)
	game.free()
func legal_dir() -> int:
	for d in [2,4,6,8]:
		if game.can_walk(game.get_map_data(game.map_id),game.cell,d) and game._door_at(game.cell+game.STEPS[d],1).is_empty(): return d
	return 0
func disk_state() -> Dictionary:
	if game.save_queue!=null: game.save_queue.drain()
	var c: Array=game.autosave_store.candidates()
	if c.is_empty(): return {}
	# Godot JSON represents numbers as floats. Check exact integral values and
	# normalize their types for comparison with runtime integer cell arrays.
	var s: Dictionary=c[0].state
	for n in [s.schema,s.map,s.direction,s.cell[0],s.cell[1]]:
		if not (n is int or n is float) or float(n)!=floor(float(n)): return {}
	return s
func equal(a:Dictionary,b:Dictionary)->bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(b)),"",true)
func corrupt(slot: String) -> void:
	var f:=FileAccess.open(path+"."+slot,FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
func run() -> void:
	start()
	var initial: Dictionary=game.snapshot()
	check(game.autosave_store.revision==1 and equal(disk_state(),initial),"new game commits spawn without keypress")
	var d:=legal_dir()
	check(d!=0 and game.request_step(d,true),"animated step started")
	check(game.busy and equal(disk_state(),initial),"mid-step retains last committed cell")
	stop()
	start()
	check(equal(game.snapshot(),initial),"restart after interrupted step resumes prior cell")
	d=legal_dir()
	check(game.request_step(d,true),"second animated step started")
	await create_timer(0.3).timeout
	var completed: Dictionary=game.snapshot()
	check(not game.busy and equal(disk_state(),completed) and not equal(completed,initial),"completed step saved automatically")
	stop()
	start()
	check(equal(game.snapshot(),completed),"restart automatically resumes completed step")
	# Direct load is an internal API; actual user door transfer triggers save.
	check(game.load_map(2033,Vector2i(13,29),8),"prepare real door approach")
	check(game.request_step(8,false) and game.map_id==2042,"real door enters interior")
	var interior: Dictionary=game.snapshot()
	check(equal(disk_state(),interior),"door transfer automatically saved")
	stop()
	start()
	check(equal(game.snapshot(),interior),"restart resumes exact interior")
	var previous: Dictionary=game.snapshot()
	check(game.request_step(2,false) and game.map_id==2033,"real door exits interior")
	check(equal(disk_state(),game.snapshot()),"exit automatically saved")
	var revision: int=game.autosave_store.revision
	check(game._commit_autosave() and game.autosave_store.revision==revision,"unchanged state does not rewrite disk")
	corrupt(game.autosave_store.active_slot)
	stop()
	start()
	check(equal(game.snapshot(),previous),"damaged newest slot recovers previous valid snapshot")
	check(not game.autosave_suspended,"recovery can continue saving")
	corrupt("a")
	corrupt("b")
	stop()
	start()
	check(game.autosave_suspended and FileAccess.get_file_as_string(path+".a")=="{broken" and FileAccess.get_file_as_string(path+".b")=="{broken","both invalid slots preserved; autosave suspended")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("REALTIME_SAVE checks=",checks," failed=",failed)
	quit(0 if failed==0 else 1)
