extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
const V=preload("res://runtime/ecology/caterpie_lab.tscn")
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false;game.legacy_avatar_fixture=true
	root.add_child(game)
	for i in range(12):await process_frame
	game.toggle_region_atlas()
	await process_frame
	game.toggle_region_atlas()
	var passed:=0
	for id in ["0,6","-2,0","-2,1","2,1","-6,-6","4,3","-1,-1","1,-1"]:
		var spec:=A.tile(id)
		var w=S.model(id);w.setup(int(spec.seed));w.minute=720
		if not w.initialized:continue
		var p:=Vector2i(w.map_width/2,w.map_height/2)
		if spec.biome!="ocean":
			var best:=INF;var found:=false
			for y in range(8,w.map_height-8):
				for x in range(8,w.map_width-8):
					var q:=Vector2i(x,y)
					if not w.walkable(q):continue
					var distance:=q.distance_squared_to(p)
					if distance<best and w.SpatialMotion.player_clear(w,q,q):best=distance;found=true;game.cell=q
			if not found:continue
			var entry:Vector2i=game.cell
			game.ecology=w;game.region_active=id
			if not game.load_map(w.region_id(entry),entry,6):print("FAIL load ",spec.biome);continue
			game.camera.reset_smoothing();game.refresh_climate_visual()
		else:
			game.hide()
			var view=V.instantiate();view.world=w;view.embedded=true;view.save_enabled=false;view.simulation_enabled=false;view.player_cell=p;view.render_region=Rect2i(0,0,w.map_width,w.map_height)
			root.add_child(view)
			view.camera.enabled=true;view.camera.make_current();view.camera.reset_smoothing()
		for i in range(12):await process_frame
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		var ok:=im.save_png(ProjectSettings.globalize_path("res://qa_reports/geography_"+spec.biome+".png"))==OK
		print("GEOGRAPHY_GPU ",spec.biome," ",id," ",ok," ",im.get_size())
		passed+=int(ok)
		if spec.biome=="ocean":
			for child in root.get_children():
				if child!=game:child.queue_free()
	print("GEOGRAPHY_GPU_RESULT ",passed,"/8 ",RenderingServer.get_video_adapter_name())
	root.remove_child(game);game.free();quit(0 if passed==8 else 1)
