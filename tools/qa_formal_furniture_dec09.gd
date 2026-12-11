extends "res://tools/qa_formal_rooms_dec09.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var recipes=["build_bed","build_chair","build_table","build_lamp","build_barrel","build_cabinet"]
	check(recipes.all(func(k):return B.texture(B.TYPES[E.RECIPES[k].out].art)!=null and g.PlayerUI.item_icon(E.RECIPES[k].out)!=null),"all six donor furniture sprites and bag icons load")
	var bag=T.bag(w,T.PLAYER)
	# Explicit supplies fixture, actual crafting consumes these finite counts.
	for id in {"ECO_PLANK":60,"ECO_WOOD":10,"ECO_CORD":12,"ECO_CLOTH":12,"ECO_RAW_METAL":15,"ORANBERRY":4,"PECHABERRY":4,"SITRUSBERRY":4,"ECO_CANTEEN":2}:
		bag.add(id,{"ECO_PLANK":60,"ECO_WOOD":10,"ECO_CORD":12,"ECO_CLOTH":12,"ECO_RAW_METAL":15,"ORANBERRY":4,"PECHABERRY":4,"SITRUSBERRY":4,"ECO_CANTEEN":2}[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for name in recipes:
		g.player_survival.energy=100.0
		var old:Dictionary=E.counts(w).duplicate();var r:Dictionary=E.RECIPES[name]
		var done:=E.complete(w,g.player_equipment,g.player_survival,name)
		check(done.ok and int(E.counts(w).get(r.out,0))==1 and r["in"].keys().all(func(id):return int(E.counts(w).get(id,0))==int(old.get(id,0))-int(r["in"][id])),"finite furniture recipe "+name)
	var p:=site(g)
	check(p.x>=0,"clear native furniture site")
	if p.x<0:result();return
	var bed:=p;var chair:=p+Vector2i(1,0);var table:=p+Vector2i(2,0)
	var lamp:=p+Vector2i(0,2);var barrel:=p+Vector2i(2,2);var cabinet:=p+Vector2i(3,2)
	var locations={"ECO_BUILD_BED":bed,"ECO_BUILD_CHAIR":chair,"ECO_BUILD_TABLE":table,"ECO_BUILD_LAMP":lamp,"ECO_BUILD_BARREL":barrel,"ECO_BUILD_CABINET":cabinet}
	for id in locations:
		var q:Vector2i=locations[id]
		check(kit(g,id,q,q+Vector2i(0,-1)),"native UI places "+id)
	check(w.walkable(bed) and w.walkable(chair) and not w.walkable(table) and not w.walkable(lamp) and not w.walkable(barrel) and not w.walkable(cabinet),"furniture collision and usable standing positions")
	check(stand(g,bed),"bed stand")
	var br:Dictionary=B.layer_at(w,bed,2)
	g.player_survival=S.fresh();g.player_survival.energy=10.0;g.player_survival.sleep_pressure=80.0
	check(menu(g,br,"resource_build_sleep") and g.player_survival.activity=="sleep","bed menu starts native sleep")
	var baseline:Dictionary=g.player_survival.duplicate();S.tick(baseline,5)
	E.tick_camp(w,g.player_equipment,g.player_survival,5,false)
	check(g.player_survival.energy>baseline.energy and g.player_survival.sleep_pressure<baseline.sleep_pressure,"bed increases real recovery")
	g.player_rest_toggle("sleep")
	check(stand(g,chair),"chair stand")
	var cr:Dictionary=B.layer_at(w,chair,2)
	g.player_survival=S.fresh();g.player_survival.energy=10.0;g.player_survival.hp=60.0
	check(menu(g,cr,"resource_build_rest") and g.player_survival.activity=="rest","chair starts real rest")
	baseline=g.player_survival.duplicate();S.tick(baseline,5)
	E.tick_camp(w,g.player_equipment,g.player_survival,5,false)
	check(g.player_survival.energy>baseline.energy and g.player_survival.hp>baseline.hp,"chair improves health and energy recovery")
	g.player_rest_toggle("rest")
	check(stand(g,p+Vector2i(1,1)),"autopilot search start")
	var q:Dictionary=g.auto_player.search(g,"sleep",12)
	for i in range(30):
		if not q.get("pending",false):break
		q=g.auto_player.search(g,"sleep",12)
	check(q.get("point")==bed and q.get("stand")==bed and q.get("route",[]).size()>0,"autopilot finds reachable bed with actual path")
	g.auto_player.scan={}
	q=g.auto_player.search(g,"rest",12)
	for i in range(30):
		if not q.get("pending",false):break
		q=g.auto_player.search(g,"rest",12)
	check(q.get("point")==chair and q.get("stand")==chair,"autopilot finds reachable chair")
	check(stand(g,p+Vector2i(1,1)) and E.can_work(w,g.player_equipment,g.player_survival,"fruit_salad")!="","table recipe rejected away from station")
	check(stand(g,p+Vector2i(2,1)),"table stand")
	var tr:Dictionary=B.layer_at(w,table,2)
	g.player_survival.energy=100.0
	check(menu(g,tr,"resource_build_prepare") and g.craft_view.visible and g.craft_view.selected=="fruit_salad","table menu opens actual cold food recipe")
	var cv=g.craft_view
	cv.make_button.pressed.emit();g.pump_gear()
	check(not g.craft_job.is_empty(),"salad job starts")
	if not g.craft_job.is_empty():
		var end:int=g.craft_job.started+g.craft_job.duration
		while w.minute<end:
			w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
	check(E.counts(w).get("ECO_FRUIT_SALAD",0)==1 and g.craft_job.is_empty(),"timed job produces actual salad")
	cv.hide();g.player_survival.hunger=80.0;g.player_survival.thirst=50.0
	check(E.use_item(w,g.player_survival,"ECO_FRUIT_SALAD") and g.player_survival.hunger==42.0 and g.player_survival.thirst==38.0,"salad consumes item restores nutrition and hydration")
	check(stand(g,p+Vector2i(0,1)),"lamp stand")
	var lr:Dictionary=B.layer_at(w,lamp,2);var wood:int=E.counts(w).get("ECO_WOOD",0)
	check(menu(g,lr,"resource_build_fuel") and B.lit(w,lr) and lr.building.fuel_until==w.minute+180 and E.counts(w).get("ECO_WOOD",0)==wood-1,"lamp finite fuel and deadline")
	check(g.ecology_view.plants[lr.id].get_parent().get_node("CampfireLight").enabled,"native lamp lighting enabled")
	check(not B.operate(w,g.player_survival,lr,g.cell,"fuel") and E.counts(w).get("ECO_WOOD",0)==wood-1,"double fuel rejected")
	await capture("furniture_lit_dec09")
	check(menu(g,lr,"resource_build_extinguish") and not B.lit(w,lr) and not g.ecology_view.plants[lr.id].get_parent().get_node("CampfireLight").enabled,"lamp extinguishes native light")
	# Find actual potable water in the active native map. Do not inject water.
	var water_site:Dictionary={}
	for raw in w.water_cells.values():
		var src:Vector2i=w.pos(raw)
		if not w.Entities.potable_at(w,src) or w.Entities.Basins.at(w,src).get("stock",0)<5:continue
		for d in w.DIRS:
			var at:Vector2i=src+d
			if w.walkable(at) and w.SpatialMotion.player_clear(w,at,at):
				water_site={"stand":at,"source":src};break
		if not water_site.is_empty():break
	check(not water_site.is_empty(),"actual finite natural source found")
	if water_site.is_empty():root.remove_child(g);g.free();result();return
	if not water_site.is_empty():
		check(stand(g,water_site.stand),"natural water stand")
		var source:Dictionary=w.Entities.Basins.at(w,water_site.source);var old_water:int=source.stock
		check(E.fill_canteen(w,g.cell,water_site.source) and source.stock==old_water-5 and E.counts(w).get("ECO_CANTEEN_FULL",0)==1,"native water extracted into canteen")
	check(stand(g,p+Vector2i(2,1)),"barrel stand")
	var barrel_r:Dictionary=B.layer_at(w,barrel,2)
	check(menu(g,barrel_r,"resource_build_water_store") and barrel_r.building.water==5 and E.counts(w).get("ECO_CANTEEN_FULL",0)==0 and E.counts(w).get("ECO_CANTEEN",0)==2,"deposit conserves water and canteen")
	check(not B.operate(w,g.player_survival,barrel_r,g.cell,"pack"),"nonempty barrel protected")
	check(menu(g,barrel_r,"resource_build_water_fill") and barrel_r.building.water==0 and E.counts(w).get("ECO_CANTEEN_FULL",0)==1,"withdraw exact five water units")
	check(not B.operate(w,g.player_survival,barrel_r,g.cell,"water_fill"),"empty barrel cannot refill")
	check(menu(g,barrel_r,"resource_build_water_store") and barrel_r.building.water==5,"water returned to barrel")
	g.player_survival.thirst=24.0
	check(menu(g,barrel_r,"resource_build_water_drink") and barrel_r.building.water==2 and g.player_survival.thirst==0.0,"direct drinking consumes exact finite water")
	q=g.auto_player.source(g,barrel,"water")
	check(q.get("kind")=="resource_build_water_drink" and q.get("uid")==barrel_r.id,"autopilot sees nonempty barrel")
	check(stand(g,p+Vector2i(3,1)),"cabinet stand")
	var cab:Dictionary=B.layer_at(w,cabinet,2)
	check(menu(g,cab,"resource_build_storage") and g.storage_view.visible and "32" in g.storage_view.status.text,"cabinet opens shared storage UI with capacity")
	var sv=g.storage_view;sv.item_id="ECO_PLANK";sv.amount.value=4;sv.refresh(true)
	var n:int=E.counts(w).get("ECO_PLANK",0)
	sv.deposit.pressed.emit();g.pump_build()
	check(cab.building.storage.get("ECO_PLANK",0)==4 and E.counts(w).get("ECO_PLANK",0)==n-4,"cabinet deposit conserves items")
	sv.amount.value=1;sv.refresh(true);sv.withdraw.pressed.emit();g.pump_build()
	check(cab.building.storage.get("ECO_PLANK",0)==3 and E.counts(w).get("ECO_PLANK",0)==n-3,"cabinet withdrawal conserves items")
	await capture("furniture_cabinet_dec09")
	sv.hide()
	var copy=clone(w)
	check(copy!=null and B.layer_at(copy,barrel,2).get("building",{}).get("water",-1)==2 and B.layer_at(copy,cabinet,2).get("building",{}).get("storage",{}).get("ECO_PLANK",0)==3,"native world save preserves furniture and finite stock")
	var forged:Dictionary=barrel_r.duplicate(true);forged.building.water=41
	check(not B.valid(w,forged,w.minute),"forged overfull barrel rejected")
	forged=lr.duplicate(true);forged.building.fuel_until=w.minute+181
	check(not B.valid(w,forged,w.minute),"forged excessive lamp fuel rejected")
	var snap:Dictionary=g.snapshot()
	check(g.apply_snapshot(snap) and B.layer_at(g.ecology,barrel,2).get("building",{}).get("water",-1)==2 and B.layer_at(g.ecology,cabinet,2).get("building",{}).get("storage",{}).get("ECO_PLANK",0)==3,"full formal save retains actual furniture state")
	root.remove_child(g);g.free();result()
