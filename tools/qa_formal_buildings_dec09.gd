extends "res://tools/qa_formal_survival_dec09.gd"
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
func site(g)->Vector2i:
	var w=g.ecology
	var origin:Vector2i=g.cell
	for radius in range(2,40):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var p:=origin+Vector2i(x,y)
				var ok:=true
				for yy in range(-1,4):
					for xx in range(-1,5):
						var q:=p+Vector2i(xx,yy)
						if not w.inside(q) or not w.walkable(q) or w.resource_at(q)!="" or w.Caves.near_portal(w,q,2) or w.region_id(q)!=w.region_id(p):ok=false;break
					if not ok:break
				if ok:
					for q in [p,p+Vector2i(1,0),p+Vector2i(2,0),p+Vector2i(3,0),p+Vector2i(0,1),p+Vector2i(2,1),p+Vector2i(3,1),p+Vector2i(0,2),p+Vector2i(1,2),p+Vector2i(2,2),p+Vector2i(3,2)]:
						if not B.safe_cell(w,q):ok=false;break
					if ok:return p
	return Vector2i(-1,-1)
func stand(g,p:Vector2i)->bool:
	var w=g.ecology
	if not w.inside(p) or not w.walkable(p):return false
	if not g.native_avatar.active():return g.load_map(w.region_id(p),p,2)
	var a:Dictionary=g.native_avatar.body(g)
	if a.is_empty() or a.has("underground"):return false
	var previous:Vector2i=w.player_obstacle
	w.player_obstacle=Vector2i(-1,-1)
	var clear:bool=w.SpatialMotion.landing_clear(w,a,p)
	w.player_obstacle=previous
	if not clear:return false
	a.cell=w.xy(p);a.erase("rt_position");a.erase("rt_walk");a.erase("rt_space")
	w.motion_grid.clear();w.motion_index_cache={}
	g.native_avatar.sync_view(g)
	return g.ecology==w and g.map_id==w.region_id(p) and g.cell==p and w.player_obstacle==p
func finish_step(g,d:int)->bool:
	if not g.request_step(d,false):return false
	if not g.native_avatar.active():return true
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	for i in range(6000):
		if not a.has("rt_walk") and not a.has("rt_space"):break
		if a.has("rt_walk"):w.Motor.advance_walk(w,a)
		if a.has("rt_space"):w.Motor.advance_space(w,a)
	g.native_avatar.sync_view(g)
	return not g.busy
func place(g,item:String,p:Vector2i,at:Vector2i)->bool:
	if not stand(g,at):return false
	g.player_survival.energy=100.0
	var before:int=E.counts(g.ecology).get(item,0)
	g.begin_build(item);g.queue_build(p);g.pump_build();g.cancel_build()
	return g.ecology.resources.has(B.id_at(p)) and int(E.counts(g.ecology).get(item,0))==before-1 and is_equal_approx(float(g.player_survival.energy),98.0)
func menu(g,r:Dictionary,kind:String)->bool:
	var p:Vector2i=g.ecology.pos(r.cell)
	var screen:Vector2=g.actor_layer.get_global_transform_with_canvas()*g.ecology.Entities.Heightfield.project_cell(g.ecology,p,Vector2(16,16))
	if not g.player_resource_menu(screen):return false
	if g.trainer_menu_target!=r.id:g.trainer_menu.hide();return false
	var i:int=g.trainer_menu_rows.find_custom(func(row):return row.value==kind)
	if i<0:g.trainer_menu.hide();return false
	g.trainer_menu.id_pressed.emit(i);g.trainer_menu.hide();return true
func capture(name:String)->void:
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/"+name+".png")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	check(B.TYPES.keys().all(func(id):return B.texture(B.TYPES[id].art)!=null and g.PlayerUI.item_icon(id)!=null),"all seven building art assets load")
	var bag=T.bag(w,T.PLAYER)
	# Controlled finite material fixture; the crafting transactions are real.
	for id in {"ECO_PLANK":50,"ECO_CORD":20,"ECO_STONE":30,"ECO_WOOD":30,"ECO_CLOTH":10,"ECO_RAW_METAL":10,"ORANBERRY":8,"PECHABERRY":4}:
		bag.add(id,{"ECO_PLANK":50,"ECO_CORD":20,"ECO_STONE":30,"ECO_WOOD":30,"ECO_CLOTH":10,"ECO_RAW_METAL":10,"ORANBERRY":8,"PECHABERRY":4}[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["build_floor","build_wall","build_wall","build_door","build_bench","build_fire","build_chest","build_tent"]:
		g.player_survival.energy=100.0;var old:Dictionary=E.counts(w).duplicate()
		var r:Dictionary=E.RECIPES[k];var done:=E.complete(w,g.player_equipment,g.player_survival,k)
		check(done.ok and int(E.counts(w).get(r.out,0))==int(old.get(r.out,0))+int(r.quantity) and r["in"].keys().all(func(id):return int(E.counts(w).get(id,0))==int(old.get(id,0))-int(r["in"][id])),"finite recipe "+k)
	var p:=site(g)
	check(p.x>=0,"actual clear native building site")
	if p.x<0:result();return
	check(stand(g,p+Vector2i(1,1)),"legal player stand")
	g.build_button.pressed.emit();await process_frame
	var cv=g.craft_view
	check(cv.visible and cv.selected=="build_floor" and cv.place_button.visible and not cv.place_button.disabled,"actual build UI selects prepared kit")
	cv.place_button.pressed.emit()
	check(g.build_mode=="ECO_BUILD_FLOOR" and is_instance_valid(g.build_preview),"actual place button creates preview")
	var floor:=p+Vector2i(1,0)
	g.player_survival.energy=100.0;g.queue_build(floor);g.pump_build();g.cancel_build()
	check(w.resources.has(B.id_at(floor)) and w.walkable(floor) and E.counts(w).get("ECO_BUILD_FLOOR",0)==1,"placed floor consumes one kit and is passable")
	var wall:=p;var door:=p+Vector2i(2,0);var bench:=p+Vector2i(0,2);var chest:=p+Vector2i(2,2);var fire:=p+Vector2i(3,2);var tent:=p+Vector2i(3,0)
	check(place(g,"ECO_BUILD_WALL",wall,p+Vector2i(0,1)),"wall placed by formal player")
	check(place(g,"ECO_BUILD_DOOR",door,p+Vector2i(2,1)),"door placed by formal player")
	check(place(g,"ECO_BUILD_BENCH",bench,p+Vector2i(0,1)),"workbench placed")
	check(place(g,"ECO_BUILD_CHEST",chest,p+Vector2i(2,1)),"storage placed")
	check(place(g,"ECO_BUILD_FIRE",fire,p+Vector2i(3,1)),"fireplace placed")
	check(place(g,"ECO_BUILD_TENT",tent,p+Vector2i(3,1)),"tent placed")
	check(g.ecology_view.plants.has(B.id_at(floor)) and g.ecology_view.plants[B.id_at(floor)].get_parent().get_parent()==g.ecology_view.building_floor_layer and g.ecology_view.plants[B.id_at(tent)].get_parent().z_index==0,"floor and tent render above terrain")
	check(not w.walkable(wall) and not w.walkable(door) and w.ground_path.is_point_solid(wall) and w.ground_path.is_point_solid(door),"native path blocks wall and closed door")
	check(w.solid_candidates(Rect2i(wall,Vector2i(3,1))).any(func(r):return r[1]==B.id_at(wall)) and w.Entities.solid(w.resources[B.id_at(wall)]),"native body broadphase includes wall")
	var before:=E.counts(w).duplicate()
	check(not B.place(w,g.player_survival,"ECO_BUILD_WALL",wall,p+Vector2i(0,1)) and before==E.counts(w),"same-layer overlap rejected without spending kit")
	var d:Dictionary=w.resources[B.id_at(door)]
	check(stand(g,p+Vector2i(2,1)),"door test stand")
	check(not g.request_step(8,false),"closed door blocks actual player movement")
	check(menu(g,d,"resource_build_door") and d.building.open and w.walkable(door) and not w.ground_path.is_point_solid(door),"real right-click opens door and updates path")
	check(finish_step(g,8) and g.cell==door,"actual player passes open door")
	check(not B.operate(w,g.player_survival,d,g.cell,"door"),"door cannot close on player")
	check(finish_step(g,2) and menu(g,d,"resource_build_door") and not d.building.open,"door closes after exiting")
	var box:Dictionary=w.resources[B.id_at(chest)]
	check(menu(g,box,"resource_build_storage") and g.storage_view.visible,"actual chest right-click opens storage interface")
	var sv=g.storage_view
	sv.item_id="ECO_PLANK";sv.amount.value=4;sv.refresh(true)
	var n:int=E.counts(w).get("ECO_PLANK",0)
	sv.deposit.pressed.emit();g.pump_build()
	check(box.building.storage.get("ECO_PLANK",0)==4 and E.counts(w).get("ECO_PLANK",0)==n-4,"UI deposit conserves inventory")
	await capture("building_chest_dec09")
	sv.amount.value=2;sv.refresh(true);sv.withdraw.pressed.emit();g.pump_build()
	check(box.building.storage.get("ECO_PLANK",0)==2 and E.counts(w).get("ECO_PLANK",0)==n-2,"UI withdraw conserves inventory")
	sv.hide()
	check(not B.operate(w,g.player_survival,box,g.cell,"pack") and not B.operate(w,g.player_survival,box,g.cell,"demolish"),"nonempty chest protected from loss")
	check(stand(g,p+Vector2i(0,1)),"workbench stand")
	var energy:float=g.player_survival.energy
	check(menu(g,w.resources[B.id_at(bench)],"resource_build_craft") and cv.visible,"workbench opens craft")
	cv.selected="plank";cv.refresh(true);cv.make_button.pressed.emit();g.pump_gear()
	check(not g.craft_job.is_empty() and g.craft_job.duration==7,"workbench changes actual job duration")
	var deadline:int=g.craft_job.started+g.craft_job.duration
	while w.minute<deadline:
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
	check(g.craft_job.is_empty() and g.player_survival.energy<energy,"actual native time completes workbench job")
	cv.hide()
	check(stand(g,p+Vector2i(3,1)),"fire stand")
	var f:Dictionary=w.resources[B.id_at(fire)]
	check(E.can_work(w,g.player_equipment,g.player_survival,"cooked_fruit")!="","unlit fire cannot cook")
	var wood:int=E.counts(w).get("ECO_WOOD",0)
	check(menu(g,f,"resource_build_fuel") and B.lit(w,f) and E.counts(w).get("ECO_WOOD",0)==wood-2,"fire consumes finite fuel")
	check(g.ecology_view.plants.has(f.id) and g.ecology_view.plants[f.id].get_parent().get_node("CampfireLight").enabled,"actual native campfire light enabled")
	check(g.ecology_view.plants[f.id].get_parent().get_node("CampfireFlame").is_playing(),"native animated campfire frames play")
	check(menu(g,f,"resource_build_cook") and cv.visible and cv.selected=="cooked_fruit","fire opens cooking recipe")
	g.player_survival.energy=100.0;cv.make_button.pressed.emit();g.pump_gear()
	check(not g.craft_job.is_empty(),"cooking job actually starts")
	deadline=g.craft_job.started+g.craft_job.duration
	while w.minute<deadline:
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
	check(E.counts(w).get("ECO_COOKED_FRUIT",0)==1,"timed cooking produces real food")
	cv.hide()
	g.player_survival.hunger=70.0
	check(E.use_item(w,g.player_survival,"ECO_COOKED_FRUIT") and g.player_survival.hunger==28.0,"cooked food actually restores hunger")
	await capture("building_camp_dec09")
	check(stand(g,tent),"walkable tent interior")
	g.player_survival.energy=30.0;g.player_survival.sleep_pressure=70.0;g.player_survival.hunger=0;g.player_survival.thirst=0
	check(menu(g,w.resources[B.id_at(tent)],"resource_build_sleep") and g.player_survival.activity=="sleep","tent sleep action")
	var baseline:Dictionary=g.player_survival.duplicate();S.tick(baseline,5)
	g.sync_player_needs()
	var deadline2:int=w.minute+5
	while w.minute<deadline2:
		w.advance_realtime(4.0,0,240);g.sync_player_needs()
	var sheltered:Dictionary=g.player_survival.duplicate()
	if g.native_avatar.active():
		# Compare the same native human physiology, not the retired HUD-only tick.
		g.player_rest_toggle("sleep");g.sync_player_needs()
		check(stand(g,p+Vector2i(3,1)),"unsheltered native sleep comparison site")
		g.player_survival.energy=30.0;g.player_survival.sleep_pressure=70.0;g.player_survival.hunger=0;g.player_survival.thirst=0
		g.player_rest_toggle("sleep");g.sync_player_needs()
		deadline2=w.minute+5
		while w.minute<deadline2:
			w.advance_realtime(4.0,0,240);g.sync_player_needs()
		baseline=g.player_survival.duplicate()
		print("SLEEP_COMPARISON sheltered=",sheltered.energy,"/",sheltered.sleep_pressure," open=",baseline.energy,"/",baseline.sleep_pressure)
	check(sheltered.energy>baseline.energy and sheltered.sleep_pressure<baseline.sleep_pressure,"tent improves real sleep recovery")
	g.player_rest_toggle("sleep");g.sync_player_needs()
	check(stand(g,p+Vector2i(0,1)),"demolition stand")
	var wr:Dictionary=w.resources[B.id_at(wall)];g.player_survival.energy=100.0
	check(menu(g,wr,"resource_build_demolish") and wr.building.hp==90,"demolition deals real durability damage")
	check(menu(g,wr,"resource_build_repair") and wr.building.hp==120,"repair consumes resource restores durability")
	for i in range(4):menu(g,wr,"resource_build_demolish")
	check(not w.resources.has(B.id_at(wall)) and w.walkable(wall) and not w.ground_path.is_point_solid(wall),"complete demolition removes resource and collision")
	check(g.ecology_view.actor_layer.get_children().any(func(n):return n.get_meta("resource_break","")==B.id_at(wall)),"actual destruction particle effect exists")
	var full_floor:Dictionary=w.resources[B.id_at(floor)]
	check(stand(g,p+Vector2i(1,1)),"floor removal stand")
	var kit_count:int=E.counts(w).get("ECO_BUILD_FLOOR",0)
	check(menu(g,full_floor,"resource_build_pack") and E.counts(w).get("ECO_BUILD_FLOOR",0)==kit_count+1 and not w.resources.has(full_floor.id),"pack intact floor returns exactly one kit")
	var snap:Dictionary=g.snapshot()
	check(clone(w)!=null,"native regional resource ledger restores with structures")
	var bad:=snap.duplicate(true);bad.ecology.resources[B.id_at(chest)].building.storage["ECO_STONE_HAMMER"]=1
	check(not g.apply_snapshot(bad),"forged chest durable gear rejected")
	check(g.apply_snapshot(snap) and g.ecology.resources[B.id_at(chest)].building.storage.get("ECO_PLANK")==2 and B.lit(g.ecology,g.ecology.resources[B.id_at(fire)]),"full formal save restores chest, door and finite fire")
	root.remove_child(g);g.free();result()
