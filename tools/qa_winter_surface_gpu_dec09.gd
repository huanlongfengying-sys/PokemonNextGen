extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_climate.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:fails.append(label)
	print("WINTER_GPU ","PASS " if ok else "FAIL ",label)
	return ok
func capture(label:String)->bool:
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	return im.save_png(ProjectSettings.globalize_path("res://.motion-unification/winter-surface-dec09/"+label+".png"))==OK
func run():
	if DisplayServer.get_name()=="headless":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game)
	for i in range(12):await process_frame
	var w=game.ecology
	var seen:Dictionary={}
	for day in range(100):
		var row:=C.daily(w,day*1440)
		if row.weather not in ["rain","storm","clear"] or seen.has(row.weather):continue
		w.minute=day*1440+720;game.refresh_climate_visual()
		var v=game.climate_weather_rect
		for i in range(30):await process_frame
		var playing:bool=is_instance_valid(v.ambience) and v.ambience.playing
		ck(playing==(row.weather!="clear"),"actual weather audio "+row.weather)
		if playing:
			ck(v.ambience.stream!=null and v.ambience.stream.loop and v.ambient_kind==row.weather and v.ambience.get_playback_position()>0.0,"native looping Ogg playback progresses "+row.weather)
		seen[row.weather]=true
		if seen.size()==3:break
	ck(seen.size()==3,"real rain storm clear transitions")
	var next:=S.create_at_epoch("-5,-4",78*1440*96)
	if not ck(next!=null and C.daily(next).weather=="snow","real scheduled snow region"):quit(1);return
	# Use the production hourly precipitation owner and the actual soil ledger.
	next.Entities.hourly(next)
	var snow_cells:=0
	for soil in next.soil.values():snow_cells+=int(soil.get("snowpack",0)>0)
	var entry:=S.Atlas.boundary_entry(next,Vector2i.RIGHT,0.5)
	if entry.x<0:quit(1);return
	# Pick a legal player spawn within a snowy area, not a fake drawn patch.
	var best:=-1
	for k in next.soil:
		var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
		if next.soil[k].get("snowpack",0)<=0 or not next.walkable(p):continue
		var count:=0
		for y in range(-5,6):
			for x in range(-5,6):
				count+=int(next.soil.get(next.key(p+Vector2i(x,y)),{}).get("snowpack",0)>0)
		if count>best:best=count;entry=p
	game.ecology=next;game.region_active="-5,-4"
	if not game.load_map(next.region_id(entry),entry,6):quit(1);return
	game.refresh_climate_visual()
	for i in range(20):await process_frame
	var view=game.ecology_view
	var snow:int=view.snow_drawn.size()
	ck(snow_cells>0 and snow>0 and view.snow_layer.get_used_cells().size()==snow,"real accumulated snow drives native autotile surface")
	ck(await capture("snow-ground"),"actual rendered snowy ground screenshot")
	ck(next.Entities.snow_valid(next,next.soil,next.totals),"snow surface does not mutate mass ledger")
	var previous:Dictionary=view.snow_drawn.duplicate()
	# Advance to a real thaw day; use hourly melt, not removal by renderer.
	var minute:int=next.minute+60
	while C.air_temperature(next,minute)<=8.0:minute+=60
	next.minute=minute
	for i in range(48):
		if C.air_temperature(next)>0.0:next.Entities.hourly(next)
		next.minute+=60
	view.sync_soil()
	var after:int=view.snow_drawn.size()
	ck(after<previous.size(),"actual melt removes rendered snow tiles")
	ck(await capture("after-melt"),"actual rendered thaw screenshot")
	print("WINTER_GPU_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"snow_cells":snow_cells,"visible_before":snow,"visible_after":after,"renderer":RenderingServer.get_video_adapter_name()}))
	root.remove_child(game);game.free();quit(0 if fails.is_empty() else 1)
