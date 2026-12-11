extends SceneTree

const Cohorts = preload("res://runtime/ecology/ecology_remote_cohorts.gd")

func normalize_numbers(raw: String) -> String:
	var src := raw.to_utf8_buffer()
	var out := PackedByteArray()
	out.resize(src.size() * 2)
	var used := 0
	var quoted := false
	var escaped := false
	var number := false
	var fractional := false
	for byte in src:
		if quoted:
			if escaped:
				escaped = false
			elif byte == 92:
				escaped = true
			elif byte == 34:
				quoted = false
		else:
			if number and byte != 45 and (byte < 48 or byte > 57) and byte != 46 and byte != 69 and byte != 101 and byte != 43:
				if not fractional:
					out[used] = 46
					out[used + 1] = 48
					used += 2
				number = false
			if byte == 34:
				quoted = true
			elif byte == 45 or (byte >= 48 and byte <= 57):
				if not number:
					number = true
					fractional = false
			elif number and (byte == 46 or byte == 69 or byte == 101):
				fractional = true
		out[used] = byte
		used += 1
	out.resize(used)
	return out.get_string_from_utf8()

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
	var source: Dictionary = game.ecology.snapshot()
	var raw := JSON.stringify(source)
	var normalized := JSON.stringify(JSON.parse_string(raw))
	var precise := JSON.stringify(source, "", true, true)
	var precise_normalized := JSON.stringify(JSON.parse_string(precise), "", true, true)
	var first := 0
	while first < mini(raw.length(), normalized.length()) and raw[first] == normalized[first]:
		first += 1
	print("HASH_PROBE lengths=", [raw.length(), normalized.length(), precise.length(), precise_normalized.length()], " first_diff=", first)
	print("HASH_PROBE snippets=", raw.substr(maxi(0, first - 60), 140), " | ", normalized.substr(maxi(0, first - 60), 140))
	print("HASH_PROBE equality=", [raw == normalized, precise == precise_normalized, Cohorts._serialized_hash(source) == Cohorts._serialized_hash(JSON.parse_string(raw))])
	var start := Time.get_ticks_usec()
	var fast := normalize_numbers(raw)
	print("HASH_PROBE lexical_us=", Time.get_ticks_usec() - start, " equal=", fast == normalized, " fast_length=", fast.length())
	var mismatch := 0
	while mismatch < mini(fast.length(), normalized.length()) and fast[mismatch] == normalized[mismatch]:
		mismatch += 1
	print("HASH_PROBE lexical_mismatch=", mismatch, " fast=", fast.substr(maxi(0, mismatch - 45), 110), " normalized=", normalized.substr(maxi(0, mismatch - 45), 110))
	game.queue_free()
	quit()
