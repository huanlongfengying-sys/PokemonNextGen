extends SceneTree
var checks:=0;var failures:=0
func ck(ok:bool,label:String):
	checks+=1;failures+=int(not ok);print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func baseline(v,w)->Array:
	var area:Rect2i=v.visual_region().grow(2).intersection(v.render_region)
	var out:Array=[]
	for r in w.resources.values():
		if area.has_point(w.pos(r.cell)):out.append(r.id)
	out.sort();return out
func indexed(v)->Array:
	v.local_resource_minute=-1
	var out:Array=v.visible_resources().map(func(r):return r.id);out.sort();return out
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var v=g.ecology_view
	ck(indexed(v)==baseline(v,w),"indexed visible resources exactly match full scan")
	var b:=Time.get_ticks_usec()
	for i in range(100):baseline(v,w)
	var old:=Time.get_ticks_usec()-b;b=Time.get_ticks_usec()
	for i in range(100):indexed(v)
	var fresh:=Time.get_ticks_usec()-b
	print("RENDER_RESOURCE rows ",w.resources.size()," -> ",v.resource_render_candidates," baseline_us ",old," indexed_us ",fresh)
	ck(v.resource_render_candidates<w.resources.size(),"local query visits fewer candidate rows")
	var before:Dictionary=w.snapshot()
	var old_rect:Rect2i=v.visual_region();var moved:=false
	for y in range(100,200,5):
		for x in range(100,260,5):
			var p:=Vector2i(x,y)
			if w.walkable(p) and w.SpatialMotion.player_clear(w,p,p) and not old_rect.has_point(p):
				moved=g.load_map(w.region_id(p),p,2);break
		if moved:break
	ck(moved,"actual distant map camera move")
	if moved:
		v=g.ecology_view;g.camera.reset_smoothing()
		for i in range(10):await process_frame
		v.refresh_sections();ck(indexed(v)==baseline(v,w),"section change preserves all visible IDs")
		var t:TileMapLayer=v.height_faces;var valid:=true
		for p in t.get_used_cells():
			var source:=t.get_cell_source_id(p)
			valid=valid and t.tile_set.has_source(source)
		ck(valid,"all actually drawn rock strips have valid lazily allocated atlas source")
		var cache:Dictionary=v.rock_face_textures
		ck(cache.size()>0 and cache.size()<=22,"shared height strip cache bounded by height levels")
		var sample:=int(cache.keys()[0]);var tex:Texture2D=cache[sample]
		ck(v.rock_face_texture(v.texture("height_face_rock"),sample)==tex,"repeated rock face reuses the same GPU texture")
		g.climate_ambient.color=Color.WHITE
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/terrain_render_opt_dec10.png")
	ck(w.snapshot()==before,"render work and camera do not mutate ecology snapshot")
	print("TERRAIN_RENDER_OPT ",checks-failures,"/",checks)
	root.remove_child(g);g.free();quit(int(failures>0))
