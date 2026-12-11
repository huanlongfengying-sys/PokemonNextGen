extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0;var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1;failures+=int(not ok);print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.input_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.minute=720
	g.ecology=w;g.region_active="4,3"
	var cave:Dictionary={};var best:=-1
	for c in w.caves.values():
		if c.kind!="mountain":continue
		var p:Vector2i=w.pos(c.portals[0].surface)
		var margin:=mini(mini(p.x,p.y),mini(w.map_width-1-p.x,w.map_height-1-p.y))
		if margin>best:cave=c;best=margin
	if cave.is_empty():quit(1);return
	var p:Vector2i=w.pos(cave.portals[0].surface)
	ck(g.load_map(w.region_id(p),p,8),"real volcanic map")
	g.camera.reset_smoothing();g.refresh_climate_visual()
	for i in range(8):await process_frame
	var ts:TileSet=g.ecology_view.height_faces.tile_set
	var rim:Image=ts.get_source(1008).texture.get_image()
	var donor:=Image.load_from_file("res://runtime/ecology/data/geo_ground_volcanic.png")
	ck(rim.get_size()==Vector2i(64,8) and rim.get_data()==donor.get_region(Rect2i(0,24,64,8)).get_data(),"volcanic ledge uses exact original biome pixels")
	var ground:TileMapLayer=g.ecology_view.get_node("Terrain")
	var rock:=0;var bench:=0
	for q in ground.get_used_cells():
		if w.Entities.Heightfield.height(w,q)<40 or w.water_cells.has(w.key(q)):continue
		rock+=int(ground.get_cell_source_id(q)==1);bench+=int(ground.get_cell_source_id(q)==0)
	ck(rock>0 and bench>0,"mountain exposes rock and preserves biome benches")
	print("UPPER_SURFACE rock=",rock," biome=",bench)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://qa_reports/terrain_art_volcanic_dec10.png")
	ck(g.mountain_portal() and g.is_cave_map(g.map_id),"actual cave entrance")
	for i in range(12):await process_frame
	var view=g.cave_view
	ck(view.entrance_lights.size()>0 and view.entrance_lights.values().all(func(l):return l.enabled and l.energy>0.0 and l.texture.get_width()==224),"bounded daylight at entrance")
	await RenderingServer.frame_post_draw
	var day:=root.get_texture().get_image()
	day.save_png("res://qa_reports/terrain_art_cave_day_dec10.png")
	ck(view.entrance_occluders.size()>0 and view.entrance_lights.values().all(func(l):return l.shadow_enabled),"actual rock frontier has native shadow occluders")
	for lamp in view.entrance_lights.values():lamp.shadow_enabled=false
	await RenderingServer.frame_post_draw
	var unshadowed:=root.get_texture().get_image();var changed:=0
	for y in range(80,550,2):
		for x in range(210,940,2):
			if unshadowed.get_pixel(x,y).get_luminance()>day.get_pixel(x,y).get_luminance()+0.025:changed+=1
	print("CAVE_SHADOW_PIXELS ",changed," occluders ",view.entrance_occluders.size())
	ck(changed>0,"GPU rock boundary changes actual illumination")
	for lamp in view.entrance_lights.values():lamp.shadow_enabled=true
	w.minute=0;g.refresh_climate_visual();view.sync(0.0)
	ck(view.entrance_lights.is_empty(),"night removes entrance daylight")
	for i in range(4):await process_frame
	await RenderingServer.frame_post_draw
	var night:=root.get_texture().get_image();night.save_png("res://qa_reports/terrain_art_cave_night_dec10.png")
	var day_sum:=0.0;var night_sum:=0.0
	for y in range(100,440,4):
		for x in range(230,740,4):
			day_sum+=day.get_pixel(x,y).get_luminance();night_sum+=night.get_pixel(x,y).get_luminance()
	ck(day_sum>night_sum*2.0,"GPU cave entrance actually brighter by day")
	ck(g.mountain_portal(),"cave exit")
	var r:Dictionary={}
	for row in w.resources.values():
		if row.kind=="web" and row.stock>0:r=row;break
	ck(not r.is_empty(),"native generated finite web")
	if not r.is_empty():
		w.minute=720;p=w.pos(r.cell)
		ck(g.load_map(w.region_id(p),p,2),"actual web map")
		g.camera.reset_smoothing();g.refresh_climate_visual()
		for i in range(10):await process_frame
		g.ecology_view.refresh_sections()
		var sprite:Sprite2D=g.ecology_view.plants.get(r.id)
		ck(is_instance_valid(sprite) and sprite.visible and sprite.texture==g.ecology_view.texture("env17_web"),"original spider web art on actual entity")
		ck(is_instance_valid(sprite) and sprite.texture.get_size()==Vector2(128,96) and is_equal_approx(sprite.scale.x,sprite.scale.y),"environment donor web retains original aspect ratio")
		ck(FileAccess.get_sha256("res://runtime/ecology/data/env17_web.png")=="8b5ca24cef5ce37b67535915e6729ce b56183bd8cb5a23b3b71571131ccce208".replace(" ",""),"environment donor crop matches recorded hash")
		ck(g.PlayerUI.item_icon("ECO_FIBER")!=null,"existing yarn inventory asset")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/terrain_art_web_dec10.png")
		w.Trainer.register(w,w.Trainer.PLAYER,10)
		var before:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_FIBER");var stock:int=r.stock
		var needs:Dictionary=g.Survival.fresh()
		var got:Dictionary=g.Survival.gather(w,needs,r,p,false)
		ck(got.ok and got.amount==stock and r.stock==0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_FIBER")==before+stock,"web yields exactly finite shared fiber")
		ck(not g.Survival.gather(w,needs,r,p,false).ok,"depleted web cannot yield again")
	print("TERRAIN_ART_RESULT ",checks-failures,"/",checks," day ",day_sum," night ",night_sum)
	root.remove_child(g);g.free();quit(int(failures>0))
