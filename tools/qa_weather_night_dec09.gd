extends SceneTree
const Formal=preload("res://runtime/formal_ecology.tscn")
const C=preload("res://runtime/ecology/ecology_climate.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const P=preload("res://runtime/ecology/ecology_profiles.gd")
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,what:String)->void:
	print("WEATHER_QA ","PASS " if ok else "FAIL ",what)
	if not ok:failures+=1
func capture(name:String)->Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	im.save_png("res://.motion-unification/weather-night-dec09-"+name+".png")
	return im
func luminosity(im:Image,center:Vector2,r1:float,r2:float)->float:
	var total:=0.0;var count:=0
	for y in range(110,im.get_height()-80,3):
		for x in range(300,im.get_width()-25,3):
			var d:=center.distance_to(Vector2(x,y))
			if d>=r1 and d<r2:total+=im.get_pixel(x,y).get_luminance();count+=1
	return total/maxi(1,count)
func set_time(g,minute:int)->void:
	g.ecology.minute=minute
	g.survival_minute=minute
	g.survival_world=g.ecology.get_instance_id()
	g.player_survival=g.Survival.fresh()
	g.refresh_climate_visual();g.refresh_camp(0.0)
func run()->void:
	check(P.name_of("EEVEE")=="伊布" and P.name_of("ODDISH")=="走路草" and P.name_of("ONIX")=="大岩蛇" and P.name_of("HITMONCHAN")=="快拳郎","native Chinese species names")
	check(P.localized_names.size()==151,"all 151 localized catalog entries loaded")
	var g=Formal.instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;root.add_child(g)
	await process_frame
	var w=g.ecology
	var days:Dictionary={}
	for day in range(60):
		var row:=C.daily(w,day*1440)
		if row.weather in ["clear","rain","storm"] and not days.has(row.weather):days[row.weather]=day
		if days.size()==3:break
	check(days.size()==3,"native climate days available")
	if days.size()!=3:quit(1);return
	var spot:=Vector2i(-1,-1)
	for p in w.banks:
		if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
		var region:Rect2i=w.active_region_rect(w.region_id(p))
		if not region.grow(-10).has_point(p):continue
		var water:=0
		for y in range(-8,9):
			for x in range(-8,9):
				if w.water_cells.has(w.key(p+Vector2i(x,y))):water+=1
		if water>=35 and water<180:spot=p;break
	check(spot.x>=0,"natural mixed shoreline fixture")
	if spot.x<0:quit(1);return
	check(g.load_map(w.region_id(spot),spot,2),"real production map loaded at shore")
	g.camera.position_smoothing_enabled=false;g.camera.zoom=Vector2.ONE;g.camera.force_update_scroll()
	g.player_hud.hide();g.world_ui.hide();g.ecology_view.hud_canvas.hide()
	set_time(g,int(days.clear)*1440+720)
	var day:=await capture("day")
	var center:Vector2=g.player.get_global_transform_with_canvas()*Vector2(8,-15)
	set_time(g,int(days.clear)*1440+60)
	var night:=await capture("dark")
	var day_value:=luminosity(day,center,30,180);var night_value:=luminosity(night,center,30,180)
	print("LIGHT_VALUES day=",day_value," night=",night_value)
	check(night_value<day_value*0.20,"night is difficult to see in actual GPU pixels")
	w.Trainer.register(w,w.Trainer.PLAYER,0)
	w.trainers[w.Trainer.PLAYER].bag["ECO_TORCH"]=1;g.player_equipment.wear["ECO_TORCH"]=24
	check(E.equip(w,g.player_equipment,"ECO_TORCH"),"real equipped torch")
	g.player_survival.activity="awake";g.refresh_camp(0.0)
	print("TORCH_STATE hp=",g.player_survival.hp," fuel=",g.player_equipment.wear.get("ECO_TORCH",0)," lit=",g.camp_view.light.enabled)
	await create_timer(0.35).timeout
	var lit:=await capture("torch")
	var near_lit:=luminosity(lit,center,30,120);var near_dark:=luminosity(night,center,30,120)
	var far_lit:=luminosity(lit,center,230,350);var far_dark:=luminosity(night,center,230,350)
	print("LIGHT_VALUES near_dark=",near_dark," near_lit=",near_lit," far_dark=",far_dark," far_lit=",far_lit)
	check(g.camp_view.light.enabled and near_lit>near_dark+0.045,"torch makes local ground visibly brighter")
	check(far_lit<near_lit*0.45 and absf(far_lit-far_dark)<0.05,"distant world remains dark")
	check(g.camp_view.embers.emitting,"real torch embers")
	E.unequip(w,g.player_equipment,"offhand");g.refresh_camp(0.0)
	var rain=g.climate_rain
	for kind in ["rain","storm"]:
		set_time(g,int(days[kind])*1440+720)
		var ground:int=rain.ground_hits;var water:int=rain.water_hits
		await create_timer(2.3).timeout
		var rain_frame:=await capture(kind)
		var diff:=0
		for y in range(100,rain_frame.get_height()-80,2):
			for x in range(220,rain_frame.get_width()-25,2):
				if rain_frame.get_pixel(x,y).get_luminance()>0.65:diff+=1
		print("RAIN_BRIGHT_PIXELS ",kind," ",diff)
		print("RAIN_VALUES ",kind," ground=",rain.ground_hits-ground," water=",rain.water_hits-water," active=",rain.last_drops," land_splashes=",rain.last_ground," ripples=",rain.last_water," spray=",rain.last_spray)
		check(rain.active_weather() and rain.ground_hits-ground>25 and rain.water_hits-water>25 and rain.last_ground>0 and rain.last_water>0 and rain.last_spray>30,"native "+kind+" produces both real impact surfaces and secondary spray")
		check(rain.drop_mesh.texture!=null and rain.splash_mesh.texture!=null and rain.ripple_mesh.texture!=null and rain.spray_mesh.texture!=null,"native impact art loaded "+kind)
	set_time(g,int(days.clear)*1440+720);await process_frame
	check(not rain.active_weather() and rain.drop_mesh.multimesh.visible_instance_count==0,"clear weather removes rain batches")
	check(not g.autosave_enabled and g.autosave_store==null,"official journal never opened")
	print("WEATHER_QA_RESULT failures=",failures)
	quit(0 if failures==0 else 1)
