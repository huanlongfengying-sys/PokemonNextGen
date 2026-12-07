extends SceneTree

const DIRS := [2,4,6,8]
var game
var failed: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, name: String) -> void:
	checks += 1
	if ok: print("PASS ",name)
	else:
		failed.append(name)
		printerr("FAIL ",name)

func path_to(test: Callable) -> Array:
	var record: Dictionary = game.get_map_data(game.map_id)
	var queue: Array[Vector2i] = [game.cell]
	var prev: Dictionary = {game.cell:null}
	var steps: Dictionary = {}
	var i := 0
	while i < queue.size():
		var p := queue[i]
		i+=1
		if test.call(p):
			var route: Array = []
			while prev[p] != null:
				route.push_front(steps[p])
				p = prev[p]
			return [true,route]
		for d in DIRS:
			var q: Vector2i = p + game.STEPS[d]
			if prev.has(q) or not game.can_walk(record,p,d): continue
			# Never walk through another physical transfer while routing a local path.
			var portal := false
			for e in game.events_at(q,record.map):
				if e.transfer != null and int(e.trigger)==1: portal = true
			if portal: continue
			prev[q]=p
			steps[q]=d
			queue.append(q)
	return [false,[]]

func walk_route(route: Array) -> bool:
	for d in route:
		if not game.request_step(d,false): return false
	return true

func go_edge(to_map: int) -> bool:
	var d_found := 0
	var rec: Dictionary = game.get_map_data(game.map_id)
	var route := path_to(func(p: Vector2i):
		for d in DIRS:
			if game.in_bounds(p+game.STEPS[d],rec.map): continue
			var q: Dictionary = game.edge_target(rec,p,d)
			if not q.is_empty() and q.map == to_map: return true
		return false)
	if not route[0] or not walk_route(route[1]): return false
	for d in DIRS:
		if game.in_bounds(game.cell+game.STEPS[d],rec.map): continue
		var q: Dictionary = game.edge_target(rec,game.cell,d)
		if not q.is_empty() and q.map == to_map: d_found=d; break
	print("EDGE route steps=",route[1].size()," from=",game.map_id," at=",game.cell," dir=",d_found," to=",to_map)
	return d_found != 0 and game.request_step(d_found,false) and game.map_id==to_map

func go_door(event_id: int, to_map: int) -> bool:
	var rec: Dictionary=game.get_map_data(game.map_id)
	var event: Dictionary={}
	for e in rec.map.events:
		if int(e.id)==event_id: event=e; break
	if event.is_empty() or event.transfer==null: return false
	var pos: Vector2i=game.vec(event.cell)
	var route:=path_to(func(p: Vector2i):
		for d in DIRS:
			if p+game.STEPS[d]==pos and game.directional_pass(rec,p,d): return true
		return false)
	if not route[0] or not walk_route(route[1]): return false
	for d in DIRS:
		if game.cell+game.STEPS[d]==pos:
			print("DOOR event=",event_id," steps=",route[1].size()," from=",game.map_id," at=",game.cell," to=",to_map)
			return game.request_step(d,false) and game.map_id==to_map
	return false

func run() -> void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_enabled=false
	root.add_child(game)
	game.input_enabled=false
	await process_frame
	check(game.map_id==2033,"main scene starts in original Pallet Town")
	check(game.sprite.texture!=null and game.sprite.hframes==4 and game.sprite.vframes==4,"original 4x4 player sheet")
	check(game.world.player_source=="Graphics/Characters/FA_trchar000_1.png" and FileAccess.get_sha256("res://runtime/data/player_walk.png")==game.world.player_sha256,"verified real character sheet not connection marker")
	check(game.camera.is_current() and game.camera.limit_right==75*32,"active bounded camera")
	check(game.player.position==game.feet(game.cell),"initial player feet aligned")
	var rec: Dictionary=game.get_map_data(game.map_id)
	var open_dir := 0
	for d in DIRS:
		if game.can_walk(rec,game.cell,d): open_dir=d; break
	var before: Vector2i=game.cell
	game.input_enabled=true
	if open_dir!=0:
		var key: String={2:"ui_down",4:"ui_left",6:"ui_right",8:"ui_up"}[open_dir]
		Input.action_press(key)
		await physics_frame
		await physics_frame
		Input.action_release(key)
		game.input_enabled=false
		check(game.busy,"actual input starts animated step")
		await create_timer(0.25).timeout
		check(not game.busy and game.cell==before+game.STEPS[open_dir] and game.player.position.is_equal_approx(game.feet(game.cell)),"animated input ends at exact grid cell")
	else: check(false,"spawn has legal step")
	var collision_case:=path_to(func(p: Vector2i):
		for d in DIRS:
			var q: Vector2i=p+game.STEPS[d]
			if game.in_bounds(q,rec.map) and not game.can_walk(rec,p,d) and not game.occupied(rec,q) and game.directional_pass(rec,p,d) and not game.directional_pass(rec,q,10-d): return true
		return false)
	var terrain_ok:=false
	if collision_case[0] and walk_route(collision_case[1]):
		for d in DIRS:
			var p: Vector2i=game.cell; var q: Vector2i=p+game.STEPS[d]
			if game.in_bounds(q,rec.map) and not game.occupied(rec,q) and game.directional_pass(rec,p,d) and not game.directional_pass(rec,q,10-d):
				terrain_ok=not game.request_step(d,false) and game.cell==p; break
	check(terrain_ok,"reverse destination passage blocks real terrain")
	var npc_case:=path_to(func(p: Vector2i):
		for d in DIRS:
			var q: Vector2i=p+game.STEPS[d]
			if not game.occupied(rec,q): continue
			for e in game.events_at(q,rec.map):
				if not e.through and str(e.graphic.character_name)!="" and e.transfer==null and int(e.trigger)==0: return true
		return false)
	var npc_ok:=false
	if npc_case[0] and walk_route(npc_case[1]):
		for d in DIRS:
			var p: Vector2i=game.cell; var q: Vector2i=p+game.STEPS[d]
			for e in game.events_at(q,rec.map):
				if not e.through and str(e.graphic.character_name)!="" and e.transfer==null and int(e.trigger)==0:
					npc_ok=not game.request_step(d,false) and game.cell==p; break
			if npc_ok: break
	check(npc_ok,"real non-through NPC blocks movement")
	var talk_route:=path_to(func(p: Vector2i):
		for d in DIRS:
			for e in game.events_at(p+game.STEPS[d],rec.map):
				if int(e.trigger)==0 and not e.messages.is_empty(): return true
		return false)
	var talk_ok:=false
	if talk_route[0] and walk_route(talk_route[1]):
		for d in DIRS:
			for e in game.events_at(game.cell+game.STEPS[d],rec.map):
				if int(e.trigger)==0 and not e.messages.is_empty():
					game.direction=d
					talk_ok=game.interact() and game.last_message=="\n".join(e.messages) and game.dialog_open
					break
			if talk_ok: break
	check(talk_ok,"actual original text interaction")
	check(game.dialog_open and not game.request_step(2,false),"dialog blocks movement")
	check(game.interact() and not game.dialog_open,"dialog closes")
	check(go_door(9,2042),"actual home entrance transfer")
	check(game.cell==Vector2i(3,8),"exact legacy interior arrival")
	check(go_door(4,2033),"actual home exit transfer")
	check(game.cell==Vector2i(13,28),"exact legacy exterior arrival")
	check(go_edge(2076),"Pallet Town to canonical Route 1 boundary")
	check(go_edge(2043),"Route 1 to Viridian City boundary")
	var saved_map: int=game.map_id; var saved_cell: Vector2i=game.cell; var saved_d: int=game.direction
	var path: String="user://nextgen_qa_overworld_"+str(Time.get_ticks_msec())+".json"
	check(game.save_position(path),"independent new save writes")
	check(go_edge(2076),"reverse Viridian City to Route 1 boundary")
	check(game.restore_position(path) and game.map_id==saved_map and game.cell==saved_cell and game.direction==saved_d,"save restore exact map cell direction")
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(not game.load_map(999999,Vector2i.ZERO),"unsupported map rejected")
	check(game.map_id==saved_map and game.cell==saved_cell,"failed transfer preserves current state")
	print(JSON.stringify({"checks":checks,"failed":failed,"final_map":game.map_id,"final_cell":[game.cell.x,game.cell.y]}))
	quit(0 if failed.is_empty() else 1)
