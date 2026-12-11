extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func _initialize():call_deferred("run")
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var p:=Vector2i(-1,-1);var bank:=Vector2i(-1,-1)
	for value in w.water_cells.values():
		var q:Vector2i=w.pos(value)
		if H.waterfall_drop(w,q)<=H.MAX_WALK_RISE:continue
		for dy in range(-8,9):
			for dx in range(-8,9):
				var b:=q+Vector2i(dx,dy)
				if w.inside(b) and w.region_id(b)==w.region_id(q) and w.walkable(b) and w.SpatialMotion.player_clear(w,b,b):bank=b;break
			if bank.x>=0:break
		if bank.x>=0:p=q;break
	if p.x<0 or not g.load_map(w.region_id(bank),bank,2):quit(1);return
	g.camera.reset_smoothing();g.camera.force_update_scroll();await process_frame
	var v=g.ecology_view;v.refresh_sections();v.sync_water_state()
	var layer:TileMapLayer=v.height_waterfall_layer
	var original:Vector2=g.camera.offset
	var cached:Dictionary=v.waterfall_candidates.duplicate()
	var a:bool=cached.has(p) and layer.get_cell_source_id(p)>=0
	print("FALL_VISIBLE ",a," candidates ",cached.size())
	# Change only the camera, not the world or section owner.
	g.set_process(false)
	g.camera.offset=Vector2(2000,2000);g.camera.force_update_scroll()
	v.sync_waterfall_visibility()
	var b:bool=layer.get_cell_source_id(p)<0 and v.waterfall_candidates==cached
	print("FALL_CULLED ",b," rect ",v.camera_cells()," at ",p," tile ",layer.get_cell_source_id(p)," cached ",v.waterfall_candidates==cached)
	g.camera.offset=original;g.camera.reset_smoothing();g.camera.force_update_scroll()
	v.sync_waterfall_visibility()
	var c:bool=layer.get_cell_source_id(p)>=0 and v.waterfall_candidates==cached
	print("FALL_RETURN ",c," cached without water rescan")
	root.remove_child(g);g.free();quit(int(not (a and b and c)))
