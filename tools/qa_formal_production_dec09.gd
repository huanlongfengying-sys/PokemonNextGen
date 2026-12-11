extends "res://tools/qa_formal_rooms_dec09.gd"
func job(g,id:String,expect:bool=true)->bool:
	var w=g.ecology
	g.player_survival.energy=100.0
	var r:Dictionary=E.RECIPES[id];var before:Dictionary=E.counts(w).duplicate()
	g.queue_gear("craft",id);g.pump_gear()
	if not expect:return g.craft_job.is_empty() and E.counts(w)==before
	if g.craft_job.is_empty():print("JOB_REJECT ",id," ",E.can_work(w,g.player_equipment,g.player_survival,id));return false
	var end:int=g.craft_job.started+g.craft_job.duration
	var guard:=0
	while w.minute<end and guard<2000 and not g.craft_job.is_empty():
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear();guard+=1
	var after:Dictionary=E.counts(w)
	return g.craft_job.is_empty() and int(after.get(r.out,0))==int(before.get(r.out,0))+int(r.quantity) and r["in"].keys().all(func(k):return int(after.get(k,0))==int(before.get(k,0))-int(r["in"][k]))
func kit_craft(g,id:String)->bool:
	var w=g.ecology;g.player_survival.energy=100.0
	var before:Dictionary=E.counts(w).duplicate();var r:Dictionary=E.RECIPES[id]
	var done:=E.complete(w,g.player_equipment,g.player_survival,id)
	return done.ok and int(E.counts(w).get(r.out,0))==int(before.get(r.out,0))+int(r.quantity) and r["in"].keys().all(func(k):return int(E.counts(w).get(k,0))==int(before.get(k,0))-int(r["in"][k]))
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	check(["ECO_BUILD_SMELTER","ECO_BUILD_ANVIL","ECO_BUILD_COMPOST","ECO_CHARCOAL","ECO_REFINED_METAL","ECO_COMPOST","ECO_DRIED_FRUIT","ECO_FORGED_BLADE","ECO_FORGED_HAMMER"].all(func(id):return g.PlayerUI.item_icon(id)!=null),"nine donor icons load")
	# Finite isolated fixture, not a claim that every resource was naturally gathered.
	var supplies={"ECO_WOOD":50,"ECO_STONE":30,"ECO_RAW_STONE":6,"ECO_RAW_METAL":48,"ECO_PLANK":20,"ECO_CORD":8,"ECO_FIBER":18,"ORANBERRY":10,"PECHABERRY":8,"ECO_CANTEEN":2}
	var bag=T.bag(w,T.PLAYER)
	for id in supplies:bag.add(id,supplies[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for id in ["build_smelter","build_fire","build_compost"]:check(kit_craft(g,id),"native finite facility kit "+id)
	var p:=site(g)
	check(p.x>=0,"real native production site")
	if p.x<0:result();return
	var fire:=p;var furnace:=p+Vector2i(2,0);var compost:=p+Vector2i(0,2);var anvil:=p+Vector2i(2,2)
	check(kit(g,"ECO_BUILD_FIRE",fire,p+Vector2i(0,1)) and kit(g,"ECO_BUILD_SMELTER",furnace,p+Vector2i(2,1)) and kit(g,"ECO_BUILD_COMPOST",compost,p+Vector2i(0,1)),"three actual native facilities placed")
	var fr:Dictionary=B.layer_at(w,fire,2);var sm:Dictionary=B.layer_at(w,furnace,2);var cp:Dictionary=B.layer_at(w,compost,2)
	check(stand(g,p+Vector2i(0,1)),"fire stand")
	check(job(g,"charcoal",false),"unlit fire cannot make charcoal")
	check(menu(g,fr,"resource_build_fuel"),"actual fuel menu starts fire")
	var charcoal_ok:=true
	for i in range(3):
		if not await_job(g,"charcoal"):charcoal_ok=false;break
	check(charcoal_ok and E.counts(w).get("ECO_CHARCOAL",0)==6,"native timed charcoal jobs consume twelve wood")
	check(await_job(g,"dried_fruit") and E.counts(w).get("ECO_DRIED_FRUIT",0)==2,"native timed dried fruit conversion")
	g.player_survival.hunger=50.0;g.player_survival.thirst=40.0
	check(E.use_item(w,g.player_survival,"ECO_DRIED_FRUIT") and g.player_survival.hunger==28.0 and g.player_survival.thirst==40.0,"dried fruit consumes one ration without free water")
	check(stand(g,p+Vector2i(2,1)),"furnace stand")
	check(job(g,"smelt",false),"cold smelter rejects timed recipe")
	check(menu(g,sm,"resource_build_fuel") and B.lit(w,sm) and E.counts(w).get("ECO_CHARCOAL",0)==4,"furnace burns two actual charcoal")
	check(g.ecology_view.plants[sm.id].get_parent().get_node("CampfireFlame").is_playing() and g.ecology_view.plants[sm.id].get_parent().get_node("CampfireLight").enabled,"actual animated smelter and light")
	await capture("production_smelter_dec09")
	check(menu(g,sm,"resource_build_smelt") and g.craft_view.selected=="smelt","native station menu selects smelting")
	g.craft_view.hide()
	var ore:int=E.counts(w).get("ECO_RAW_METAL",0)
	g.player_survival.energy=100.0
	g.queue_gear("craft","smelt");g.pump_gear()
	check(not g.craft_job.is_empty(),"native smelting job starts")
	check(menu(g,sm,"resource_build_extinguish"),"interrupt heat")
	g.pump_gear()
	check(g.craft_job.is_empty() and E.counts(w).get("ECO_RAW_METAL",0)==ore and E.counts(w).get("ECO_REFINED_METAL",0)==0,"extinguished production cancels without conversion")
	# Add one more actual charcoal batch to pay for the interrupted furnace.
	check(stand(g,p+Vector2i(0,1)),"return to campfire")
	if not B.lit(w,fr):menu(g,fr,"resource_build_fuel")
	if not E.heat_remaining(w,g.cell,E.RECIPES.charcoal):
		menu(g,fr,"resource_build_extinguish");menu(g,fr,"resource_build_fuel")
	check(await_job(g,"charcoal"),"replacement charcoal paid")
	check(stand(g,p+Vector2i(2,1)),"return to furnace")
	var melt_ok:=true
	for i in range(12):
		if not E.heat_remaining(w,g.cell,E.RECIPES.smelt):
			if B.lit(w,sm):menu(g,sm,"resource_build_extinguish")
			if not menu(g,sm,"resource_build_fuel") or not B.lit(w,sm):melt_ok=false;break
		if not await_job(g,"smelt"):melt_ok=false;break
	check(melt_ok and E.counts(w).get("ECO_REFINED_METAL",0)==24 and E.counts(w).get("ECO_RAW_METAL",0)==ore-36,"twelve timed smelts convert finite ore into 24 ingots")
	check(kit_craft(g,"build_anvil") and kit(g,"ECO_BUILD_ANVIL",anvil,p+Vector2i(2,1)),"forged anvil uses actual produced ingots")
	var ar:Dictionary=B.layer_at(w,anvil,2)
	check(menu(g,ar,"resource_build_forge") and g.craft_view.selected=="forge_blade","actual forge menu")
	g.craft_view.hide()
	check(await_job(g,"forge_blade") and await_job(g,"forge_hammer"),"timed anvil jobs consume refined metal")
	check(E.equip(w,g.player_equipment,"ECO_FORGED_HAMMER") and E.work(w,g.player_equipment,"stone").work_damage==3.6,"new tool equips existing mining adapter")
	var tool:=E.work(w,g.player_equipment,"stone")
	var rock:=select_site(g,"rock")
	check(not rock.is_empty(),"real rock for forged tool")
	if not rock.is_empty():
		g.player_survival.energy=100.0;var old:float=rock.environment.health
		g.player_intent={"kind":"resource_break","uid":rock.id,"point":w.pos(rock.cell),"map":g.map_id,"world":w.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		g.player_intent_tick(0.0)
		check(is_equal_approx(float(rock.environment.health),maxf(0,old-90)) and is_equal_approx(float(g.player_survival.energy),96.2) and g.player_equipment.wear.ECO_FORGED_HAMMER==199,"actual mining damage stamina and wear")
	check(stand(g,p+Vector2i(0,1)),"compost stand")
	check(menu(g,cp,"resource_build_compost") and g.craft_view.selected=="compost","compost station menu")
	g.craft_view.hide()
	check(await_job(g,"compost") and E.counts(w).get("ECO_COMPOST",0)==2,"two-hour actual compost job")
	# Select natural potable source and legal sowing location near a real tree.
	var source:=Vector2i(-1,-1);var bank:=Vector2i(-1,-1)
	for raw in w.water_cells.values():
		var pt:Vector2i=w.pos(raw)
		if not w.Entities.potable_at(w,pt) or w.Entities.Basins.at(w,pt).get("stock",0)<5:continue
		for d in w.DIRS:
			var at:Vector2i=pt+d
			if w.walkable(at) and w.SpatialMotion.player_clear(w,at,at):source=pt;bank=at;break
		if source.x>=0:break
	check(source.x>=0 and stand(g,bank),"native potable source")
	if source.x<0:result();return
	var pool:Dictionary=w.Entities.Basins.at(w,source);var water:int=pool.stock
	check(E.fill_canteen(w,bank,source) and pool.stock==water-5,"irrigation water extracted from real basin")
	var crop:=Vector2i(-1,-1);var farmer:=Vector2i(-1,-1)
	for radius in range(2,24):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var q:=bank+Vector2i(x,y)
				if not B.safe_cell(w,q) or w.Entities.Berries.root_near(w,q)=="" or w.region_id(q)!=w.region_id(bank):continue
				var ground:Dictionary=w.soil.get(w.key(q),w.Entities.soil_default(w,q))
				if ground.moisture<35 or ground.moisture>80 or ground.fertility<25 or ground.fertility>88 or ground.compaction>60:continue
				for d in w.DIRS:
					var at:Vector2i=q+d
					if w.walkable(at) and w.resource_at(at)=="" and w.SpatialMotion.player_clear(w,at,at) and w.region_id(at)==w.region_id(q):crop=q;farmer=at;break
				if crop.x>=0:break
			if crop.x>=0:break
		if crop.x>=0:break
	check(crop.x>=0 and stand(g,farmer),"natural crop soil and stand")
	if crop.x<0:result();return
	g.player_survival.energy=100.0
	var berries:int=E.counts(w).get("ORANBERRY",0)
	g.player_bag_toggle();var bv=g.player_bag_view
	bv.set_pocket(5);bv.selected="ORANBERRY";bv.show_detail()
	check(bv.plant_action.visible,"actual bag sow control")
	bv.plant_action.pressed.emit()
	check(g.build_mode=="sow:ORANBERRY" and is_instance_valid(g.build_preview),"actual sow preview")
	g.queue_build(crop);g.pump_build();g.cancel_build()
	var r:Dictionary=w.resources.get(w.resource_at(crop),{})
	check(w.Entities.Berries.is_plant(r) and r.environment.berry_progress==0 and r.environment.products.fruit==0 and E.counts(w).get("ORANBERRY",0)==berries-1,"selected planting consumes actual fruit and produces seedling")
	if not w.Entities.Berries.is_plant(r):result();return
	var soil:Dictionary=w.Entities.soil_at(w,crop);var moist:int=soil.moisture;var fert:int=soil.fertility
	check(menu(g,r,"resource_irrigate") and soil.moisture==moist+20 and E.counts(w).get("ECO_CANTEEN_FULL",0)==0,"actual irrigation raises native moisture by 20 and returns empty canteen")
	check(menu(g,r,"resource_compost") and soil.fertility==fert+12 and E.counts(w).get("ECO_COMPOST",0)==1,"actual compost modifies native fertility")
	check(r.environment.berry_progress==0 and r.environment.products.fruit==0,"tending never skips growth stages")
	check(not w.Entities.Berries.tend(w,r,farmer,g.player_survival,true) and soil.moisture==moist+20,"no full water container means no extra moisture")
	await capture("production_seedling_dec09")
	# Use an isolated copy and exactly the existing hourly plant and soil owners.
	# No accelerated growth coefficient, fixture clock only.
	var copy=clone(w)
	check(copy!=null,"full native world restores new recipes facilities and seedling")
	if copy!=null:
		var crop_copy:Dictionary=copy.resources[r.id];var sc:Dictionary=copy.Entities.soil_at(copy,crop)
		var initial_age:int=crop_copy.environment.age
		var stages:Dictionary={}
		for i in range(24):
			copy.minute+=60
			copy.Entities.soil_hourly_one(copy,copy.key(crop))
			copy.Entities.plant_hourly_one(copy,crop_copy)
			stages[copy.Entities.Berries.stage(crop_copy)]=true
		check(crop_copy.environment.age==initial_age+1440 and crop_copy.environment.products.fruit>0 and stages.has(1) and stages.has(2) and stages.has(3) and stages.has(4),"24 actual hourly plant/soil owner calls produce mature fruit")
		if crop_copy.environment.products.fruit>0:
			var n:int=crop_copy.environment.products.fruit
			var count:int=E.counts(copy).get("ORANBERRY",0)
			var drop:String=copy.Entities.Berries.harvest(copy,crop_copy,farmer,T.PLAYER,2)
			check(drop!="" and crop_copy.environment.products.fruit==n-2 and copy.Entities.Berries.pickup(copy,copy.resources[drop],farmer,T.PLAYER)==2 and E.counts(copy).get("ORANBERRY",0)==count+2,"real grown fruit harvested and picked into bag")
	var snap:Dictionary=g.snapshot()
	check(g.apply_snapshot(snap) and g.ecology.Entities.Berries.is_plant(g.ecology.resources.get(g.ecology.resource_at(crop),{})) and E.valid(g.player_equipment,E.counts(g.ecology)),"full formal save restores crops and forged equipment")
	root.remove_child(g);g.free();result()
func await_job(g,id:String)->bool:return job(g,id,true)
