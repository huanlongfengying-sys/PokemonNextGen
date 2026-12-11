extends "res://tools/qa_formal_survival_dec09.gd"
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
func make(g,id:String)->bool:
	var w=g.ecology;g.player_survival.energy=100.0
	var r:Dictionary=E.RECIPES[id];var before:Dictionary=E.counts(w).duplicate()
	var done:=E.complete(w,g.player_equipment,g.player_survival,id)
	if not done.ok:
		print("CRAFT_REJECT ",id," ",done);return false
	var after:=E.counts(w)
	for k in r["in"]:
		if int(after.get(k,0))!=int(before.get(k,0))-int(r["in"][k]):return false
	return int(after.get(r.out,0))==int(before.get(r.out,0))+int(r.quantity) and is_equal_approx(float(g.player_survival.energy),100.0-float(r.energy))
func stand(g,p:Vector2i)->Vector2i:
	var w=g.ecology
	for d in w.DIRS:
		var at:Vector2i=p+d
		if w.inside(at) and w.walkable(at) and w.SpatialMotion.player_clear(w,at,at) and w.region_id(at)==w.region_id(p):return at
	return Vector2i(-1,-1)
func capture(g,name:String)->void:
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/"+name+".png")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	# The bulk conversion matrix uses finite fixture inputs, not a claim
	# that these amounts were naturally harvested during the test.
	var bag=T.bag(w,T.PLAYER)
	for id in {"ECO_FIBER":120,"ECO_WOOD":32,"ECO_PLANK":12,"ECO_STONE":20,"ECO_RAW_METAL":36,"ORANBERRY":3,"PECHABERRY":6,"SITRUSBERRY":2}:
		bag.add(id,{"ECO_FIBER":120,"ECO_WOOD":32,"ECO_PLANK":12,"ECO_STONE":20,"ECO_RAW_METAL":36,"ORANBERRY":3,"PECHABERRY":6,"SITRUSBERRY":2}[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	check(E.GOODS.keys().all(func(id):return g.PlayerUI.item_icon(id)!=null),"all craft art assets load")
	check(E.RECIPES.size()==20,"20 registered crafting recipes")
	g.craft_button.pressed.emit();await process_frame
	var cv=g.craft_view
	check(cv.visible and cv.slots.has("feet") and cv.recipes.item_count==20,"new recipes and boots slot in actual UI")
	cv.selected="cord";cv.refresh(true);check(not cv.make_button.disabled,"cord material available in UI")
	var before:Dictionary=E.counts(w).duplicate()
	cv.make_button.pressed.emit();g.pump_gear()
	check(not g.craft_job.is_empty() and before==E.counts(w),"UI starts real timed crafting without pre-debit")
	var deadline:int=g.craft_job.started+g.craft_job.duration
	while w.minute<deadline:
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
	check(g.craft_job.is_empty() and E.counts(w).get("ECO_CORD",0)==1 and E.counts(w).get("ECO_FIBER",0)==116,"timed craft completes and debits exact material")
	cv.hide()
	for i in range(7):check(make(g,"cord"),"cord batch "+str(i))
	for i in range(6):check(make(g,"cloth"),"cloth batch "+str(i))
	for id in ["dressing","ration","canteen","metal_hammer","woven_vest","metal_shield","hiking_boots","lantern"]:
		check(make(g,id),"exact native craft conversion "+id)
	# Rejection cannot debit either the source bag or stamina.
	before=E.counts(w).duplicate()
	var energy:float=g.player_survival.energy
	check(not E.complete(w,g.player_equipment,g.player_survival,"metal_hammer").ok and E.counts(w)==before and g.player_survival.energy==energy,"duplicate durable gear rejected atomically")
	# Find real surface iron ore classified by existing mineral owner.
	var iron:Dictionary={}
	for r in w.resources.values():
		if r.kind!="ore" or r.stock<=0 or S.material_item(w,r)!="ECO_RAW_METAL" or w.resource_at(w.pos(r.cell))!=r.id or not S.safe_work(w,r):continue
		var at:=stand(g,w.pos(r.cell))
		if at.x>=0 and g.load_map(w.region_id(at),at,2):iron=r;break
	if not iron.is_empty():
		var stock:int=iron.stock;var metal:int=E.counts(w).get("ECO_RAW_METAL",0)
		g.player_survival.energy=100.0
		g.player_intent={"kind":"resource_material","uid":iron.id,"point":w.pos(iron.cell),"map":g.map_id,"world":w.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		g.player_intent_tick(0.0)
		check(iron.stock<stock and E.counts(w).get("ECO_RAW_METAL",0)-metal==stock-iron.stock,"natural iron ore supplies metal with exact source debit")
	else:print("NATURAL_IRON_SITE_UNAVAILABLE")
	# Real water tile, not a fabricated water object.
	var source:=Vector2i(-1,-1)
	for raw in w.water_cells.values():
		var p:Vector2i=w.pos(raw)
		if not w.Entities.potable_at(w,p) or w.Entities.Basins.at(w,p).get("stock",0)<5:continue
		var at:=stand(g,p)
		if at.x>=0 and g.load_map(w.region_id(at),at,2):source=p;break
	check(source.x>=0,"natural reachable potable source")
	if source.x<0:result();return
	var pool:Dictionary=w.Entities.Basins.at(w,source);var water:int=pool.stock
	var screen:Vector2=g.actor_layer.get_global_transform_with_canvas()*Vector2(source*32+Vector2i(16,16))
	var opened:bool=g.player_resource_menu(screen)
	var index:int=g.trainer_menu_rows.find_custom(func(row):return row.value=="resource_fill") if opened else -1
	check(index>=0,"right-click actual water exposes refill")
	if index>=0:g.trainer_menu.id_pressed.emit(index);g.trainer_menu.hide()
	check(pool.stock==water-5 and E.counts(w).get("ECO_CANTEEN_FULL",0)==1 and not E.counts(w).has("ECO_CANTEEN"),"five units removed and empty container converted")
	var filled_water:int=pool.stock
	check(not E.fill_canteen(w,g.cell,source) and pool.stock==filled_water,"no empty container prevents repeat debit")
	check(make(g,"fruit_drink"),"filled container and berry converted to drink")
	# Existing bag action performs use and returns original container.
	g.player_survival.thirst=70.0;g.player_survival.hunger=60.0
	g.player_bag_toggle();var bv=g.player_bag_view
	bv.set_pocket(6);bv.selected="ECO_FRUIT_DRINK";bv.show_detail()
	check(bv.eat_action.visible,"prepared drink actually usable through bag")
	bv.eat_action.pressed.emit();g.pump_player_food()
	check(g.player_survival.thirst==26.0 and g.player_survival.hunger==42.0 and E.counts(w).get("ECO_CANTEEN",0)==1 and pool.stock==filled_water,"drink consumes inventory, returns empty and does not double debit water")
	g.player_bag_close()
	check(E.fill_canteen(w,g.cell,source),"returned bottle refills")
	g.player_survival.thirst=0.0;g.player_survival.hunger=0.0
	check(not E.use_item(w,g.player_survival,"ECO_CANTEEN_FULL") and E.counts(w).get("ECO_CANTEEN_FULL",0)==1,"full needs don't waste drink")
	g.player_survival.thirst=60.0
	g.auto_button.pressed.emit()
	for i in range(180):
		if g.player_survival.thirst<=20:break
		await process_frame
	check(g.player_survival.thirst<=20 and E.counts(w).get("ECO_CANTEEN",0)==1,"autopilot uses carried water")
	g.player_auto_manual()
	g.player_survival.hunger=60.0;g.player_survival.thirst=0.0
	g.auto_button.pressed.emit()
	for i in range(180):
		if not E.counts(w).has("ECO_RATION"):break
		await process_frame
	check(not E.counts(w).has("ECO_RATION") and g.player_survival.hunger<=26.0,"autopilot uses manufactured food")
	g.player_auto_manual()
	g.player_survival.hunger=0.0;g.player_survival.thirst=0.0;g.player_survival.hp=55.0
	g.auto_button.pressed.emit()
	for i in range(180):
		if g.player_survival.hp>55.0:break
		await process_frame
	check(g.player_survival.hp==67.0 and E.counts(w).get("ECO_DRESSING",0)==1,"autopilot uses first aid without creating health items")
	g.player_auto_manual()
	g.player_survival.hp=100.0
	check(not E.use_item(w,g.player_survival,"ECO_DRESSING") and E.counts(w).get("ECO_DRESSING",0)==1,"full health rejects aid without consuming")
	check(E.equip(w,g.player_equipment,"ECO_HIKING_BOOTS") and E.equip(w,g.player_equipment,"ECO_METAL_HAMMER") and E.equip(w,g.player_equipment,"ECO_WOVEN_VEST") and E.equip(w,g.player_equipment,"ECO_METAL_SHIELD"),"new gear actually equips independently")
	g.player_survival.energy=100.0
	var moved:=false;var initial_cell:Vector2i=g.cell
	for d in g.STEPS:
		if g.request_step(d,false):moved=true;break
	check(moved and g.cell!=initial_cell and is_equal_approx(float(g.player_survival.energy),99.94) and g.player_equipment.wear.ECO_HIKING_BOOTS==479,"actual walking costs half SP and wears boots")
	check(is_equal_approx(E.defend(w,g.player_equipment,20.0),12.6) and g.player_equipment.wear.ECO_WOVEN_VEST==63 and g.player_equipment.wear.ECO_METAL_SHIELD==148,"new vest and shield reduce real defense adapter damage")
	var rock:=select_site(g,"rock")
	check(not rock.is_empty(),"real mining target")
	if not rock.is_empty():
		g.player_survival.energy=100.0;var oldhp:float=rock.environment.health
		g.player_intent={"kind":"resource_break","uid":rock.id,"point":w.pos(rock.cell),"map":g.map_id,"world":w.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		g.player_intent_tick(0.0)
		check(is_equal_approx(float(rock.environment.health),maxf(0,oldhp-75)) and is_equal_approx(float(g.player_survival.energy),95.5) and g.player_equipment.wear.ECO_METAL_HAMMER==143,"new hammer uses actual mining and stamina")
	check(E.equip(w,g.player_equipment,"ECO_LANTERN"),"lantern swaps offhand")
	g.refresh_camp(0.0)
	check(g.camp_view.light.enabled and g.camp_view.light_item=="ECO_LANTERN" and is_equal_approx(g.camp_view.light.texture_scale,1.85),"lantern uses native larger light and own art")
	await capture(g,"craft_more_lantern_dec09")
	g.craft_button.pressed.emit();await process_frame
	cv.selected="lantern";cv.refresh(true)
	await capture(g,"craft_more_ui_dec09")
	cv.hide()
	check(E.valid(g.player_equipment,E.counts(w)),"bag and equipment consistent")
	var snap:Dictionary=g.snapshot()
	check(clone(w)!=null,"native water ledger and bag roundtrip")
	check(g.apply_snapshot(snap) and g.player_equipment==snap.player_equipment and E.counts(g.ecology)==snap.ecology.trainers[T.PLAYER].bag,"actual full formal save roundtrip")
	root.remove_child(g);g.free();result()
