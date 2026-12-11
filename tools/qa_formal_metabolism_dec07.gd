extends "res://tools/qa_formal_wild_end.gd"
const N=preload("res://runtime/ecology/ecology_size.gd")
const ST=preload("res://runtime/ecology/ecology_combat_stamina.gd")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var a:Dictionary={"species_id":"PIKACHU","size_value":0.5,"hunger":45.0}
	var p:Dictionary=w.Profiles.get_profile(a)
	var m:=N.food_meal(a,8.0,p)
	check(m==25 and absf(N.food_satiation(a,m,8.0,p)-40.0)<0.001,"25 food units per reference meal")
	check(absf(N.hunger_step(p)*288.0/40.0-2.5)<0.00001,"2.5 basal meals per day")
	var big:Dictionary={"species_id":"SNORLAX","size_value":0.5,"hunger":45.0}
	var bp:Dictionary=w.Profiles.get_profile(big)
	check(N.food_meal(big,8.0,bp)>m*20,"absolute species mass and special appetite")
	var q:=Vector2i(-1,-1)
	for y in range(game.cell.y-5,game.cell.y+6):
		for x in range(game.cell.x-5,game.cell.x+6):
			var t:=Vector2i(x,y)
			if w.walkable(t) and w.walkable(t+Vector2i.RIGHT) and w.distance(t,game.cell)>2 and w.SpatialMotion.player_clear(w,t,t) and w.SpatialMotion.player_clear(w,t+Vector2i.RIGHT,t+Vector2i.RIGHT):q=t;break
		if q.x>=0:break
	check(q.x>=0,"real terrain")
	if q.x<0:result();return
	var body:=actor(w,q,20,"THUNDERSHOCK")
	check(not body.is_empty(),"real individual")
	if body.is_empty():result();return
	body.hunger=5.0;body.energy=98.0
	var old:float=body.hunger
	var en:float=body.energy
	var paid:=ST.spend(body,"THUNDERSHOCK")
	check(not paid.is_empty() and absf(body.hunger-old-(en-body.energy)*N.EXERTION_HUNGER)<0.000001,"real skill debit increases hunger")
	var refused_h:float=body.hunger
	check(ST.spend(body,"THUNDERSHOCK").is_empty() and body.hunger==refused_h,"rejected cast no hunger debit")
	var before:float=body.hunger
	var pre_en:float=body.energy
	body.erase("rt_position")
	w.approach(body,{"id":"","goal":q+Vector2i.RIGHT},"crawl")
	for i in range(360):
		if not body.has("rt_walk"):break
		w.Motor.advance_walk(w,body)
	check(w.pos(body.cell)==q+Vector2i.RIGHT and body.energy<pre_en and body.hunger>before,"physical movement consumes energy and food")
	check(absf(body.hunger-before-(pre_en-body.energy)*N.EXERTION_HUNGER)<0.0001,"movement nutrition exactly follows debit")
	var seed:Dictionary={}
	for r in w.resources.values():
		if r.kind!="seed":continue
		var pos:Vector2i=w.pos(r.cell)
		if not w.resources.has("flower:"+str(r.id).get_slice(":",1)):continue
		if [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)].any(func(d):return w.walkable(pos+d) and w.resource_at(pos+d)==""):seed=r;break
	check(not seed.is_empty(),"native seed pile")
	if seed.is_empty():result();return
	var orig:int=int(seed.stock)
	for i in range(24):w.bio_grow(seed)
	check(seed.stock==orig and w.Entities.growth_rate(w,seed)==0,"no source-free seed regeneration")
	var soil:Dictionary=w.Entities.soil_at(w,w.pos(seed.cell))
	soil.moisture=70;soil.fertility=80;soil.compaction=0
	seed.seed_hours=0
	for i in range(47):w.Entities.plant_hourly_one(w,seed)
	check(seed.seed_hours==47 and seed.stock==orig,"no premature germination")
	w.Entities.germinate(w)
	check(seed.stock==orig,"47-hour seed cannot germinate")
	w.Entities.plant_hourly_one(w,seed)
	for d in [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]:
		var dest:Vector2i=w.pos(seed.cell)+d
		if w.walkable(dest) and w.resource_at(dest)=="":
			var ground:Dictionary=w.Entities.soil_at(w,dest)
			ground.moisture=70;ground.fertility=80;ground.compaction=0
	w.Entities.germinate(w)
	check(seed.stock==orig-1 and int(w.totals.get("seed_germinated",0))==1,"48-hour germination consumes actual edible seed")
	var germ:Array=w.recent_events("plant_germinated")
	check(not germ.is_empty() and w.resources.has(germ.back().data.resource),"real new plant entity")
	if not germ.is_empty():
		var young:Dictionary=w.resources[germ.back().data.resource]
		check(young.environment.age==0 and young.stock==0 and w.Entities.growth_rate(w,young)==0,"seedling not immediately edible")
	var shrub:Dictionary={}
	for r in w.resources.values():
		if r.kind=="shrub":shrub=r;break
	check(not shrub.is_empty(),"actual fruit bush")
	if shrub.is_empty():result();return
	var e:Dictionary=shrub.environment
	var sub:Dictionary=w.Entities.soil_at(w,w.pos(shrub.cell))
	sub.moisture=70;sub.fertility=80;e.products.fruit=0;e.fruit_hours=0
	w.minute=60
	for i in range(71):w.Entities.plant_hourly_one(w,shrub)
	check(e.products.fruit==0 and e.fruit_hours==71,"no fruit before 72 suitable hours")
	sub.moisture=0;w.Entities.plant_hourly_one(w,shrub)
	check(e.fruit_hours==71 and e.products.fruit==0,"drought pauses ripening")
	sub.moisture=70;w.Entities.plant_hourly_one(w,shrub)
	check(e.products.fruit>0 and e.fruit_hours==0 and w.totals.get("fruit_growth",0)==e.products.fruit,"72-hour fruit cohort real stock credit")
	# Actual consumption of ripe fruit and the parent-to-seed-to-bush cycle.
	w.Motor.cancel_walk(body);body.erase("rt_position")
	body.cell=shrub.cell.duplicate();body.activity="rest";body.energy=98.0;body.hunger=45.0
	var fruit_before:int=e.products.fruit
	var parent_seed_before:int=e.products.seed
	check(w.Entities.work(w,body,shrub,"fruit") and e.products.fruit<fruit_before and body.hunger<45.0,"actual ripe fruit is paid by the eating actor")
	check(e.products.seed>parent_seed_before,"eaten fruit releases its real seed")
	w.minute=1440
	var key:String="seed:fruit:"+shrub.id
	w.Entities.disperse_seed(w,shrub)
	if not w.resources.has(key):
		# Dense vegetation may block all four legal seed deposition cells.
		# Use a different naturally existing parent in the same test map.
		for r in w.resources.values():
			if r.kind!="shrub":continue
			var cell:Vector2i=w.pos(r.cell)
			if not [Vector2i(1,2),Vector2i(-1,2),Vector2i(2,-1),Vector2i(-2,-1)].any(func(d):return w.walkable(cell+d) and w.resource_at(cell+d)=="" and not w.Caves.near_portal(w,cell+d,2)):continue
			shrub=r;e=shrub.environment
			body.cell=shrub.cell.duplicate();body.hunger=45.0;body.energy=98.0
			if e.products.fruit<=0:continue
			if not w.Entities.work(w,body,shrub,"fruit"):continue
			key="seed:fruit:"+shrub.id
			w.Entities.disperse_seed(w,shrub)
			if w.resources.has(key):break
	check(w.resources.has(key),"fruit seeds disperse into real edible pile")
	if w.resources.has(key):
		var fresh:Dictionary=w.resources[key]
		check(fresh.stock==1 and fresh.seed_parent==shrub.id,"one parent seed transferred, no duplicate stock")
		var soil2:Dictionary=w.Entities.soil_at(w,w.pos(fresh.cell))
		soil2.moisture=70;soil2.fertility=80;soil2.compaction=0
		for i in range(48):w.Entities.plant_hourly_one(w,fresh)
		for d in [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]:
			var dest:Vector2i=w.pos(fresh.cell)+d
			if w.walkable(dest) and w.resource_at(dest)=="":
				var ground:Dictionary=w.Entities.soil_at(w,dest)
				ground.moisture=70;ground.fertility=80;ground.compaction=0
		w.Entities.germinate(w)
		var child:Dictionary={}
		for receipt in w.recent_events("plant_germinated"):
			if receipt.data.parent==fresh.id:child=w.resources[receipt.data.resource]
		check(not child.is_empty() and child.kind=="shrub" and child.environment.products.fruit==0 and fresh.stock==0,"fruit seed creates correct immature plant and consumes same unit")
	check(clone(w)!=null,"all new fields restore")
	print("METABOLISM_QA ",count-failed,"/",count," seed_per_meal=",m," hunger_per_day=",N.hunger_step(p)*288.0," snorlax_per_meal=",N.food_meal(big,8.0,bp)," fruit=",e.products.fruit)
	root.remove_child(game);game.free();result()
