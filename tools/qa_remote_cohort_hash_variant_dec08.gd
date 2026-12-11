extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	print("HASH_NUMBER ", hash(1), " ", hash(1.0), " equal=", hash(1) == hash(1.0))
	var game = load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled = false
	game.input_enabled = false
	game.ecology_clock_enabled = false
	root.add_child(game)
	await process_frame
	game.set_process(false)
	var source: Dictionary = game.ecology.snapshot()
	var encoded: String = JSON.stringify(source)
	var decoded: Variant = JSON.parse_string(encoded)
	var started := Time.get_ticks_usec()
	var source_hash := hash(source)
	var hash_us := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	var decoded_hash := hash(decoded)
	var decoded_us := Time.get_ticks_usec() - started
	print("HASH_VARIANT source=", source_hash, " decoded=", decoded_hash, " equal=", source_hash == decoded_hash, " source_us=", hash_us, " decoded_us=", decoded_us, " deep_equal=", source == decoded)
	game.queue_free()
	quit()
