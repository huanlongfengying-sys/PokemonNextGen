extends "res://tools/qa_formal_production_dec09.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var supplies={"ECO_STONE":20,"ECO_RAW_METAL":5,"ECO_RAW_STONE":5,"ECO_REFINED_METAL":10,"ECO_PLANK":10,"ECO_CORD":4,"ECO_CHARCOAL":2,"ECO_COMPOST":1,"ECO_CANTEEN_FULL":1,"ORANBERRY":3}
	var bag=T.bag(w,T.PLAYER)
	for id in supplies:bag.add(id,supplies[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var p:=site(g)
	check(p.x>=0,"isolated native site")
	if p.x<0:result();return
	check(kit_craft(g,"build_smelter") and kit(g,"ECO_BUILD_SMELTER",p,p+Vector2i(0,1)),"isolated smelter")
	check(kit_craft(g,"build_anvil") and kit(g,"ECO_BUILD_ANVIL",p+Vector2i(2,0),p+Vector2i(2,1)),"isolated anvil")
	check(kit_craft(g,"build_compost") and kit(g,"ECO_BUILD_COMPOST",p+Vector2i(0,2),p+Vector2i(0,1)),"isolated compost")
	var crop:=Vector2i(-1,-1);var farmer:=Vector2i(-1,-1)
	for radius in range(2,32):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var q:=p+Vector2i(x,y)
				if not B.safe_cell(w,q) or w.Entities.Berries.root_near(w,q)=="" or w.region_id(q)!=w.region_id(p):continue
				var soil:Dictionary=w.soil.get(w.key(q),w.Entities.soil_default(w,q))
				if soil.moisture<35 or soil.moisture>80 or soil.fertility<25 or soil.fertility>88 or soil.compaction>60:continue
				for d in w.DIRS:
					var at:Vector2i=q+d
					if w.walkable(at) and w.resource_at(at)=="" and w.SpatialMotion.player_clear(w,at,at):crop=q;farmer=at;break
				if crop.x>=0:break
			if crop.x>=0:break
		if crop.x>=0:break
	check(crop.x>=0 and stand(g,farmer),"natural crop site")
	if crop.x<0:result();return
	g.player_survival.energy=100.0;g.begin_sow("ORANBERRY");g.queue_build(crop);g.pump_build();g.cancel_build()
	var r:Dictionary=w.resources.get(w.resource_at(crop),{})
	check(w.Entities.Berries.is_plant(r),"native planting")
	if not w.Entities.Berries.is_plant(r):result();return
	check(menu(g,r,"resource_irrigate") and menu(g,r,"resource_compost"),"native tending")
	var snap:Dictionary=g.snapshot()
	check(w.Entities.valid(w,snap.ecology.resources,snap.ecology.soil,true,w.minute,true,snap.ecology.water_cells),"actual resource and soil validator")
	var copy=clone(w)
	check(copy!=null,"isolated native save restores")
	# Full formal save is tested on the live instance before the local hourly fixture.
	var restored:bool=g.apply_snapshot(snap)
	check(restored and g.ecology.Entities.Berries.is_plant(g.ecology.resources.get(g.ecology.resource_at(crop),{})),"isolated full formal snapshot restores")
	if restored:
		w=g.ecology;r=w.resources[w.resource_at(crop)]
	var init_age:int=r.environment.age
	var stages:Dictionary={}
	for i in range(24):
		w.minute+=60
		w.Entities.soil_hourly_one(w,w.key(crop))
		w.Entities.plant_hourly_one(w,r)
		stages[w.Entities.Berries.stage(r)]=true
	print("CROP_HOURLY ",r.environment.berry_progress," ",r.environment.products.fruit," ",stages)
	check(r.environment.age==init_age+1440 and r.environment.products.fruit>0 and stages.has(1) and stages.has(2) and stages.has(3) and stages.has(4),"isolated native hourly owners grow actual fruit")
	if r.environment.products.fruit>0:
		var n:int=r.environment.products.fruit;var count:int=E.counts(w).get("ORANBERRY",0)
		var drop:String=w.Entities.Berries.harvest(w,r,farmer,T.PLAYER,2)
		check(drop!="" and r.environment.products.fruit==n-2 and w.Entities.Berries.pickup(w,w.resources[drop],farmer,T.PLAYER)==2 and E.counts(w).get("ORANBERRY",0)==count+2,"harvest and pickup conserve actual crop")
	root.remove_child(g);g.free();result()
