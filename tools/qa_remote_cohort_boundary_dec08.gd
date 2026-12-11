extends SceneTree

const Cohorts = preload("res://runtime/ecology/ecology_remote_cohorts.gd")
const Dense = preload("res://tools/qa_formal_dense_fixture.gd")

var checks := 0
var failures := 0

func ck(ok:bool, label:String)->void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var game = load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled = false
	game.input_enabled = false
	game.ecology_clock_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	var sparse:Dictionary = game.ecology.snapshot()
	var baseline:Dictionary = Cohorts.capture(sparse)
	ck(not baseline.is_empty(), "formal cohort index")
	var action_fields:Dictionary = {
		"rt_walk":{"goal":[1,1]}, "rt_air":{"goal":[1,1]},
		"region_journey":{"to":"region"}, "material_carry":{"id":"sample"},
		"bird_carry":{"id":"sample"}, "meat_carry":{"id":"sample"},
		"cave_food":{"id":"sample"}, "space_destination":{"goal":[1,1]},
		"attached":"tree:sample", "leisure_id":"session:sample",
		"play_partner":"wild:sample", "courtship":{"partner":"wild:sample"},
		"defense":{"phase":"flee"}
	}
	var ids:Array = baseline.members.keys()
	ids.sort()
	ck(ids.size() >= action_fields.size(), "enough idle wild residents for action boundary")
	var modified:Dictionary = sparse.duplicate(true)
	var n := 0
	for field in action_fields:
		modified.animals[ids[n]][field] = action_fields[field]
		n += 1
	var known:String = ids[n]
	var index:Dictionary = Cohorts.capture(modified, {known:true})
	var protected_ok:bool = not index.is_empty() and index.protected.has(known)
	for i in range(n):
		protected_ok = protected_ok and index.protected.has(ids[i]) and not index.members.has(ids[i])
	ck(protected_ok, "unresolved action and known identity stay individual")
	var frozen:Dictionary = Cohorts.freeze(modified, {known:true})
	ck(not frozen.is_empty(), "action-bearing formal snapshot freezes")
	var thawed:Dictionary = Cohorts.thaw(frozen)
	ck(not thawed.is_empty() and JSON.stringify(thawed) == JSON.stringify(modified), "action-bearing snapshot returns exactly")
	var encoded:Variant = JSON.parse_string(JSON.stringify(frozen))
	ck(encoded is Dictionary and not Cohorts.thaw(encoded).is_empty(), "action-bearing JSON roundtrip")
	var dense_ready:bool = Dense.prepare(game)
	ck(dense_ready, "explicit 296-body formal fixture")
	if dense_ready:
		var dense:Dictionary = game.ecology.snapshot()
		var start:int = Time.get_ticks_usec()
		var dense_index:Dictionary = Cohorts.capture(dense)
		var capture_us:int = Time.get_ticks_usec() - start
		ck(dense.animals.size() == 296 and not dense_index.is_empty(), "dense index retains 296 identities")
		start = Time.get_ticks_usec()
		var dense_frozen:Dictionary = Cohorts.freeze(dense)
		var freeze_us:int = Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		var dense_thawed:Dictionary = Cohorts.thaw(dense_frozen)
		var thaw_us:int = Time.get_ticks_usec() - start
		ck(not dense_frozen.is_empty() and not dense_thawed.is_empty() and JSON.stringify(dense_thawed) == JSON.stringify(dense), "dense exact ownership roundtrip")
		print("COHORT_BOUNDARY sparse_population=", sparse.animals.size(), " sparse_groups=", baseline.groups.size(), " dense_population=", dense.animals.size(), " dense_groups=", dense_index.groups.size(), " capture_us=", capture_us, " freeze_us=", freeze_us, " thaw_us=", thaw_us)
	print("COHORT_BOUNDARY_RESULT checks=", checks, " failures=", failures)
	game.queue_free()
	quit(0 if failures == 0 else 1)
