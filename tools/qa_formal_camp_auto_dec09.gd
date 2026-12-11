extends "res://tools/qa_formal_survival_dec09.gd"
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
func strike(g,r:Dictionary,kind:String)->void:
	g.player_intent={"kind":kind,"uid":r.id,"point":g.ecology.pos(r.cell),"map":g.map_id,"world":g.ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
	g.player_intent_tick(0.0)
func time_to(g,target:int)->void:
	var w=g.ecology
	while w.minute<target:
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
func make(g,id:String)->bool:
	g.queue_gear("craft",id);g.pump_gear()
	if g.craft_job.is_empty():return false
	time_to(g,int(g.craft_job.started)+int(g.craft_job.duration))
	return E.counts(g.ecology).has(E.RECIPES[id].out)
func find_stand(g,r:Dictionary)->Vector2i:
	var w=g.ecology;var p:Vector2i=w.pos(r.cell)
	for d in w.DIRS:
		var at:Vector2i=p+d
		if w.inside(at) and w.walkable(at) and w.SpatialMotion.player_clear(w,at,at) and w.region_id(at)==w.region_id(p):return at
	return Vector2i(-1,-1)
func capture(g,name:String)->Image:
	await process_frame
	if DisplayServer.get_name()=="headless":return null
	await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	im.save_png("res://qa_reports/"+name+".png")
	return im
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.step_duration=0.04
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	check(g.camp_view!=null and g.PlayerUI.item_icon("ECO_SLEEPING_BAG")!=null and g.PlayerUI.item_icon("ECO_TORCH")!=null,"actual camp assets and native light node loaded")
	var tree:=select_site(g,"tree");var rock:Dictionary={}
	check(not tree.is_empty(),"actual wood source")
	if tree.is_empty():result();return
	for i in range(4):strike(g,tree,"resource_break")
	rock=select_site(g,"rock");check(not rock.is_empty(),"actual stone source")
	if rock.is_empty():result();return
	g.player_survival.energy=100.0
	for i in range(4):strike(g,rock,"resource_break")
	var harvested:=0;var first:=true
	for r in w.resources.values():
		if r.kind!="grass" or r.stock<=0 or r.get("environment",{}).get("health",0)<15 or w.resource_at(w.pos(r.cell))!=r.id:continue
		var at:=find_stand(g,r)
		if at.x<0 or not g.load_map(w.region_id(at),at,2):continue
		g.player_survival.energy=100.0
		var before:int=r.stock
		if first:
			first=false
			var screen:Vector2=g.actor_layer.get_global_transform_with_canvas()*Vector2(w.pos(r.cell)*32+Vector2i(16,16))
			var opened:bool=g.player_resource_menu(screen)
			var index:int=g.trainer_menu_rows.find_custom(func(row):return row.value=="resource_fiber") if opened else -1
			check(index>=0,"actual grass right-click exposes fiber collection")
			if index>=0:g.trainer_menu.id_pressed.emit(index);g.trainer_menu.hide()
		else:strike(g,r,"resource_fiber")
		harvested+=before-int(r.stock)
		if harvested>=14:break
	check(harvested>=14 and E.counts(w).get("ECO_FIBER",0)==harvested,"finite natural grass converted into actual fiber")
	if harvested<14:result();return
	g.player_survival.energy=100.0
	g.craft_button.pressed.emit();await process_frame
	var cv=g.craft_view
	check(cv.visible and cv.slots.has("camp") and cv.recipes.item_count==E.RECIPES.size(),"actual UI contains camp slot and new recipes")
	await capture(g,"camp_equipment_ui_dec09")
	cv.hide()
	check(make(g,"sleeping_bag"),"actual timed sleeping bag craft")
	g.player_survival.energy=100.0
	check(make(g,"torch"),"actual timed torch craft")
	check(E.equip(w,g.player_equipment,"ECO_SLEEPING_BAG") and E.equip(w,g.player_equipment,"ECO_TORCH"),"camp and offhand slots independently equipped")
	g.player_survival.activity="awake";g.refresh_camp(0.0)
	check(w.minute<360 and g.camp_view.light.enabled and g.camp_view.torch.visible,"torch lights actual dark map")
	var lit:=await capture(g,"camp_torch_on_dec09")
	var old_fuel:int=g.player_equipment.wear.ECO_TORCH
	check(E.unequip(w,g.player_equipment,"offhand"),"torch can be extinguished by unequip")
	g.refresh_camp(0.0)
	var dark:=await capture(g,"camp_torch_off_dec09")
	if lit!=null and dark!=null:
		var changed:=0;var delta:=0.0
		var center:Vector2=g.player.get_global_transform_with_canvas()*Vector2(8,-15)
		for y in range(maxi(0,int(center.y)-130),mini(lit.get_height(),int(center.y)+130)):
			for x in range(maxi(202,int(center.x)-130),mini(lit.get_width(),int(center.x)+130)):
				if center.distance_to(Vector2(x,y))<35 or center.distance_to(Vector2(x,y))>130:continue
				var a:=lit.get_pixel(x,y);var b:=dark.get_pixel(x,y)
				var diff:float=a.get_luminance()-b.get_luminance()
				if diff>0.025:changed+=1;delta+=diff
		print("LIGHT_PROOF ",changed," ",delta)
		check(changed>500 and delta>50.0,"actual GPU pixels receive local torch light")
	check(E.equip(w,g.player_equipment,"ECO_TORCH"),"torch re-equipped")
	time_to(g,w.minute+5)
	check(g.player_equipment.wear.ECO_TORCH==old_fuel-1,"night burns one fuel per five native minutes")
	check(not E.torch_lit(w,g.player_equipment,g.player_survival,false,720) and E.torch_lit(w,g.player_equipment,g.player_survival,true,720),"daylight saves fuel; cave lights in daytime")
	g.player_survival.hp=70.0;g.player_survival.energy=40.0;g.player_survival.sleep_pressure=70.0;g.player_survival.hunger=0.0;g.player_survival.thirst=0.0
	var baseline:Dictionary=g.player_survival.duplicate();baseline.activity="sleep";S.tick(baseline,5)
	var wear:int=g.player_equipment.wear.ECO_SLEEPING_BAG;old_fuel=g.player_equipment.wear.ECO_TORCH
	g.player_rest_toggle("sleep");g.refresh_camp(0.0)
	check(g.camp_view.bed.visible and not g.sprite.visible and not g.camp_view.light.enabled,"sleeping bag deployed; torch safely extinguishes")
	await capture(g,"camp_sleeping_bag_dec09")
	time_to(g,w.minute+5)
	check(g.player_survival.energy>baseline.energy and g.player_survival.sleep_pressure<baseline.sleep_pressure and g.player_equipment.wear.ECO_SLEEPING_BAG==wear-1 and g.player_equipment.wear.ECO_TORCH==old_fuel,"actual sleep recovery enhanced and wear paid; no torch burn")
	g.player_rest_toggle("sleep");g.refresh_camp(0.0)
	check(not g.camp_view.bed.visible and g.sprite.visible,"wake folds bag and restores player sprite")
	# Move the test player to a real dry tile a few steps from a potable bank.
	var start:=Vector2i(-1,-1);var source:=Vector2i(-1,-1)
	for raw in w.water_cells.values():
		var p:Vector2i=w.pos(raw)
		if not w.Entities.potable_at(w,p) or w.Entities.Basins.at(w,p).get("stock",0)<10:continue
		for d in w.DIRS:
			var bank:Vector2i=p+d;var from:Vector2i=p+d*3
			if not w.inside(from) or not w.walkable(bank) or not w.walkable(from) or not w.SpatialMotion.player_clear(w,from,from) or w.region_id(from)!=w.region_id(bank):continue
			var nearby:=false
			for dd in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
				var test:Vector2i=from+dd
				if w.inside(test) and not g.auto_player.source(g,test,"water").is_empty():nearby=true;break
			if nearby:continue
			if g.load_map(w.region_id(from),from,2) and not g.player_nav_route(bank).is_empty():start=from;source=p;break
		if start.x>=0:break
	check(start.x>=0,"real reachable water starting away from bank")
	if start.x<0:result();return
	g.player_survival.energy=100.0;g.player_survival.hp=100.0;g.player_survival.hunger=0.0;g.player_survival.thirst=64.0;g.player_survival.sleep_pressure=0.0
	var before_drinks:int=w.recent_events("player_drank").size()
	g.auto_button.pressed.emit();check(g.auto_player.enabled,"actual HUD toggles autopilot")
	for i in range(2400):
		if w.recent_events("player_drank").size()>before_drinks and g.player_survival.thirst<20:break
		await process_frame
	check(g.cell!=start and g.player_survival.thirst<20 and w.recent_events("player_drank").size()>before_drinks,"autopilot physically routes to water and consumes finite source")
	print("AUTO_WATER ",g.cell," ",g.player_survival.thirst," ",g.auto_player.status," ",g.auto_player.last_search_cells)
	g.player_auto_manual()
	# Genuine mature plants; choose a stand with a reachable approach. No new food.
	var plants:Array=w.resources.values().filter(func(r):return w.Entities.Berries.is_plant(r) and w.Entities.Berries.wild_food(w.Entities.Berries.id_of(r)) and r.environment.products.fruit>0 and r.environment.health>0 and w.resource_at(w.pos(r.cell))==r.id)
	print("MATURE_PLANTS ",plants.size())
	var fruit_site:=Vector2i(-1,-1)
	for r in plants:
		var p:Vector2i=w.pos(r.cell)
		var at:=find_stand(g,r)
		if at.x>=0 and g.load_map(w.region_id(at),at,2):
			fruit_site=at;break
	check(fruit_site.x>=0,"actual ripe fruit source available")
	if fruit_site.x>=0:
		g.player_survival.hunger=65.0;g.player_survival.thirst=0.0;g.player_survival.energy=100.0;g.player_survival.sleep_pressure=0.0
		var old_eat:int=w.recent_events("player_ate").size()
		var old_harvest:int=w.recent_events("berry_harvested").size();var old_pickup:int=w.recent_events("berry_picked_up").size()
		g.auto_button.pressed.emit()
		for i in range(3600):
			if g.player_survival.hunger<24:break
			await process_frame
		print("AUTO_FOOD ",g.player_survival.hunger," ",g.auto_player.status," ",g.auto_player.last_search_cells)
		check(w.recent_events("berry_harvested").size()>old_harvest and w.recent_events("berry_picked_up").size()>old_pickup and w.recent_events("player_ate").size()>old_eat and g.player_survival.hunger<24,"autopilot harvests, picks up and eats real berries")
		g.player_auto_manual()
	g.player_survival.hunger=0.0;g.player_survival.thirst=0.0;g.player_survival.energy=40.0;g.player_survival.sleep_pressure=75.0
	g.auto_button.pressed.emit()
	for i in range(120):
		if g.player_survival.activity=="sleep":break
		await process_frame
	check(g.player_survival.activity=="sleep" and g.auto_player.enabled,"autopilot starts sleep without manual rest command")
	time_to(g,w.minute+5)
	check(g.player_survival.energy>40.0 and g.player_survival.sleep_pressure<75.0,"auto sleep actually restores needs via native clock")
	await capture(g,"camp_autopilot_sleep_dec09")
	g.player_auto_manual()
	check(not g.auto_player.enabled and g.player_intent.is_empty() and g.player_survival.activity=="awake","manual override cancels navigation and wakes player")
	var snap:Dictionary=g.snapshot()
	check(E.valid(snap.player_equipment,E.counts(w)) and clone(w)!=null,"camp equipment and resource ledgers validate")
	check(g.apply_snapshot(snap) and g.player_equipment==snap.player_equipment and not g.auto_player.enabled,"full save restores camp equipment and defaults to manual")
	root.remove_child(g);g.free();result()
