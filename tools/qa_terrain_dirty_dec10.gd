extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
var checks:=0;var failed:=0
func ck(ok:bool,label:String):
	checks+=1;failed+=int(not ok);print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var v=g.ecology_view
	var p:=Vector2i(-1,-1)
	for y in range(60,w.map_height-4):
		for x in range(4,w.map_width-4):
			var q:=Vector2i(x,y)
			if H.height(w,q)<H.STEP or w.resource_at(q)!="" or w.Caves.near_portal(w,q,2) or not w.walkable(q):continue
			if w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),q)<=1):continue
			if not w.SpatialMotion.player_clear(w,q,q):continue
			p=q;break
		if p.x>=0:break
	ck(p.x>=0 and g.load_map(w.region_id(p),p,2),"real erodible terrain loaded")
	if p.x<0:quit(1);return
	g.camera.reset_smoothing()
	for i in range(8):await process_frame
	v=g.ecology_view;v.refresh_sections()
	var t:TileMapLayer=v.get_node("Terrain")
	var before_count:int=v.terrain_cells_written;var previous:int=H.height(w,p);var total:int=t.get_used_cells().size()
	H.erosion_work(w,p,H.EROSION_WORK)
	ck(H.commit_erosion(w)==1 and H.height(w,p)==previous-H.STEP,"real paid erosion changes one support")
	v.refresh_sections()
	var actual:int=v.terrain_cells_written-before_count
	print("DIRTY_RENDER old_full_cells=",total," actual_cells=",actual)
	ck(actual>0 and actual<=5,"only changed cell and cardinal neighbours rewritten")
	var alt:int=t.get_cell_alternative_tile(p);var atlas:=t.tile_set.get_source(t.get_cell_source_id(p)) as TileSetAtlasSource
	var td:=atlas.get_tile_data(t.get_cell_atlas_coords(p),alt)
	ck(td.texture_origin.y==H.display_height(w,p),"new render height matches physical support")
	before_count=v.terrain_cells_written
	v.refresh_sections();ck(v.terrain_cells_written==before_count,"stationary camera does not rewrite terrain")
	var far:=Vector2i(-1,-1)
	for y in range(4,w.map_height-4):
		for x in range(4,w.map_width-4):
			var q:=Vector2i(x,y)
			if v.visual_region().grow(2).has_point(q) or H.height(w,q)<H.STEP or w.resource_at(q)!="" or w.Caves.near_portal(w,q,2):continue
			if w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),q)<=1):continue
			far=q;break
		if far.x>=0:break
	ck(far.x>=0,"distant erosion fixture")
	if far.x>=0:
		H.erosion_work(w,far,H.EROSION_WORK);ck(H.commit_erosion(w)==1,"real distant erosion committed")
		v.refresh_sections();ck(v.terrain_cells_written==before_count,"distant edits do not rewrite visible tiles")
		ck(g.load_map(w.region_id(far),far,2),"move camera to edited terrain")
		g.camera.reset_smoothing();await process_frame
		v=g.ecology_view;v.refresh_sections();t=v.get_node("Terrain")
		var src:=t.tile_set.get_source(t.get_cell_source_id(far)) as TileSetAtlasSource
		var data:=src.get_tile_data(t.get_cell_atlas_coords(far),t.get_cell_alternative_tile(far))
		ck(data.texture_origin.y==H.display_height(w,far),"distant edit correctly appears on arrival")
	print("TERRAIN_DIRTY_RESULT ",checks-failed,"/",checks)
	root.remove_child(g);g.free();quit(int(failed>0))
