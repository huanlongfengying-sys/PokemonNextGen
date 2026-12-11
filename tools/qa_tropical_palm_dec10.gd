extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.legacy_avatar_fixture=true
	root.add_child(game);await process_frame
	var id:="0,6";var w=game.RegionSession.create_at_epoch(id,720*96)
	check(w!=null,"natural tropical region generates with native founders")
	if w==null:result();return
	var palms:Array=[]
	for r in w.resources.values():
		if r.kind=="tree" and w.Entities.art(r)=="geo_tree_tropical":palms.append(r)
	check(palms.size()>20,"native tropical tree variety "+str(palms.size()))
	if palms.is_empty():result();return
	var chosen:Dictionary={};var entry:=Vector2i(-1,-1)
	for r in palms:
		for d in w.DIRS:
			var p:Vector2i=w.pos(r.cell)+d*2
			if w.walkable(p) and w.SpatialMotion.player_clear(w,p,p):
				chosen=r;entry=p;break
		if not chosen.is_empty():break
	check(not chosen.is_empty(),"legal approach to real palm")
	if chosen.is_empty():result();return
	game.ecology=w;game.region_active=id
	check(game.load_map(w.region_id(entry),entry,2),"production viewport loads tropical biome")
	game.camera.reset_smoothing();game.refresh_climate_visual()
	for i in range(12):await process_frame
	var view=game.ecology_view
	var s:Sprite2D=view.plants.get(chosen.id)
	check(is_instance_valid(s) and s.texture!=null and s.texture.get_size()==Vector2(78,128),"original palm sprite visible in actual scene")
	var cover:float=w.Entities.canopy_cover(chosen,Vector3(20,18,12),0)
	check(w.Entities.solid(chosen) and w.Entities.trunk(chosen).x>0 and cover>0.0,"shared trunk collision and alpha canopy "+str(cover))
	var snap:Dictionary=w.snapshot()
	var restored=game.RegionSession.restore_native(id,snap)
	check(restored!=null and restored.Entities.art(restored.resources[chosen.id])=="geo_tree_tropical","native save preserves palm and original ID")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://qa_reports/tropical_palm_dec10.png"))==OK,"GPU screenshot")
	root.remove_child(game);game.free();result()
