extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var ordinary:=Model.new(); ordinary.setup(19)
	var old:=ordinary.snapshot()
	check(ordinary.map_width==64 and ordinary.map_height==48 and not old.has("test_profile"),"ordinary dimensions and snapshot contract")
	check(ordinary.active_region_rect(Model.WEST_ID)==Rect2i(0,0,32,48) and ordinary.active_region_rect(Model.EAST_ID)==Rect2i(32,0,32,48),"ordinary region bounds unchanged")
	var w:=Model.new(); w.configure_kanto_test_profile(); w.environment_enabled=true; w.caves_enabled=true; w.setup(19)
	check(w.initialized and w.map_width==192 and w.map_height==144 and w.ground_path.region==Rect2i(0,0,192,144),"opt-in 192 x 144 geometry")
	check(w.active_region_rect(Model.WEST_ID)==Rect2i(0,0,32,144) and w.active_region_rect(Model.EAST_ID)==Rect2i(32,0,160,144),"expanded regions cover full formal map")
	check(w.animals.is_empty(),"large profile does not inherit old evolved trial founders")
	check(w.resources.has("tree:00") and w.resources.has("water:pond") and w.resources.has("tree:0800"),"original IDs and added habitat resources")
	check(w.water_cells.size()>1000 and w.resources["water:pond"].stock==w.resources["water:pond"].capacity,"distributed finite watershed")
	check(w.caves.size()>2 and w.caves.has(w.Caves.MOUNTAIN_ID),"original cave ID retained with added underground burrows")
	var reachable:=true
	for p in [Vector2i(8,8),Vector2i(73,8),Vector2i(136,8),Vector2i(8,56),Vector2i(72,56),Vector2i(136,56),Vector2i(8,104),Vector2i(72,104),Vector2i(136,104)]:
		if not w.walkable(p) or w.route(Vector2i(16,16),p).is_empty(): reachable=false
	check(reachable,"all nine land sectors connected by legal traversal")
	var supply_ok:=true
	for sy in range(3):
		for sx in range(3):
			var trees:=0; var flowers:=0; var banks:=0
			var sector:=Rect2i(sx*64,sy*48,64,48)
			for r in w.resources.values():
				if not sector.has_point(w.pos(r.cell)): continue
				if r.kind=="tree" and r.stock>0: trees+=1
				if r.kind=="flower" and r.stock>0: flowers+=1
			for p in w.banks:
				if sector.has_point(p): banks+=1
			if trees<15 or flowers<20 or banks<10: supply_ok=false
	check(supply_ok,"finite food shelter and water approaches distributed across nine sectors")
	var s:=w.snapshot(); check(s.get("test_profile")=="kanto_large_v2","expanded snapshot marked")
	var replay:=Model.new(); replay.configure_kanto_test_profile(); replay.environment_enabled=true; replay.caves_enabled=true
	check(replay.restore(s) and replay.animals.size()==w.animals.size() and replay.water_cells==w.water_cells,"isolated reload retains positions and does not reseed")
	check(not ordinary.restore(s) and not replay.restore(old),"profiles reject each other's snapshots")
	var lab=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	lab.world=w; lab.save_enabled=false; lab.simulation_enabled=false; lab.player_cell=Vector2i(136,56); root.add_child(lab)
	await process_frame
	check(lab.render_ready and not lab.save_enabled and lab.render_region==Rect2i(0,0,192,144),"same renderer uses isolated large region")
	check(lab.camera.limit_right==6144 and lab.camera.limit_bottom==4608 and lab.camera.is_current(),"camera follows full map bounds")
	var seam:=Vector2i(-1,-1)
	for y in range(4,44):
		var p:=Vector2i(63,y)
		if w.walkable(p) and w.walkable(p+Vector2i.RIGHT) and w.SpatialMotion.player_clear(w,p,p+Vector2i.RIGHT): seam=p; break
	if seam.x>=0:
		lab.player_cell=seam; lab.player.position=lab.feet(seam); w.player_obstacle=seam
		Input.action_press("ui_right"); lab.move_player(0.0); Input.action_release("ui_right")
		lab.move_player(lab.WALK_SECONDS)
	check(seam.x>=0 and lab.player_cell==seam+Vector2i.RIGHT and not lab.walking,"physical player step crosses old to new map seam")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var im:Image=root.get_texture().get_image()
		check(im.save_png(ProjectSettings.globalize_path("res://.codex-maker/kanto_stage_a_render.png"))==OK,"actual rendered map frame saved")
	print("KANTO_STAGE_A ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
