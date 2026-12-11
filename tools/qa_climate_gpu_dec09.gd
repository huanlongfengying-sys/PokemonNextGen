extends SceneTree
const C=preload("res://runtime/ecology/ecology_climate.gd")
func _initialize():call_deferred("run")
func luminance(img:Image)->float:
	var sum:=0.0;var count:=0
	for y in range(200,img.get_height()-80,16):
		for x in range(80,img.get_width()-80,16):
			var p:=img.get_pixel(x,y);sum+=p.r*0.2126+p.g*0.7152+p.b*0.0722;count+=1
	return sum/maxi(1,count)
func run():
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game)
	for i in range(12):await process_frame
	var w=game.ecology
	if w==null or not is_instance_valid(game.map_node):quit(1);return
	var sunny:=-1;var rainy:=-1
	for d in range(60):
		var row:=C.daily(w,d*1440)
		if row.weather=="clear" and sunny<0:sunny=d
		if row.weather=="rain" and rainy<0:rainy=d
	var readings:Dictionary={};var colors:Dictionary={}
	for row in [["day",sunny*1440+720],["dusk",sunny*1440+int(C.daily(w,sunny*1440).dusk)-30],["night",sunny*1440+120],["rain",rainy*1440+720]]:
		w.minute=row[1];game.refresh_climate_visual()
		for i in range(3):await process_frame
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		var result:=im.save_png(ProjectSettings.globalize_path("res://.motion-unification/climate-dec09/"+row[0]+".png"))
		readings[row[0]]=luminance(im);colors[row[0]]=str(game.map_node.modulate)
		print("CLIMATE_GPU_FRAME ",row[0]," luminance=",readings[row[0]]," rain=",game.climate_weather_rect.visible," tint=",colors[row[0]]," size=",im.get_size()," saved=",result==OK)
		if result!=OK or game.climate_weather_rect.visible!=(row[0]=="rain"):quit(1);return
	var ok:bool=readings.day>readings.night*1.30 and readings.day>readings.dusk and colors.day!=colors.night and colors.day!=colors.rain
	print("CLIMATE_GPU_RESULT ",JSON.stringify({"ok":ok,"luminance":readings,"tints":colors,"renderer":RenderingServer.get_video_adapter_name()}))
	root.remove_child(game);game.free();quit(0 if ok else 1)
