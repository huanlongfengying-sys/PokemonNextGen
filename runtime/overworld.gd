extends Node2D

signal location_changed(map_id: int, cell: Vector2i)
signal interacted(event_id: int, text: String)
const TILE := 32
const STEPS := {2: Vector2i(0, 1), 4: Vector2i(-1, 0), 6: Vector2i(1, 0), 8: Vector2i(0, -1)}
const SIDES := {2: "S", 4: "W", 6: "E", 8: "N"}
const SAVE_PATH := "user://nextgen_kanto_formal_v3.json"
const RealtimeSave = preload("res://runtime/realtime_save.gd")
const Ecology = preload("res://runtime/ecology/caterpie_world.gd")
const EcologyView = preload("res://runtime/ecology/caterpie_lab.tscn")
const SaveQueue = preload("res://runtime/ecology/ecology_save_queue.gd")
const EcologyRelease = preload("res://runtime/ecology_release.gd")
const EcologyBattlePort = preload("res://runtime/ecology_battle_port.gd")
const Caves = preload("res://runtime/ecology/ecology_caves.gd")
const CaveView = preload("res://runtime/ecology/ecology_cave_view.gd")
const FOREST_ID := Ecology.WEST_ID
const POND_ID := Ecology.EAST_ID
const ROAD_ID := 2076
const ROAD_GATE := Vector2i(15,27)
const FOREST_GATE := Vector2i(1,24)
const HELP_TEXT := "方向键 / WASD 移动 · Z / Enter 交互 · 自动实时存档"
var world: Dictionary = {}
var cohort_travel_mode_enabled:=false
var habitat_owner_mode_enabled:=true
var map_id := 0
var cell := Vector2i.ZERO
var direction := 2
var current: Dictionary = {}
var spec: Dictionary = {}
var tiles := PackedByteArray()
var map_node: Node2D
var player: Node2D
var sprite: Sprite2D
var camera: Camera2D
var actor_layer: Node2D
var message_label: Label
var location_label: Label
var movement: Tween
var busy := false
var dialog_open := false
var input_enabled := true
var last_message := ""
var last_event := -1
var step_duration := 0.15
var loaded_maps: Dictionary = {}
var observation_mode := false
var autosave_enabled := true
var autosave_path := SAVE_PATH
var autosave_store: RefCounted
var autosave_suspended := false
var autosave_dirty := false
var autosave_retry := 0.0
var autosave_last: Dictionary = {}
var save_queue:RefCounted
var ecology:RefCounted
var ecology_view:Node2D
var ecology_clock_enabled:=true
# Scale only the authoritative ecological clock, not player input or UI.
var ecology_time_multiplier:=1.0
var live_view_elapsed:=0.0
var live_save_elapsed:=0.0
var live_view_dirty:=false
var live_save_dirty:=false
var ecology_speed_label:Label
var live_clock_wall_usec:=0
var live_speed_window:=0.0
var live_speed_steps:=0
var live_actual_speed:=0.0
# Real-time performance target, not a clamp on requested simulation time.
const LIVE_SIM_BUDGET_USEC:=8000
const LIVE_SIM_CATCHUP_BUDGET_USEC:=10000
var live_adaptive_budget_enabled:=true
var live_last_sim_budget_usec:=LIVE_SIM_BUDGET_USEC
func live_simulation_budget()->int:
	# Spend extra frame budget only on real, already requested ticks.
	# Keep the ordinary responsiveness budget at 1x or near the target.
	if not live_adaptive_budget_enabled or ecology_time_multiplier<=1.0 or ecology==null:
		return LIVE_SIM_BUDGET_USEC
	var behind:float=maxf(0.0,ecology.rt_fraction)
	if behind<=0.12:return LIVE_SIM_BUDGET_USEC
	return int(lerpf(LIVE_SIM_BUDGET_USEC,LIVE_SIM_CATCHUP_BUDGET_USEC,clampf((behind-0.12)/0.75,0.0,1.0)))
var frame_profile_enabled:=false
var frame_profile:Dictionary={}
func profile_frame_stage(name:String,started:int)->void:
	if frame_profile_enabled:frame_profile[name]=Time.get_ticks_usec()-started
func requested_ecology_seconds(delta:float)->float:
	return maxf(0.0,delta)*ecology_time_multiplier
func fixed_clock_position()->int:
	return int(ecology.minute/5)*ecology.realtime_clock_steps()+int(ecology.rt_subtick)
func sample_live_speed(wall_delta:float,steps:int)->void:
	live_speed_window+=wall_delta; live_speed_steps+=steps
	if live_speed_window<1.0: return
	live_actual_speed=float(live_speed_steps)/60.0/maxf(0.001,live_speed_window)
	live_speed_window=0.0; live_speed_steps=0
	refresh_ecology_speed_label()
	if is_instance_valid(ecology_view):
		ecology_view.embedded_actual_speed=live_actual_speed
		ecology_view.embedded_clock_debt=ecology.rt_fraction
		ecology_view.update_hud()
## Explicit isolated main-scene acceptance switch. Default remains guarded
## until the physical-space candidate passes natural and visual release gates.
var ecology_birds_enabled:=false # explicit isolated family candidate
var ecology_caves_enabled:=false
var ecology_environment_enabled:=false
var ecology_rodents_enabled:=false
var cave_view:Node2D
var ecology_spatial_enabled:=false
var ecology_size_enabled:=false
var ecology_realtime_enabled:=false
var ecology_continuous_ground_enabled:=false
var ecology_continuous_space_enabled:=false
var ecology_release_notice:=""
var ecology_elapsed:=0.0
var world_ui:CanvasLayer
var gate_marker:Label

func is_ecology_map(id:int)->bool: return id==FOREST_ID or id==POND_ID
func is_cave_map(id:int)->bool: return Caves.map_cave(id)!=""

func _ready() -> void:
	# Legacy/candidate scenes cannot load or write the official journal.
	autosave_enabled=false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://runtime/data/world.json"))
	if not parsed is Dictionary:
		push_error("Invalid overworld contract")
		return
	world = parsed
	_make_player()
	_make_ui()
	if autosave_enabled:
		autosave_store = RealtimeSave.new(autosave_path)
		if _resume_autosave():
			save_queue=SaveQueue.new(autosave_store)
			return
		if autosave_store.has_history():
			autosave_suspended = true
			message_label.text = "存档无法恢复，已停止自动覆盖；原文件保留。"
	ecology=Ecology.new(); ecology.spatial_motion_enabled=ecology_spatial_enabled; ecology.size_variation_enabled=ecology_size_enabled and ecology_spatial_enabled; ecology.realtime_combat_enabled=ecology_realtime_enabled and ecology.size_variation_enabled; ecology.continuous_ground_enabled=ecology_continuous_ground_enabled and ecology.realtime_combat_enabled; ecology.continuous_space_enabled=ecology_continuous_space_enabled and ecology.continuous_ground_enabled; ecology.bird_family_enabled=ecology_birds_enabled; ecology.caves_enabled=ecology_caves_enabled; ecology.environment_enabled=ecology_environment_enabled; ecology.rodent_family_enabled=ecology_rodents_enabled; ecology.setup()
	var initial := get_map_data(2033)
	var spawn := find_spawn(initial, Vector2i(13, 31))
	if not load_map(2033, spawn, 2):
		push_error("Could not start original Pallet Town map")
	else:
		_commit_autosave()
		if autosave_enabled and not autosave_suspended: save_queue=SaveQueue.new(autosave_store)
		if autosave_suspended and ecology_release_notice!="": message_label.text=ecology_release_notice

func _make_player() -> void:
	player = Node2D.new()
	player.name = "Player"
	sprite = Sprite2D.new()
	var im := Image.new()
	if im.load(ProjectSettings.globalize_path(world.player_asset)) != OK:
		push_error("Missing original player sprite")
		return
	sprite.texture = ImageTexture.create_from_image(im)
	sprite.hframes = 4
	sprite.vframes = 4
	sprite.position.y = -float(im.get_height()) / 8.0
	player.add_child(sprite)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	player.add_child(camera)

func _make_ui() -> void:
	var canvas := CanvasLayer.new()
	world_ui=canvas
	add_child(canvas)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	canvas.add_child(panel)
	location_label = Label.new()
	location_label.add_theme_font_size_override("font_size", 18)
	var header:=VBoxContainer.new()
	panel.add_child(header)
	header.add_child(location_label)
	ecology_speed_label=Label.new()
	header.add_child(ecology_speed_label)
	refresh_ecology_speed_label()
	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 14
	bottom.offset_right = -14
	bottom.offset_top = -100
	bottom.offset_bottom = -14
	canvas.add_child(bottom)
	message_label = Label.new()
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_label.add_theme_font_size_override("font_size", 18)
	bottom.add_child(message_label)
	message_label.text = HELP_TEXT

func vec(a: Array) -> Vector2i:
	return Vector2i(int(a[0]), int(a[1]))

func ecology_region_rect(id:int)->Rect2i:
	return ecology.active_region_rect(id) if ecology!=null else Ecology.region_rect(id)

func get_map_data(id: int) -> Dictionary:
	if is_cave_map(id):
		if ecology==null or not ecology.caves.has(Caves.map_cave(id)): return {}
		var c:Dictionary=ecology.caves[Caves.map_cave(id)]
		return {"map":{"id":id,"name":"常磐林缘 · 天然山洞","width":int(c.size[0]),"height":int(c.size[1]),"events":[]},"spec":{},"tiles":PackedByteArray()}
	if is_ecology_map(id):
		var region:=ecology_region_rect(id)
		return {"map":{"id":id,"name":"常磐林缘 · 西部" if id==FOREST_ID else "常磐林缘 · 东部水泽","width":region.size.x,"height":region.size.y,"events":[]},"spec":{},"tiles":PackedByteArray()}
	if loaded_maps.has(id):
		return loaded_maps[id]
	var m: Dictionary = world.get("maps", {}).get(str(id), {})
	if m.is_empty():
		return {}
	var s: Variant = JSON.parse_string(FileAccess.get_file_as_string(m.spec))
	if not s is Dictionary:
		return {}
	var b := FileAccess.get_file_as_bytes(s.tile_file)
	if b.size() != int(m.width) * int(m.height) * int(s.layers) * 2:
		return {}
	var record := {"map":m,"spec":s,"tiles":b}
	loaded_maps[id] = record
	return record

func in_bounds(p: Vector2i, m: Dictionary) -> bool:
	if is_ecology_map(int(m.id)): return ecology_region_rect(int(m.id)).has_point(p)
	if is_cave_map(int(m.id)):return ecology!=null and ecology.caves.has(Caves.map_cave(int(m.id))) and Caves.inside(ecology.caves[Caves.map_cave(int(m.id))],p)
	return p.x >= 0 and p.y >= 0 and p.x < int(m.width) and p.y < int(m.height)

func events_at(p: Vector2i, m: Dictionary) -> Array:
	var result: Array = []
	for e in m.events:
		var base := vec(e.cell)
		var extent := vec(e.size)
		if p.x >= base.x and p.x < base.x + extent.x and p.y <= base.y and p.y > base.y - extent.y:
			result.append(e)
	return result

func attribute(a: Array, i: int) -> int:
	return int(a[i]) if i >= 0 and i < a.size() else -1

func tile_id_at(record: Dictionary, p: Vector2i, z: int) -> int:
	var m: Dictionary = record.map
	var b: PackedByteArray = record.tiles
	return b.decode_u16((p.x + p.y * int(m.width) + z * int(m.width) * int(m.height)) * 2)

func tile_rule(record: Dictionary, id: int, bit: int, is_event: bool = false) -> int:
	# -1: continue to underlying layer, 0: blocked, 1: passable.
	var s: Dictionary = record.spec
	if id == 0:
		return -1
	var tag := attribute(s.terrain_tags, id)
	var pass_bits := attribute(s.passages, id)
	var priority := attribute(s.priorities, id)
	if tag == 13 or (tag == 15 and not is_event):
		return -1 # neutral / bridge above walker, as in original baseline
	if tag in [5,6,7,8,9] and not is_event:
		return 0 # no surfing ability in walking-only build
	if pass_bits < 0 or priority < 0 or (pass_bits & bit) != 0 or (pass_bits & 15) == 15:
		return 0
	return 1 if priority == 0 else -1

func directional_pass(record: Dictionary, p: Vector2i, d: int) -> bool:
	if record.is_empty() or not STEPS.has(d) or not in_bounds(p, record.map):
		return false
	if is_ecology_map(int(record.map.id)): return ecology!=null and ecology.walkable(p)
	if is_cave_map(int(record.map.id)):
		var c:Dictionary=ecology.caves[Caves.map_cave(int(record.map.id))]
		return Caves.fits(c,p,32.0) and int(c.get("river",{}).get("cells",{}).get(Caves.key(p),0))<2
	var bit := 1 << (floori(float(d) / 2) - 1)
	for e in events_at(p, record.map):
		var id: int = int(e.graphic.get("tile_id", 0))
		if not e.through and id > 0:
			var r := tile_rule(record, id, bit, true)
			if r >= 0: return r == 1
	for z in range(int(record.spec.layers)-1, -1, -1):
		var r := tile_rule(record, tile_id_at(record, p, z), bit)
		if r >= 0: return r == 1
	return true

func occupied(record: Dictionary, p: Vector2i) -> bool:
	if is_cave_map(int(record.map.id)): return Caves.occupied(ecology,Caves.map_cave(int(record.map.id)),p,str(ecology.get_meta("native_player_uid","")),false)
	if is_ecology_map(int(record.map.id)):
		for a in ecology.animals.values():
			if ecology.visible_body(a) and a.attached=="" and not Ecology.Profiles.airborne(a) and ecology.pos(a.cell)==p: return true
		return false
	for e in events_at(p, record.map):
		if not e.through and (str(e.graphic.get("character_name", "")) != "" or int(e.graphic.get("tile_id", 0)) > 0):
			return true
	return false

func can_walk(record: Dictionary, from: Vector2i, d: int) -> bool:
	if not STEPS.has(d): return false
	var to: Vector2i = from + STEPS[d]
	return directional_pass(record, from, d) and directional_pass(record, to, 10-d) and not occupied(record, to)

func standable(record: Dictionary, p: Vector2i) -> bool:
	# An existing save may share a ground cell with a moving wild animal.
	if not record.is_empty() and is_ecology_map(int(record.map.id)): return ecology!=null and ecology_region_rect(int(record.map.id)).has_point(p) and ecology.walkable(p)
	if record.is_empty() or not in_bounds(p, record.map) or occupied(record,p): return false
	for d in STEPS:
		if directional_pass(record,p,d): return true
	return false

func find_spawn(record: Dictionary, preferred: Vector2i) -> Vector2i:
	if standable(record, preferred): return preferred
	if record.is_empty(): return Vector2i(-1,-1)
	for r in range(1, maxi(int(record.map.width),int(record.map.height))):
		for y in range(-r,r+1):
			for x in range(-r,r+1):
				if maxi(absi(x),absi(y)) != r: continue
				var p := preferred + Vector2i(x,y)
				if standable(record,p): return p
	return Vector2i(-1,-1)

func load_map(id: int, target: Vector2i, facing: int = 0, allow_door_arrival: bool = false) -> bool:
	if is_cave_map(id): return enter_mountain(target,facing,id)
	if is_ecology_map(id): return enter_forest(id,target,facing)
	var r := get_map_data(id)
	if r.is_empty() or not in_bounds(target, r.map): return false
	if not standable(r,target):
		if not allow_door_arrival: return false
		# Exact original arrival can be on a door graphic; must have a legal adjacent exit.
		var can_leave := false
		for d in STEPS:
			if can_walk(r,target,d): can_leave = true
		if not can_leave: return false
	var packed := load(str(r.map.scene)) as PackedScene
	if packed == null: return false
	var new_map := packed.instantiate() as Node2D
	if new_map == null: return false
	if movement and movement.is_running(): movement.kill()
	busy = false
	if player.get_parent(): player.get_parent().remove_child(player)
	if is_instance_valid(map_node):
		remove_child(map_node)
		map_node.free()
	ecology_view=null; cave_view=null; gate_marker=null; world_ui.show()
	if ecology!=null: ecology.cave_player={}
	if ecology!=null: ecology.player_previous=Vector2i(-1,-1); ecology.player_obstacle=Vector2i(-1,-1)
	map_node = new_map
	add_child(map_node)
	map_id = id
	current = r.map
	spec = r.spec
	tiles = r.tiles
	cell = target
	if STEPS.has(facing): direction = facing
	_setup_render_layers()
	if id==ROAD_ID: add_gate_marker(actor_layer,ROAD_GATE,"林地入口 · Z")
	actor_layer.add_child(player)
	player.position = feet(cell)
	_update_sprite(0)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(current.width)*TILE
	camera.limit_bottom = int(current.height)*TILE
	camera.enabled = true
	camera.make_current()
	location_label.text = "%s  ·  %d" % [current.name,map_id]
	location_changed.emit(map_id,cell)
	return true

func add_gate_marker(parent:Node2D,at:Vector2i,label:String)->void:
	var marker:=Label.new(); marker.text=label; marker.position=feet(at)+Vector2(-53,-52)
	marker.add_theme_font_size_override("font_size",14); marker.add_theme_color_override("font_outline_color",Color("27382e")); marker.add_theme_constant_override("outline_size",5)
	marker.z_index=4; parent.add_child(marker); gate_marker=marker

func enter_forest(id:int,target:Vector2i,facing:int)->bool:
	var region:=ecology_region_rect(id)
	if ecology==null or not ecology.initialized or not region.has_point(target): return false
	# A loaded native body already passed the authoritative world validator.
	# Camera attachment does not insert another legacy collision body.
	var native:Dictionary=ecology.animals.get(ecology.get_meta("native_player_uid",""),{})
	if not ecology.walkable(target) and (native.is_empty() or not ecology.Entities.surface_passable(ecology,native,target)):return false
	if not (native.get("player_avatar",false) and not native.has("underground") and ecology.pos(native.cell)==target) and not ecology.SpatialMotion.player_clear(ecology,target,target): return false
	var view:=EcologyView.instantiate() as Node2D
	view.world=ecology; view.embedded=true; view.save_enabled=false; view.simulation_enabled=false; view.player_cell=target; view.render_region=region
	view.region_name=get_map_data(id).map.name
	view.embedded_speed=ecology_time_multiplier
	if movement and movement.is_running(): movement.kill()
	busy=false
	if player.get_parent(): player.get_parent().remove_child(player)
	if is_instance_valid(map_node): remove_child(map_node); map_node.free()
	map_node=view; ecology_view=view; add_child(view)
	view.skill_changed.connect(_commit_autosave)
	cave_view=null; ecology.cave_player={}
	actor_layer=view.actor_layer; actor_layer.add_child(player)
	map_id=id; current=get_map_data(id).map; spec={}; tiles=PackedByteArray(); cell=target
	ecology.player_obstacle=cell; ecology.player_previous=Vector2i(-1,-1)
	if STEPS.has(facing): direction=facing
	player.position=feet(cell); _update_sprite(0)
	camera.limit_left=region.position.x*TILE; camera.limit_top=region.position.y*TILE; camera.limit_right=region.end.x*TILE; camera.limit_bottom=region.end.y*TILE; camera.enabled=true; camera.make_current()
	world_ui.hide()
	gate_marker=null
	if id==FOREST_ID: add_gate_marker(actor_layer,FOREST_GATE,"返回1号道路 · Z")
	view.player.position=player.position; view.update_hud(); location_changed.emit(map_id,cell)
	return true

func enter_mountain(target:Vector2i,facing:int,id:int=Caves.MOUNTAIN_MAP)->bool:
	var cave_id:=Caves.map_cave(id)
	if ecology==null or not ecology.caves_enabled or not ecology.caves.has(cave_id): return false
	var r:=get_map_data(id)
	if not standable(r,target): return false
	var view:=CaveView.new()
	if not view.configure(ecology,cave_id): view.free(); return false
	if movement and movement.is_running(): movement.kill()
	busy=false
	if player.get_parent(): player.get_parent().remove_child(player)
	if is_instance_valid(map_node): remove_child(map_node); map_node.free()
	map_node=view; cave_view=view; ecology_view=null; gate_marker=null
	add_child(view); actor_layer=view.actor_layer; actor_layer.add_child(player)
	map_id=id; current=r.map; spec={}; tiles=PackedByteArray(); cell=target
	ecology.player_obstacle=Vector2i(-1,-1); ecology.player_previous=Vector2i(-1,-1)
	ecology.cave_player={"cave":cave_id,"cell":ecology.xy(cell)}
	if STEPS.has(facing): direction=facing
	player.position=feet(cell); _update_sprite(0)
	var bounds:=Caves.bounds(ecology.caves[cave_id])
	camera.limit_left=bounds.position.x*TILE; camera.limit_top=bounds.position.y*TILE; camera.limit_right=bounds.end.x*TILE; camera.limit_bottom=bounds.end.y*TILE
	camera.enabled=true; camera.make_current(); world_ui.show()
	location_label.text=current.name
	message_label.text="方向键 / WASD 行走 · Z 查看洞室 / 出口 · 地洞入口受体型限制"
	view.sync(0.0); location_changed.emit(map_id,cell)
	return true

func mountain_portal()->bool:
	if ecology==null or not ecology.caves_enabled: return false
	if is_cave_map(map_id):
		var c:Dictionary=ecology.caves[Caves.map_cave(map_id)]
		for e in c.portals:
			if e.get("aquatic",false) or not e.open or cell!=ecology.pos(e.inside): continue
			var p:Vector2i=ecology.pos(e.surface)
			if not load_map(Ecology.region_id(p),p,2): return false
			_commit_autosave(); return true
		if is_instance_valid(cave_view): message_label.text=cave_view.describe(cell)
		return true
	if not is_ecology_map(map_id): return false
	# The player must actually reach the mouth; the whole map is not a door.
	var portal:=Caves.portal_at(ecology,cell,true)
	if portal.is_empty(): return false
	var e:Dictionary=ecology.caves[portal.cave].portals[portal.index]
	if not load_map(Caves.cave_map(portal.cave),ecology.pos(e.inside),8): return false
	_commit_autosave(); return true

func ecology_portal()->bool:
	var target:Vector2i=cell+STEPS[direction]
	if map_id==ROAD_ID and (cell==ROAD_GATE or target==ROAD_GATE):
		if target==ROAD_GATE and cell!=ROAD_GATE and not can_walk(get_map_data(ROAD_ID),cell,direction): return false
		if not load_map(FOREST_ID,FOREST_GATE,6): return false
	elif map_id==FOREST_ID and (cell==FOREST_GATE or target==FOREST_GATE):
		if not load_map(ROAD_ID,ROAD_GATE,2): return false
	else: return false
	_commit_autosave(); return true

func _setup_render_layers() -> void:
	# Native lower layers render behind actors. Priority tiles enter a shared Y-sort layer.
	actor_layer = Node2D.new()
	actor_layer.name = "ActorsAndPriorityTiles"
	actor_layer.y_sort_enabled = true
	actor_layer.z_index = 1
	map_node.add_child(actor_layer)
	for z in range(int(spec.layers)):
		var ground := map_node.get_node("LegacyLayer_%d" % z) as TileMapLayer
		var above := TileMapLayer.new()
		above.name = "PriorityLayer_%d" % z
		above.tile_set = ground.tile_set
		above.y_sort_enabled = true
		actor_layer.add_child(above)
		for p in ground.get_used_cells():
			var td := ground.get_cell_tile_data(p)
			if int(td.get_custom_data("xp_priority")) > 0:
				td.y_sort_origin = int(td.get_custom_data("xp_priority"))*TILE
				above.set_cell(p,ground.get_cell_source_id(p),ground.get_cell_atlas_coords(p),ground.get_cell_alternative_tile(p))
				ground.erase_cell(p)
	var old := map_node.get_node("LegacyEvents") as Node2D
	var allowed: Dictionary = {}
	for e in current.events: allowed[int(e.id)] = e
	for marker in old.get_children():
		var eid := int(marker.get_meta("legacy_event_id"))
		if not allowed.has(eid):
			marker.visible = false
			continue
		marker.reparent(actor_layer,false)
		var e: Dictionary = allowed[eid]
		# Generated visual is first page. Never display the wrong conditional page.
		if int(e.page) != 0: marker.visible = false
		if e.always_on_top: marker.z_index = 2

func feet(p: Vector2i) -> Vector2:
	return Vector2(p.x*TILE+TILE/2.0,p.y*TILE+TILE)

func _update_sprite(frame: int) -> void:
	sprite.frame_coords = Vector2i(frame,floori(float(direction)/2)-1)

func edge_target(record: Dictionary, from: Vector2i, d: int) -> Dictionary:
	if is_cave_map(int(record.map.id)): return {}
	if is_ecology_map(int(record.map.id)):
		var target:Vector2i=from+STEPS[d]
		if not ecology.inside(target) or not ecology.walkable(from) or not ecology.walkable(target): return {}
		var dest_id:=Ecology.region_id(target)
		if dest_id==int(record.map.id) or occupied(get_map_data(dest_id),target): return {}
		return {"map":dest_id,"cell":target}
	var side: String = SIDES[d]
	var other_side: String = SIDES[10-d]
	for link in world.connections:
		var a: Array = link.duplicate()
		if int(a[3]) == int(record.map.id): a = [a[3],a[4],a[5],a[0],a[1],a[2]]
		if int(a[0]) != int(record.map.id) or a[1] != side or a[4] != other_side: continue
		var dest := get_map_data(int(a[3]))
		if dest.is_empty(): continue
		var along := from.x if side in ["N","S"] else from.y
		var q := along - int(a[2]) + int(a[5])
		var p := Vector2i.ZERO
		match other_side:
			"N": p = Vector2i(q,0)
			"S": p = Vector2i(q,int(dest.map.height)-1)
			"W": p = Vector2i(0,q)
			"E": p = Vector2i(int(dest.map.width)-1,q)
		if directional_pass(record,from,d) and directional_pass(dest,p,10-d) and not occupied(dest,p):
			return {"map":int(a[3]),"cell":p}
	return {}

func _door_at(target: Vector2i, trigger: int) -> Dictionary:
	for e in events_at(target,current):
		if e.transfer != null and int(e.trigger) == trigger:
			return e
	return {}

func _transfer(e: Dictionary) -> bool:
	var t: Dictionary = e.transfer
	var ok := load_map(int(t.map),vec(t.cell),int(t.direction),true)
	if ok:
		_commit_autosave()
		_say("进入 " + str(current.name),int(e.id),false)
	return ok

# Movement does not require serializing a 296-actor world every 150 ms.
# Use the existing save cadence for routine movement. Explicit saves, region
# transitions and close requests retain the original immediate commit path.
func _routine_position_save()->void:
	if ecology!=null and ecology.expanded_formal_kanto and autosave_enabled:
		live_save_dirty=true
		if not ecology_clock_enabled and not autosave_dirty:
			autosave_dirty=true; autosave_retry=2.0
	else: _commit_autosave()

func request_step(d: int, animate: bool = true) -> bool:
	if busy or dialog_open or not STEPS.has(d) or current.is_empty(): return false
	direction = d
	_update_sprite(0)
	var r := get_map_data(map_id)
	var target: Vector2i = cell + STEPS[d]
	if not in_bounds(target,current):
		var next := edge_target(r,cell,d)
		if not next.is_empty() and is_ecology_map(map_id) and is_ecology_map(next.map) and not ecology.SpatialMotion.player_clear(ecology,cell,next.cell): return false
		var ok := not next.is_empty() and load_map(next.map,next.cell,d)
		_commit_autosave()
		return ok
	var door := _door_at(target,1)
	if not door.is_empty() and directional_pass(r,cell,d):
		var ok := _transfer(door)
		if not ok: _commit_autosave()
		return ok
	if not can_walk(r,cell,d):
		if ecology==null or not ecology.expanded_formal_kanto: _commit_autosave()
		return false
	if is_ecology_map(map_id) and not ecology.SpatialMotion.player_clear(ecology,cell,target): return false
	if is_ecology_map(map_id):
		ecology.player_previous=cell if animate else Vector2i(-1,-1); ecology.player_obstacle=target
		ecology.notice_player_step(cell,target)
	if is_cave_map(map_id):
		if animate: ecology.cave_player.previous=ecology.xy(cell)
		else: ecology.cave_player.erase("previous")
	cell = target
	if is_cave_map(map_id): ecology.cave_player.cell=ecology.xy(cell)
	if not animate:
		player.position = feet(cell)
		_routine_position_save()
		location_changed.emit(map_id,cell)
		return true
	busy = true
	var finish := feet(cell)
	_update_sprite(1)
	movement = create_tween()
	movement.tween_property(player,"position",finish,step_duration)
	movement.parallel().tween_method(func(v: float): _update_sprite(1 if v < 0.5 else 3),0.0,1.0,step_duration)
	movement.finished.connect(func():
		busy = false
		if ecology!=null: ecology.player_previous=Vector2i(-1,-1)
		if ecology!=null: ecology.cave_player.erase("previous")
		_update_sprite(0)
		_routine_position_save()
		location_changed.emit(map_id,cell))
	return true

func _say(text: String, event_id: int, modal: bool) -> void:
	last_event = event_id
	last_message = text
	message_label.text = text
	dialog_open = modal
	interacted.emit(event_id,text)

func interact() -> bool:
	if busy or current.is_empty(): return false
	if dialog_open:
		dialog_open = false
		message_label.text = HELP_TEXT
		return true
	if ecology_portal(): return true
	if mountain_portal(): return true
	if is_ecology_map(map_id): return ecology_view.inspect_at(cell)
	var target: Vector2i = cell + STEPS[direction]
	for e in events_at(target,current):
		if int(e.trigger) != 0: continue
		if e.transfer != null: return _transfer(e)
		if not e.messages.is_empty():
			_say("\n".join(e.messages),int(e.id),true)
			return true
	return false

func save_position(path: String = SAVE_PATH) -> bool:
	# The canonical double-slot journal is the only persistent save owner.
	if path!=SAVE_PATH or autosave_path!=SAVE_PATH: return false
	return _commit_autosave()

func snapshot() -> Dictionary:
	return {"schema":2,"map":map_id,"cell":[cell.x,cell.y],"direction":direction,"ecology_space_mode":EcologyRelease.mode(ecology),"ecology":ecology.snapshot()}

func apply_snapshot(value: Variant) -> bool:
	if not value is Dictionary or (value.get("schema")!=1 and value.get("schema")!=2) or not value.get("cell") is Array or value.cell.size()!=2: return false
	for n in [value.get("map"),value.get("direction"),value.cell[0],value.cell[1]]:
		if not (n is int or n is float) or float(n)!=floor(float(n)): return false
	if not STEPS.has(int(value.direction)): return false
	var replacement:=Ecology.new()
	if value.get("ecology",{}).get("test_profile","") in ["kanto_large_v2","kanto_large_v3"]:
		replacement.configure_kanto_test_profile(value.ecology.test_profile=="kanto_large_v3")
	replacement.caves_enabled=ecology_caves_enabled
	replacement.environment_enabled=ecology_environment_enabled
	replacement.rodent_family_enabled=ecology_rodents_enabled
	var notice:=""
	if not EcologyRelease.can_open(value,ecology_spatial_enabled,ecology_size_enabled,ecology_realtime_enabled,ecology_continuous_ground_enabled,ecology_continuous_space_enabled): return false
	replacement.spatial_motion_enabled=EcologyRelease.saved_mode(value)==EcologyRelease.SPATIAL
	replacement.realtime_combat_enabled=ecology_realtime_enabled and ecology_size_enabled and ecology_spatial_enabled
	replacement.continuous_ground_enabled=ecology_continuous_ground_enabled and replacement.realtime_combat_enabled
	replacement.continuous_space_enabled=ecology_continuous_space_enabled and replacement.continuous_ground_enabled
	if int(value.schema)==2:
		if not replacement.restore(value.get("ecology")): return false
	else:
		if is_ecology_map(int(value.map)) or is_cave_map(int(value.map)): return false
		# Old position-only save has no ecology; initialize once on migration.
		if ecology!=null and ecology.initialized: replacement=ecology
		else: replacement.bird_family_enabled=ecology_birds_enabled; replacement.setup()
	if ecology_spatial_enabled and not replacement.spatial_motion_enabled:
		if not EcologyRelease.promote(replacement):
			notice="旧生态位置尚不满足新版空域约束，继续使用稳定模式；未移动或重置个体。"
	if ecology_size_enabled and replacement.spatial_motion_enabled and not EcologyRelease.promote_size(replacement,vec(value.cell) if is_ecology_map(int(value.map)) else Vector2i(-1,-1)):
		notice="当前个体或活动尚不满足体型迁移条件，保留原模式、位置及存档。"
	if ecology_realtime_enabled and replacement.size_variation_enabled and replacement.duels.is_empty(): replacement.realtime_combat_enabled=true
	if ecology_continuous_ground_enabled and replacement.realtime_combat_enabled and replacement.duels.is_empty() and replacement.activities.is_empty(): replacement.continuous_ground_enabled=true
	if ecology_continuous_space_enabled and replacement.continuous_ground_enabled and replacement.duels.is_empty() and replacement.activities.is_empty(): replacement.continuous_space_enabled=true
	var previous=ecology; ecology=replacement
	if load_map(int(value.map),vec(value.cell),int(value.direction),true):
		dialog_open=false
		ecology_release_notice=notice
		if notice!="": location_label.text=notice
		return true
	ecology=previous
	return false

func _resume_autosave() -> bool:
	for candidate in autosave_store.candidates():
		# A stale position-only prototype is not a recovery substitute for
		# a damaged authoritative world. Preserve both slots for recovery.
		if candidate.revision==0 and (FileAccess.file_exists(autosave_path+".a") or FileAccess.file_exists(autosave_path+".b")): continue
		# A newer valid spatial save must not be silently replaced with an
		# older stable slot when the feature switch is rolled back.
		if not EcologyRelease.can_open(candidate.state,ecology_spatial_enabled,ecology_size_enabled,ecology_realtime_enabled,ecology_continuous_ground_enabled,ecology_continuous_space_enabled):
			ecology_release_notice="存档空域版本与当前运行模式不兼容，已禁止自动回退旧进度或覆盖存档。"
			return false
		if not apply_snapshot(candidate.state):
			if autosave_suspended:return false
			continue
		autosave_store.adopt(candidate)
		autosave_last = snapshot()
		if candidate.revision==0 or int(candidate.state.schema)==1:
			autosave_last={}
			_commit_autosave()
		return true
	return false

func _commit_autosave() -> bool:
	if not autosave_enabled or autosave_suspended or autosave_store==null or busy or current.is_empty(): return false
	if ecology!=null and ecology.biology_pending():
		# Never write a half-completed logical world tick.
		autosave_dirty=true; autosave_retry=0.25; return false
	var state := snapshot()
	if state==autosave_last:
		autosave_dirty=false
		return true
	if save_queue!=null:
		if save_queue.failed:
			autosave_suspended=true; message_label.text="存档失败，已停止自动写入，旧文件保留。"; return false
		save_queue.enqueue(state)
		autosave_last=state; autosave_dirty=false
		return true
	if not autosave_store.commit(state):
		autosave_dirty=true
		autosave_retry=1.0
		location_label.text = "%s · 存档失败，正在重试" % current.name
		return false
	autosave_last=state
	autosave_dirty=false
	location_label.text = "%s  ·  %d  ·  已保存" % [current.name,map_id]
	return true

func _process(delta: float) -> void:
	if frame_profile_enabled:frame_profile={}
	var profile_start:=Time.get_ticks_usec() if frame_profile_enabled else 0
	if save_queue!=null:
		save_queue.poll()
		if save_queue.failed:
			autosave_suspended=true
			if is_instance_valid(ecology_view): ecology_view.save_blocked=true
			location_label.text="存档失败，旧文件保留"
	profile_frame_stage("save_poll",profile_start)
	# One clock for both the visible forest and the off-screen forest.
	if ecology_clock_enabled and not autosave_suspended and ecology!=null and ecology.initialized:
		if ecology.realtime_combat_enabled:
			ecology.player_obstacle=cell if not observation_mode and is_ecology_map(map_id) else Vector2i(-1,-1)
			var live:bool=ecology.expanded_formal_kanto
			if live:
				ecology.set_meta("lod_motion_stride",6)
				var focus:=Vector2i(-1,-1)
				var radius:=32
				if is_ecology_map(map_id):
					focus=cell
					if is_instance_valid(camera):
						var view_size:=get_viewport_rect().size/camera.zoom
						radius=maxi(radius,ceili(maxf(view_size.x,view_size.y)/64.0)+12)
				ecology.set_meta("lod_motion_focus",focus)
				ecology.set_meta("lod_motion_radius",radius)
				ecology.set_meta("lod_cave_focus",Caves.map_cave(map_id) if is_cave_map(map_id) else "")
				ecology.set_meta("habitat_owner_enabled",habitat_owner_mode_enabled)
				ecology.cohort_focus_changed()
				# Local off-camera population shares the existing cohort decision
				# owner; the camera margin and player/cave gates retain native detail.
				ecology.set_meta("local_cohort_policy",true)
				ecology.set_meta("remote_cohort_enabled",true)
				# Off-camera ordinary jobs use independent one-second deadlines.
				# Visible/sensitive jobs and combat retain the fixed-step owner.
				ecology.set_meta("lod_event_queue",true)
				ecology.set_meta("mixed_motion_deadlines",true)
				ecology.set_meta("persistent_motion_deadlines",true)
				ecology.set_meta("local_rare_motion",true)
				ecology.set_meta("cohort_travel_enabled",cohort_travel_mode_enabled)
				ecology.set_meta("cohort_scoped_admission",true)
				ecology.set_meta("cohort_supply_routes",true)
				ecology.set_meta("local_cohort_allocation",true)
				ecology.set_meta("live_archive_enabled",not habitat_owner_mode_enabled)
				ecology.set_meta("cohort_clock_enabled",not habitat_owner_mode_enabled)
				ecology.set_meta("cohort_group_supply_enabled",true)
				ecology.set_meta("cohort_conflicts_enabled",true)
				ecology.set_meta("sparse_local_route_mask",true)
				ecology.set_meta("remote_macro_enabled",false)
			var now:=Time.get_ticks_usec()
			var wall_delta:float=float(now-live_clock_wall_usec)/1000000.0 if live_clock_wall_usec>0 else delta
			live_clock_wall_usec=now
			# Keep every requested tick as debt until actually executed. No
			# silent clipping to 0.25s and no fake clock/biological progress.
			var seconds:=requested_ecology_seconds(wall_delta if live else delta)
			var before:int=fixed_clock_position() if live else 0
			profile_start=Time.get_ticks_usec() if frame_profile_enabled else 0
			live_last_sim_budget_usec=live_simulation_budget() if live else 0
			var flags:int=ecology.advance_realtime(seconds,live_last_sim_budget_usec)
			profile_frame_stage("simulation",profile_start)
			if live: sample_live_speed(wall_delta,fixed_clock_position()-before)
			if live:
				live_view_elapsed+=delta; live_save_elapsed+=delta
				live_view_dirty=live_view_dirty or flags!=0; live_save_dirty=live_save_dirty or flags!=0
				if live_view_dirty and live_view_elapsed>=0.20:
					profile_start=Time.get_ticks_usec() if frame_profile_enabled else 0
					if is_instance_valid(ecology_view): ecology_view.sync_actors()
					profile_frame_stage("view_sync",profile_start)
					live_view_dirty=false; live_view_elapsed=0.0
				if live_save_dirty and live_save_elapsed>=3.0 and not busy:
					profile_start=Time.get_ticks_usec() if frame_profile_enabled else 0
					if _commit_autosave():
						live_save_dirty=false; live_save_elapsed=0.0
					profile_frame_stage("save_submit",profile_start)
			elif flags!=0:
				if is_instance_valid(ecology_view): ecology_view.sync_actors()
				_commit_autosave()
		else:
			ecology_elapsed+=delta*ecology_time_multiplier
			if ecology_elapsed>=0.8:
				ecology_elapsed-=0.8
				ecology.player_obstacle=cell if not observation_mode and is_ecology_map(map_id) else Vector2i(-1,-1)
				ecology.tick()
				if is_instance_valid(ecology_view): ecology_view.sync_actors()
				_commit_autosave()
	else:
		live_clock_wall_usec=0
	profile_start=Time.get_ticks_usec() if frame_profile_enabled else 0
	if is_instance_valid(ecology_view):
		ecology_view.player.position=player.position; ecology_view.player_cell=cell
		ecology_view.embedded_visual_tick(delta)
	if is_instance_valid(cave_view):
		if is_cave_map(map_id) and ecology!=null:
			var c:Dictionary=ecology.caves.get(Caves.map_cave(map_id),{})
			if not c.is_empty() and (int(current.width)!=int(c.size[0]) or int(current.height)!=int(c.size[1])):
				current.width=int(c.size[0]);current.height=int(c.size[1])
				var bounds:=Caves.bounds(c)
				camera.limit_left=bounds.position.x*TILE;camera.limit_top=bounds.position.y*TILE;camera.limit_right=bounds.end.x*TILE;camera.limit_bottom=bounds.end.y*TILE
		cave_view.sync(delta)
	profile_frame_stage("presentation",profile_start)
	if autosave_dirty and not busy:
		autosave_retry-=delta
		if autosave_retry<=0.0: _commit_autosave()

func _notification(what: int) -> void:
	# If closed mid-step, retain the last completed position, not the tween target.
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not busy and not observation_mode:
		if ecology!=null and ecology.biology_pending(): ecology.advance_biology()
		_commit_autosave()

func _exit_tree()->void:
	if save_queue!=null: save_queue.drain()

func restore_position(path: String = SAVE_PATH) -> bool:
	if busy or not autosave_enabled or path!=SAVE_PATH or autosave_path!=SAVE_PATH or autosave_store==null: return false
	return _resume_autosave()

func request_wild_spar()->bool:
	if busy or dialog_open or not is_ecology_map(map_id) or autosave_suspended or not is_instance_valid(ecology_view): return false
	if not EcologyBattlePort.request(ecology_view,cell): return false
	_commit_autosave()
	return true

func wild_battle_actor(uid:String)->Dictionary:
	return EcologyBattlePort.actor(ecology,uid)

func wild_battle_receipts(kind:String,after:int)->Dictionary:
	return EcologyBattlePort.receipts(ecology,kind,after)

func _physics_process(_delta: float) -> void:
	if not input_enabled or busy or dialog_open: return
	if Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S): request_step(2)
	elif Input.is_action_pressed("ui_left") or Input.is_physical_key_pressed(KEY_A): request_step(4)
	elif Input.is_action_pressed("ui_right") or Input.is_physical_key_pressed(KEY_D): request_step(6)
	elif Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W): request_step(8)

func refresh_ecology_speed_label()->void:
	if is_instance_valid(ecology_speed_label): ecology_speed_label.text="目标 ×%d | 实际 ×%.2f  [1 / 4 / 2 / 3 / T]"%[int(ecology_time_multiplier),live_actual_speed]

func set_ecology_speed(value:float)->void:
	if value not in [1.0,3.0,5.0,10.0]: return
	ecology_time_multiplier=value
	refresh_ecology_speed_label()
	if is_instance_valid(ecology_view):
		ecology_view.embedded_speed=value
		ecology_view.update_hud()

func _unhandled_key_input(event: InputEvent) -> void:
	if not input_enabled or not event is InputEventKey or not event.pressed or event.echo: return
	if event.keycode in [KEY_1,KEY_KP_1]: set_ecology_speed(1.0)
	elif event.keycode in [KEY_4,KEY_KP_4]: set_ecology_speed(3.0)
	elif event.keycode in [KEY_2,KEY_KP_2]: set_ecology_speed(5.0)
	elif event.keycode in [KEY_3,KEY_KP_3]: set_ecology_speed(10.0)
	elif event.keycode==KEY_T: set_ecology_speed(1.0 if ecology_time_multiplier!=1.0 else 10.0)
	elif event.keycode in [KEY_Z,KEY_ENTER,KEY_SPACE]: interact()
	elif event.keycode == KEY_F5:
		if _commit_autosave(): _say("进度已提交保存",-1,false)
	elif event.keycode == KEY_H and is_instance_valid(ecology_view):
		ecology_view.hud_canvas.visible=not ecology_view.hud_canvas.visible
		if is_instance_valid(gate_marker): gate_marker.visible=ecology_view.hud_canvas.visible
	elif event.keycode == KEY_B and not busy and not dialog_open and is_instance_valid(ecology_view) and not autosave_suspended:
		request_wild_spar()
	elif event.keycode == KEY_G and not busy and not dialog_open and is_instance_valid(ecology_view) and not autosave_suspended:
		ecology_view.request_rampage(cell)
	elif event.keycode == KEY_R and not busy and not dialog_open and is_instance_valid(ecology_view) and not autosave_suspended:
		if event.ctrl_pressed: ecology_view.request_research_editor(cell)
		elif ecology_view.request_research(cell,event.shift_pressed): _commit_autosave()
