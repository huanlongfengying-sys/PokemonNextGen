extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const C=preload("res://runtime/ecology/ecology_climate.gd")
func _initialize():call_deferred("run")
func capture(game,label:String,expected:String)->bool:
	game.refresh_climate_visual();game.refresh_player_hud(1.0)
	for i in range(20):await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	var ok:=im.save_png(ProjectSettings.globalize_path("res://.motion-unification/climate-extremes-dec09/"+label+".png"))==OK
	var view:Node2D=game.climate_weather_rect
	var seen:bool=view.visible_particles()
	print("WEATHER_FRAME ",label," expected=",expected," actual=",view.condition," layers=",view.layers.size()," emitters=",seen," saved=",ok)
	return ok and view.condition==expected and (seen== (expected in ["rain","storm","snow","blizzard"]))
func run():
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game)
	for i in range(12):await process_frame
	var w=game.ecology
	var ok:=true
	var seen:Dictionary={}
	for day in range(60):
		var row:=C.daily(w,day*1440)
		if row.weather in ["clear","rain","storm"] and not seen.has(row.weather):
			w.minute=day*1440+720
			ok=(await capture(game,row.weather,row.weather)) and ok
			seen[row.weather]=true
		if seen.size()==3:break
	var site:Dictionary={}
	for y in range(-4,3):
		for x in range(-5,12):
			var id:=A.key(Vector2i(x,y));var spec:=A.tile(id)
			if spec.elevation<0.58:continue
			for day in range(75,106):
				var row:=C.day_data(spec,int(spec.seed),day)
				if row.weather in ["snow","blizzard"] and row.temperature<=-3.0:site={"id":id,"day":day,"weather":row.weather};break
			if not site.is_empty():break
		if not site.is_empty():break
	if site.is_empty():quit(1);return
	var next:=S.create_at_epoch(site.id,(int(site.day)*1440+720)*96)
	if next==null:quit(1);return
	var entry:=A.boundary_entry(next,Vector2i.RIGHT,0.5)
	if entry.x<0:quit(1);return
	game.ecology=next;game.region_active=site.id
	if not game.load_map(next.region_id(entry),entry,6):quit(1);return
	ok=(await capture(game,"winter",site.weather)) and ok
	print("WEATHER_GPU_RESULT ",JSON.stringify({"ok":ok and seen.size()==3,"textures":game.climate_weather_rect.textures.keys(),"winter":site,"renderer":RenderingServer.get_video_adapter_name()}))
	root.remove_child(game);game.free();quit(0 if ok and seen.size()==3 else 1)
