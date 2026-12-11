extends SceneTree

const Cohorts = preload("res://runtime/ecology/ecology_remote_cohorts.gd")

var checks := 0
var failures := 0

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled = false
	game.input_enabled = false
	game.ecology_clock_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	var snapshot: Dictionary = game.ecology.snapshot()
	var known: Dictionary = {}
	var first_uid: String = snapshot.animals.keys()[0]
	known[first_uid] = true
	var stage := Time.get_ticks_usec()
	var index: Dictionary = Cohorts.capture(snapshot, known)
	var capture_us := Time.get_ticks_usec() - stage
	stage = Time.get_ticks_usec()
	ck(Cohorts.valid(snapshot, index, known), "standalone index validates")
	var valid_us := Time.get_ticks_usec() - stage
	stage = Time.get_ticks_usec()
	var normalized_hash := Cohorts._serialized_hash(snapshot)
	var hash_us := Time.get_ticks_usec() - stage
	ck(not normalized_hash.is_empty(), "snapshot fingerprint")
	stage = Time.get_ticks_usec()
	var raw_hash := JSON.stringify(snapshot).sha256_text()
	var raw_us := Time.get_ticks_usec() - stage
	ck(raw_hash != normalized_hash, "formal snapshot requires numeric normalization across JSON reload")
	var before := Time.get_ticks_usec()
	var frozen: Dictionary = Cohorts.freeze(snapshot, known)
	var freeze_us := Time.get_ticks_usec() - before
	ck(not frozen.is_empty(), "formal snapshot converts in memory")
	if frozen.is_empty():
		game.queue_free()
		quit(1)
		return
	ck(frozen.base.animals.has(first_uid) and not frozen.records.has(first_uid), "known identity remains explicit")
	ck(frozen.base.animals.size() + frozen.records.size() == snapshot.animals.size(), "one owner per resident")
	ck(Cohorts.valid(snapshot, frozen.index, known), "cohort partition matches original")
	before = Time.get_ticks_usec()
	var thawed: Dictionary = Cohorts.thaw(frozen)
	var thaw_us := Time.get_ticks_usec() - before
	ck(not thawed.is_empty() and JSON.stringify(thawed) == JSON.stringify(snapshot), "exact insertion order and fields survive conversion")
	var encoded: Variant = JSON.parse_string(JSON.stringify(frozen))
	ck(encoded is Dictionary and not Cohorts.thaw(encoded).is_empty(), "lossless JSON roundtrip")
	var corrupt: Dictionary = frozen.duplicate(true)
	if not corrupt.records.is_empty():
		corrupt.records.erase(corrupt.records.keys()[0])
	ck(Cohorts.thaw(corrupt).is_empty(), "missing archived identity rejected")
	corrupt = frozen.duplicate(true)
	corrupt.base.animals[first_uid].hunger = float(corrupt.base.animals[first_uid].hunger) + 1.0
	ck(Cohorts.thaw(corrupt).is_empty(), "changed protected identity rejected")
	corrupt = frozen.duplicate(true)
	corrupt.index.groups.clear()
	ck(Cohorts.thaw(corrupt).is_empty(), "changed cohort proof rejected")
	print("COHORT_CONVERSION population=", snapshot.animals.size(), " groups=", frozen.index.groups.size(), " archived=", frozen.records.size(), " protected=", frozen.base.animals.size(), " capture_us=", capture_us, " valid_us=", valid_us, " hash_us=", hash_us, " raw_us=", raw_us, " freeze_us=", freeze_us, " thaw_us=", thaw_us)
	print("COHORT_CONVERSION_RESULT checks=", checks, " failures=", failures)
	game.queue_free()
	quit(0 if failures == 0 else 1)
