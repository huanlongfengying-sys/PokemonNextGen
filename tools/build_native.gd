extends SceneTree
## Build editable Godot TileMapLayers from original XP tile IDs and original art.
## This is an asset/scene converter, not the game runtime or event interpreter.
const SIDE := 32
const ATLAS_SIDE := 32
var failures: Array[String] = []

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass map IDs after --")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://generated"))
	for arg in args:
		build_map(arg.to_int())
	for failure in failures:
		printerr(failure)
	quit(0 if failures.is_empty() else 2)

func load_image(path: String) -> Image:
	if path.is_empty():
		return null
	var im := Image.new()
	if im.load(ProjectSettings.globalize_path(path)) != OK:
		return null
	im.convert(Image.FORMAT_RGBA8)
	return im

func number(table: Array, id: int) -> int:
	return int(table[id]) if id >= 0 and id < table.size() else -1

func tile_image(id: int, regular: Image, auto: Array, patterns: Array) -> Image:
	if id >= 384:
		var rect := Rect2i((id - 384) % 8 * SIDE, floori(float(id - 384) / 8) * SIDE, SIDE, SIDE)
		if regular == null or not Rect2i(Vector2i.ZERO, regular.get_size()).encloses(rect):
			return null
		return regular.get_region(rect)
	if id < 48:
		return null
	var src: Image = auto[floori(float(id) / 48) - 1]
	if src == null:
		return null
	if src.get_height() == 32 and src.get_width() >= 32:
		return src.get_region(Rect2i(0, 0, 32, 32))
	if src.get_width() < 96 or src.get_height() < 128:
		return null
	var result := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var pattern: Array = patterns[id % 48]
	for i in range(4):
		var n: int = int(pattern[i]) - 1
		result.blit_rect(src, Rect2i(n % 6 * 16, floori(float(n) / 6) * 16, 16, 16), Vector2i(i % 2 * 16, floori(float(i) / 2) * 16))
	return result

func build_map(map_id: int) -> void:
	var spec_path := "res://native_input/%d.json" % map_id
	var spec: Variant = JSON.parse_string(FileAccess.get_file_as_string(spec_path))
	if not spec is Dictionary:
		failures.append("Invalid map spec %d" % map_id)
		return
	var w: int = int(spec.width)
	var h: int = int(spec.height)
	var z_count: int = int(spec.layers)
	var bytes := FileAccess.get_file_as_bytes(spec.tile_file)
	if bytes.size() != w * h * z_count * 2:
		failures.append("Invalid tile payload %d" % map_id)
		return
	var ids: Dictionary = {}
	var nonzero := 0
	for i in range(w * h * z_count):
		var id := bytes.decode_u16(i * 2)
		if id != 0:
			ids[id] = true
			nonzero += 1
	var regular := load_image(spec.regular)
	var auto: Array = []
	for p in spec.autotiles:
		auto.append(load_image(p))
	var sorted_ids := ids.keys()
	sorted_ids.sort()
	var ts := TileSet.new()
	ts.tile_size = Vector2i(SIDE, SIDE)
	var custom_names := ["legacy_id", "xp_priority", "xp_passage", "xp_terrain"]
	for i in range(custom_names.size()):
		ts.add_custom_data_layer()
		ts.set_custom_data_layer_name(i, custom_names[i])
		ts.set_custom_data_layer_type(i, TYPE_INT)
	var mapping: Dictionary = {}
	var missing: Array = []
	# A bounded atlas per 1024 tiles avoids oversized legacy source textures.
	for start in range(0, sorted_ids.size(), ATLAS_SIDE * ATLAS_SIDE):
		var count := mini(ATLAS_SIDE * ATLAS_SIDE, sorted_ids.size() - start)
		var atlas := Image.create_empty(ATLAS_SIDE * SIDE, ceili(float(count) / ATLAS_SIDE) * SIDE, false, Image.FORMAT_RGBA8)
		var source := TileSetAtlasSource.new()
		source.texture_region_size = Vector2i(SIDE, SIDE)
		var valid: Array = []
		for i in range(count):
			var id: int = sorted_ids[start + i]
			var img := tile_image(id, regular, auto, spec.patterns)
			if img == null:
				missing.append(id)
				continue
			var coord := Vector2i(i % ATLAS_SIDE, floori(float(i) / ATLAS_SIDE))
			atlas.blit_rect(img, Rect2i(0, 0, SIDE, SIDE), coord * SIDE)
			valid.append([id, coord])
		source.texture = ImageTexture.create_from_image(atlas)
		var source_id := ts.add_source(source)
		for item in valid:
			var id: int = item[0]
			var coord: Vector2i = item[1]
			source.create_tile(coord)
			var td := source.get_tile_data(coord, 0)
			td.set_custom_data("legacy_id", id)
			td.set_custom_data("xp_priority", number(spec.priorities, id))
			td.set_custom_data("xp_passage", number(spec.passages, id))
			td.set_custom_data("xp_terrain", number(spec.terrain_tags, id))
			mapping[id] = [source_id, coord]
	if not missing.is_empty():
		print(JSON.stringify({"map":map_id,"status":"blocked","source_nonzero":nonzero,"missing_tile_count":missing.size(),"missing_tile_ids":missing,"missing_assets":spec.missing_assets}))
		failures.append("Missing original tile pixels for map %d; no native scene published" % map_id)
		return
	var root := Node2D.new()
	root.name = "Map_%d" % map_id
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.set_meta("legacy_map_id", map_id)
	root.set_meta("legacy_name", spec.name)
	root.set_meta("legacy_tileset_id", int(spec.tileset_id))
	root.set_meta("legacy_source_sha256", spec.source_sha256)
	root.set_meta("legacy_size", Vector2i(w, h))
	var total := 0
	for z in range(z_count):
		var layer := TileMapLayer.new()
		layer.name = "LegacyLayer_%d" % z
		layer.tile_set = ts
		root.add_child(layer)
		layer.owner = root
		for y in range(h):
			for x in range(w):
				var id := bytes.decode_u16((x + y * w + z * w * h) * 2)
				if mapping.has(id):
					var loc: Array = mapping[id]
					layer.set_cell(Vector2i(x, y), loc[0], loc[1])
					total += 1
	var events := Node2D.new()
	events.name = "LegacyEvents"
	root.add_child(events)
	events.owner = root
	var visual_count := 0
	var sprite_cache: Dictionary = {}
	for e in spec.events:
		var marker := Node2D.new()
		marker.name = "Event_%d" % int(e.id)
		marker.position = Vector2(int(e.x) * SIDE + 16, int(e.y) * SIDE + 32)
		marker.set_meta("legacy_event_id", int(e.id))
		marker.set_meta("legacy_event_name", e.name)
		marker.set_meta("legacy_event_page_preview", 0)
		events.add_child(marker)
		marker.owner = root
		if e.texture.is_empty():
			continue
		if not sprite_cache.has(e.texture):
			var image := load_image(e.texture)
			if image == null or image.get_width() % 4 != 0 or image.get_height() % 4 != 0:
				continue
			sprite_cache[e.texture] = ImageTexture.create_from_image(image)
		var sprite := Sprite2D.new()
		sprite.name = "OriginalCharacterPreview"
		sprite.texture = sprite_cache[e.texture]
		sprite.hframes = 4
		sprite.vframes = 4
		sprite.frame_coords = Vector2i(clampi(int(e.graphic.get("pattern", 0)), 0, 3), clampi(floori(float(e.graphic.get("direction", 2)) / 2) - 1, 0, 3))
		sprite.position.y = -sprite.texture.get_height() / 8.0
		sprite.modulate.a = float(e.graphic.get("opacity", 255)) / 255.0
		marker.add_child(sprite)
		sprite.owner = root
		visual_count += 1
	var path := "res://generated/Map_%d.tscn" % map_id
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, path)
	root.free()
	if err != OK:
		failures.append("Save failed %d: %s" % [map_id, err])
		return
	var check: PackedScene = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
	if check == null:
		failures.append("Reload failed %d" % map_id)
		return
	var loaded := check.instantiate()
	var mismatches := 0
	for z in range(z_count):
		var layer: TileMapLayer = loaded.get_node("LegacyLayer_%d" % z)
		for y in range(h):
			for x in range(w):
				var id := bytes.decode_u16((x + y * w + z * w * h) * 2)
				var td := layer.get_cell_tile_data(Vector2i(x, y))
				if id == 0 and td != null:
					mismatches += 1
				elif id != 0 and (td == null or int(td.get_custom_data("legacy_id")) != id or int(td.get_custom_data("xp_priority")) != number(spec.priorities, id) or int(td.get_custom_data("xp_passage")) != number(spec.passages, id) or int(td.get_custom_data("xp_terrain")) != number(spec.terrain_tags, id)):
					mismatches += 1
	var event_count := loaded.get_node("LegacyEvents").get_child_count()
	loaded.free()
	print(JSON.stringify({"map":map_id,"width":w,"height":h,"layers":z_count,"source_nonzero":nonzero,"native_cells":total,"unique_tiles":ids.size(),"missing_tile_ids":missing,"mismatches":mismatches,"events":event_count,"event_sprite_previews":visual_count,"missing_assets":spec.missing_assets,"scene":path}))
	if mismatches != 0 or event_count != spec.events.size():
		failures.append("Native round-trip mismatch map %d" % map_id)
