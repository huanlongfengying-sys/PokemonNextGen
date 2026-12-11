extends "res://tools/qa_components24_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	if not "autosave_enabled" in g:check(false,"formal scene load");result();return
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_CORD","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CLOTH","ECO_FIBER","ECO_QUARTZ","ECO_WOOD","ECO_CHARCOAL","ECO_CANTEEN_FULL"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["REGULATOR","VALVE","BARREL","GENERATOR","LEVER","ALARM","SIGNAL_LAMP","COUNTER","LIMIT_SWITCH","GUIDE_RAIL","MOBILE_PLATFORM","TANK","NOZZLE","PONTOON","WATER_WHEEL","FLYWHEEL","SETTLING_TANK"]:
		check(craft(g,k),"paid "+k)
	var p:=site(g)
	var reg:=install(g,"REGULATOR",p,p+Vector2i.DOWN)
	var valve:=install(g,"VALVE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var barrel:=install(g,"BARREL",p+Vector2i.LEFT,p+Vector2i(-1,1))
	var gen:=install(g,"GENERATOR",p+Vector2i.UP,p+Vector2i(1,-1))
	if [reg,valve,barrel,gen].any(func(r):return r.is_empty()):check(false,"regulator setup")
	else:
		check(stand(g,p+Vector2i.DOWN) and op(g,reg,"configure:1"),"select liquid feedback")
		check(stand(g,p+Vector2i(1,-1)) and op(g,gen,"fuel"),"fund regulator")
		w.minute+=60;B.power_hourly(w)
		check(valve.building.open,"low liquid opens valve")
		check(stand(g,p+Vector2i(-1,1)),"barrel access")
		for i in range(4):check(op(g,barrel,"water_store"),"paid water")
		w.minute+=60;B.power_hourly(w)
		check(valve.building.open,"middle range holds state")
		for i in range(3):check(op(g,barrel,"water_store"),"paid high water")
		w.minute+=60;B.power_hourly(w)
		check(not valve.building.open,"high liquid closes valve")
	p=site(g)
	var lim:=install(g,"LIMIT_SWITCH",p,p+Vector2i.DOWN)
	var rail:=install(g,"GUIDE_RAIL",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not lim.is_empty() and not rail.is_empty() and B.measure(w,p,"carrier_present")==0,"empty limit sensor")
	var carrier:=install(g,"MOBILE_PLATFORM",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not carrier.is_empty() and B.measure(w,p,"carrier_present")==1,"real carrier reaches sensor")
	p=site(g)
	var tank:=install(g,"TANK",p,p+Vector2i.DOWN)
	var nozzle:=install(g,"NOZZLE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	if [tank,nozzle].any(func(r):return r.is_empty()):check(false,"nozzle setup")
	else:
		check(stand(g,p+Vector2i.DOWN) and op(g,tank,"water_store"),"nozzle paid water")
		var soil:Dictionary=w.Entities.soil_at(w,p+Vector2i(2,0))
		soil.moisture=20
		var before:int=B.network_water(w,tank)
		var moved:=B.irrigate(w,nozzle,4)
		check(moved==4 and B.network_water(w,tank)==before-4,"nozzle finite debit")
	p=site(g)
	var lever:=install(g,"LEVER",p,p+Vector2i.DOWN)
	var alarm:=install(g,"ALARM",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var lamp:=install(g,"SIGNAL_LAMP",p+Vector2i.UP,p+Vector2i(1,-1))
	var counter:=install(g,"COUNTER",p+Vector2i.LEFT,p+Vector2i(-1,1))
	check(craft(g,"GENERATOR"),"paid alarm source")
	gen=install(g,"GENERATOR",p+Vector2i.DOWN,p+Vector2i(0,2))
	if [lever,alarm,lamp,counter,gen].any(func(r):return r.is_empty()):check(false,"alarm setup")
	else:
		check(op(g,gen,"fuel"),"fund alarm source")
		check(stand(g,p+Vector2i(1,1)),"visible alarm approach")
		g.camera.position_smoothing_enabled=false;g.camera.reset_smoothing();g.camera.force_update_scroll()
		await process_frame
		var view=g.ecology_view
		view.animator.sounds_enabled=true
		view.animator.particles_enabled=false
		w.minute+=60;B.power_hourly(w)
		check(B.visual_lit(w,lamp) and B.visual_lit(w,alarm),"powered signal lights")
		check(w.events.any(func(e):return e.kind=="building_alarm" and e.data.id==alarm.id and e.minute==w.minute),"real alarm receipt")
		view.sync_vfx_events()
		if DisplayServer.get_name()!="headless":
			check(view.animator.sound_cache.has("building_alarm"),"visible alarm loads original audio with particles disabled")
			check(view.visual_transients.any(func(n):return is_instance_valid(n) and n.name.begins_with("BuildingAlarmSound")),"visible alarm playback node")
			view.local_resource_minute=-1;view.sync_actors(false)
			check(view.plants.has(lamp.id) and view.plants[lamp.id].get_parent().has_node("CampfireLight") and view.plants[lamp.id].get_parent().get_node("CampfireLight").enabled,"actual signal light node")
			for item in [lamp,alarm]:
				var sprite:Sprite2D=view.plants.get(item.id)
				var light:PointLight2D=sprite.get_parent().get_node_or_null("CampfireLight") if is_instance_valid(sprite) else null
				check(is_instance_valid(light) and light.enabled and is_equal_approx(light.energy,0.42) and is_equal_approx(light.texture_scale,0.85),"bounded native indicator light "+str(item.id))
			g.climate_visual_minute=-1;g.refresh_climate_visual()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://qa_reports/building_signal_final_dec10.png")
		check(counter.building.count==1 and stand(g,p+Vector2i(-1,1)) and g.building_action(counter,"reset_counter") and counter.building.count==0,"formal counter reset")
		check(stand(g,p) and op(g,lever,"power_toggle"),"signal off")
		w.minute+=60;B.power_hourly(w)
		check(not B.visual_lit(w,lamp) and not B.visual_lit(w,alarm),"signal lights off")
	check(clone(w)!=null,"canonical restore after controls")
	var wet:=Vector2i(-1,-1);var at:=Vector2i.ZERO
	for q in w.water_cells.values():
		var c:Vector2i=w.pos(q)
		if w.region_id(c)!=g.map_id or not B.safe_cell(w,c,"ECO_BUILD_PONTOON"):continue
		for d in w.DIRS:
			var a:Vector2i=c+d
			if w.inside(a) and w.walkable(a) and not w.water_cells.has(w.key(a)) and stand(g,a):
				wet=c;at=a;break
		if wet.x>=0:break
	check(wet.x>=0,"natural shore found")
	if wet.x>=0:
		var pontoon:=install(g,"PONTOON",wet,at)
		check(not pontoon.is_empty() and w.walkable(wet) and w.water_cells.has(w.key(wet)),"pontoon supports walking without deleting water")
		check(clone(w)!=null,"pontoon restore")
	# Test actual flowing water if the current formal region has a legal bank.
	var water:=Vector2i(-1,-1);var bank:=Vector2i.ZERO;var approach:=Vector2i.ZERO;var wheel_end:=Vector2i.ZERO;var end_at:=Vector2i.ZERO
	for q in w.water_cells.values():
		var c:Vector2i=w.pos(q)
		if w.region_id(c)!=g.map_id or w.Entities.RiverFlow.velocity(w,c).length()<4:continue
		for d in w.DIRS:
			var a:Vector2i=c+d;var b:Vector2i=a+d
			if not B.safe_cell(w,a,"ECO_BUILD_WATER_WHEEL") or not B.safe_cell(w,b,"ECO_BUILD_FLYWHEEL"):continue
			for side in [Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]:
				if not stand(g,a+side) or not stand(g,b+side):continue
				water=c;bank=a;wheel_end=b;approach=a+side;end_at=b+side;break
			if water.x>=0:break
		if water.x>=0:break
	if water.x>=0:
		var wheel:=install(g,"WATER_WHEEL",bank,approach)
		var fly:=install(g,"FLYWHEEL",wheel_end,end_at)
		if not wheel.is_empty() and not fly.is_empty():
			w.minute+=60;B.ambient_work_hourly(w)
			var stored:int=fly.building.work
			B.ambient_work_hourly(w)
			check(stored>0 and fly.building.work==stored,"actual river current pays finite work once")
		else:check(false,"flow wheel setup")
	else:print("NOT_COVERED natural flowing shore not found in this region")
	check(clone(w)!=null,"canonical snapshot after hydraulic structures")
	result()
