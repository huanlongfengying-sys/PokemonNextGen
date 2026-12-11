extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.legacy_avatar_fixture=true
	root.add_child(game)
	await process_frame
	var passed:=0
	for id in ["0,4","4,3","0,6","8,3"]:
		var w=S.model(id);w.setup(int(S.Atlas.tile(id).seed));w.minute=720
		if not w.initialized:continue
		var selected:Dictionary={};var entry:=Vector2i(-1,-1);var best:=-1
		for c in w.caves.values():
			if c.kind!="mountain":continue
			var p:Vector2i=w.pos(c.portals[0].surface)
			var q:=p+Vector2i.DOWN
			var margin:=mini(mini(p.x,p.y),mini(w.map_width-1-p.x,w.map_height-1-p.y))
			if margin>best and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(p)==w.region_id(q):selected=c;entry=q;best=margin
		if selected.is_empty():continue
		game.ecology=w;game.region_active=id
		if not game.load_map(w.region_id(entry),entry,8):continue
		game.camera.reset_smoothing();game.refresh_climate_visual();game.climate_ambient.color=Color.WHITE
		for i in range(12):await process_frame
		game.ecology_view.refresh_sections();game.ecology_view.make_cave_entrances()
		var p:Vector2i=w.pos(selected.portals[0].surface)
		var high:=p+Vector2i.UP
		var wall:TileMapLayer=game.ecology_view.height_faces
		var sprite:Sprite2D=game.ecology_view.cave_entrances.get(selected.id+":0")
		var ok:=is_instance_valid(sprite) and sprite.texture!=null and wall.get_cell_source_id(high)>=0 and not H.edge_allowed(w,p,high)
		if ok:
			var screen:=sprite.get_global_transform_with_canvas().origin
			ok=Rect2(Vector2(200,50),root.get_visible_rect().size-Vector2(240,140)).has_point(screen)
		await RenderingServer.frame_post_draw
		ok=ok and root.get_texture().get_image().save_png("res://qa_reports/terrain_contour_mouth_"+id.replace(",","_")+".png")==OK
		var entered:bool=game.load_map(w.region_id(p),p,8) and game.mountain_portal() and game.map_id==w.Caves.cave_map(selected.id)
		if entered:
			for i in range(4):await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://qa_reports/terrain_contour_inside_"+id.replace(",","_")+".png")
		var exited:bool=entered and game.mountain_portal() and game.cell==p
		ok=ok and entered and exited
		print("CONTOUR_GPU ",id," ",ok," entrance ",p," relief ",H.height(w,high)-H.height(w,p)," enter ",entered," exit ",exited)
		passed+=int(ok)
	print("CONTOUR_GPU_RESULT ",passed,"/4 ",RenderingServer.get_video_adapter_name())
	root.remove_child(game);game.free();quit(int(passed!=4))
