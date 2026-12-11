extends RefCounted
## Native human executor. The canonical actor owns HP, position and needs;
## its trainer ledger owns the bag. Same planner and conversion owners as
## player autopilot. No extra time, fabricated materials or per-frame AI.
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const H=preload("res://runtime/ecology/ecology_human_skill.gd")
const Settlement=preload("res://runtime/ecology/ecology_human_settlement.gd")
const PREFIX="trainer:human:"
static func owner(a:Dictionary)->String:return Settlement.owner(a)
static func initialize(w,a:Dictionary)->bool:
	if not w.Trainer.register(w,owner(a),0):return false
	a.human_mind=Brain.fresh(owner(a))
	a.human_equipment=E.fresh()
	a.human_job={}
	a.human_due=w.minute
	return true
static func valid(w,a:Dictionary,trainers:Dictionary,minute:int)->bool:
	if a.has("player_avatar") and (a.player_avatar!=true or a.species_id!="HUMAN" or a.get("custody")!="wild"):return false
	if a.species_id!="HUMAN":return not a.has("human_mind") and not a.has("human_equipment") and not a.has("human_job") and not a.has("human_due")
	if a.is_egg or not Brain.valid(a.get("human_mind")) or not trainers.has(owner(a)):return false
	if int(a.human_mind.get("study_due",0))>minute+240:return false
	if not E.valid(a.get("human_equipment"),trainers[owner(a)].get("bag",{})):return false
	if not w.Combat.integral(a.get("human_due")) or a.human_due<0 or a.human_due>minute+180:return false
	var j:Variant=a.get("human_job")
	if not j is Dictionary:return false
	if j.is_empty():return true
	if not E.RECIPES.has(j.get("recipe")) or not j.get("cell") is Array or j.cell.size()!=2 or not j.cell.all(func(n):return w.Combat.integral(n)) or not w.inside(w.pos(j.cell)):return false
	for n in [j.get("started"),j.get("due")]:
		if not w.Combat.integral(n) or n<0:return false
	if j.started>minute or j.due<=j.started or j.due-j.started>int(E.RECIPES[j.recipe].minutes):return false
	var recipe:Dictionary=E.RECIPES[j.recipe]
	if recipe.has("station")!=j.has("station"):return false
	if (recipe.get("station","")=="ECO_BUILD_FIRE" or recipe.get("hot",false))!=j.has("heat_until"):return false
	if j.has("station") and (not j.station is String or j.station==""):return false
	if j.has("heat_until") and (not w.Combat.integral(j.heat_until) or j.heat_until<=j.due):return false
	return true
static func near_player(w,a:Dictionary)->bool:
	if a.get("player_avatar",false):return true
	return w.inside(w.player_obstacle) and w.distance(w.pos(a.cell),w.player_obstacle)<=40
static func available(w,a:Dictionary)->bool:
	if w.get_meta("direct_control_uid","")==a.uid:return false
	return a.get("species_id","")=="HUMAN" and a.alive and a.hp>0 and not a.is_egg and not w.Trainer.contained(a) and not a.has("underground") and (a.attached=="" or w.Entities.Buildings.deck_supported(w,a)) and w.duel_of(a.uid)=="" and not w.Defense.active(a) and not w.rampage_ids.has(a.uid) and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty()
static func ready(w,a:Dictionary)->bool:
	return available(w,a) and near_player(w,a) and not w.Climate.rest_window(w,a) and a.hunger<45 and a.thirst<45 and a.energy>=40 and a.sleep_pressure<60
static func wants_work(w,a:Dictionary)->bool:
	if not a.has("human_mind") or not available(w,a) or not near_player(w,a):return false
	if not a.human_job.is_empty():return ready(w,a)
	if w.minute<int(a.human_due):return false
	return ready(w,a) or Brain.need_goal(a)!="" or Brain.rest_goal(a,a.human_mind.get("rest_mode",""),w.Vitals.percent(a))!=""
static func receipt(w,a:Dictionary,kind:String,ok:bool)->void:
	Brain.remember(a.human_mind,kind,ok,str(w.get_meta("region_id","local")),w.minute)
	w.event("human_task_receipt",a.uid,{"task":kind,"ok":ok,"owner":owner(a)})
static func move_to(w,a:Dictionary,p:Vector2i,radius:int=24)->bool:
	var here:Vector2i=w.pos(a.cell)
	if here==p:return false
	# WEST/EAST are presentation partitions of one navigable native world.
	# Real atlas transitions are still owned by the regional session.
	if w.distance(here,p)>radius or not w.walkable(p):return false
	if w.has_method("coarse_human_move"):return w.coarse_human_move(a,p,radius)
	var route:Array[Vector2i]=w.route(here,p,false,w.ground_blockers(a.uid))
	return not route.is_empty() and w.Motor.queue_ground(w,a,route[0],"crawl")
static func approach_site(w,a:Dictionary,p:Vector2i,radius:int=24)->bool:
	var here:Vector2i=w.pos(a.cell)
	var stands:Array[Vector2i]=[]
	for d in w.DIRS:
		var q:Vector2i=p+d
		if w.inside(q) and w.walkable(q) and w.distance(here,q)<=radius:stands.append(q)
	stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	for q in stands:
		if move_to(w,a,q,radius):return true
	return false
static func stations(w,a:Dictionary)->Dictionary:
	return w.Entities.Buildings.station_catalog(w,w.pos(a.cell),24)
static func target_resource(w,a:Dictionary,item:String,radius:int=24)->Array:
	var here:Vector2i=w.pos(a.cell);var candidates:Array=[]
	var kinds:Array=S.material_sources(item) if item.begins_with("ECO_") else ["berry","shrub"]
	for kind in kinds:
		for id in w.indexed_resource_ids(kind,here,radius):
			var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell)
			if w.distance(here,p)>radius:continue
			if item=="ECO_FIBER" and r.kind=="grass":
				if r.stock<=0 or r.environment.health<15:continue
			elif item.begins_with("ECO_"):
				if S.material_item(w,r)!=item or not r.get("occupants",[]).is_empty() or w.Caves.near_portal(w,p,1):continue
				if not (r.kind in ["tree","rock"] and r.environment.health>0) and w.Materials.source_stock(w,r,S.material_kind(r))<=0:continue
			else:
				var berries=w.Entities.Berries
				if berries.id_of(r)!=item or not (r.kind=="berry" and r.stock>0 or berries.is_plant(r) and r.environment.health>0 and r.environment.products.fruit>0):continue
			candidates.append({"uid":id,"distance":w.distance(here,p)})
	candidates.sort_custom(func(x,y):return x.distance<y.distance)
	return candidates.slice(0,4)
static func collect(w,a:Dictionary,item:String,radius:int=24)->bool:
	var here:Vector2i=w.pos(a.cell);var who:=owner(a)
	var inventory=w.Trainer.bag(w,who)
	if inventory==null or not inventory.can_add(item,1):return false
	for entry in target_resource(w,a,item,radius):
		var r:Dictionary=w.resources[entry.uid];var p:Vector2i=w.pos(r.cell)
		if item.begins_with("ECO_") and r.kind!="grass" and not S.safe_work(w,r):continue
		if w.distance(here,p)>1:
			if approach_site(w,a,p,radius+1):return true
			continue
		var ok:=false
		if item=="ECO_FIBER" and r.kind=="grass":ok=S.fiber(w,a,r,here,who)>0
		elif item.begins_with("ECO_"):
			var material:=S.material_kind(r)
			var tool:=E.work(w,a.human_equipment,material,who)
			var result:=S.gather(w,a,r,here,r.kind in ["tree","rock"] and r.environment.health>0,tool,who)
			ok=result.ok
			if ok and result.get("tool_used",false):E.damage(w,a.human_equipment,tool.id,1,who)
		elif r.kind=="berry":ok=w.Entities.Berries.pickup(w,r,here,who)>0
		else:
			var drop:String=w.Entities.Berries.harvest(w,r,here,who,mini(3,inventory.capacity(item)-inventory.quantity(item)))
			if drop!="":
				ok=w.Entities.Berries.pickup(w,w.resources[drop],here,who)>0
				if not ok:
					receipt(w,a,"harvest:"+item,true);return true
		if ok:
			a.activity="observe";receipt(w,a,"collect:"+item,true);return true
	return false
static func food_source(w,a:Dictionary)->bool:
	for radius in [24,64,128]:
		if food_within(w,a,radius):return true
	return false
static func food_within(w,a:Dictionary,radius:int)->bool:
	var here:Vector2i=w.pos(a.cell);var candidates:Array=[]
	for kind in ["berry","shrub"]:
		for id in w.indexed_resource_ids(kind,here,radius):
			var r:Dictionary=w.resources[id];var berries=w.Entities.Berries
			if w.distance(here,w.pos(r.cell))>radius:continue
			var item:String=berries.id_of(r)
			if not berries.wild_food(item):continue
			if not (kind=="berry" and r.stock>0 or berries.is_plant(r) and r.environment.health>0 and r.environment.products.fruit>0):continue
			candidates.append({"item":item,"distance":w.distance(here,w.pos(r.cell))})
	candidates.sort_custom(func(x,y):return x.distance<y.distance)
	var seen:Dictionary={}
	for entry in candidates:
		if seen.has(entry.item):continue
		seen[entry.item]=true
		if collect(w,a,entry.item,radius):return true
		if seen.size()>=3:break
	return false
static func water_source(w,a:Dictionary,fill:bool)->bool:
	for radius in ([24] if fill else [24,64,128]):
		if water_within(w,a,fill,radius):return true
	return false
static func water_within(w,a:Dictionary,fill:bool,radius:int)->bool:
	var here:Vector2i=w.pos(a.cell);var who:=owner(a);var B=w.Entities.Buildings
	var fixtures:Array=[]
	for id in w.indexed_resource_ids("structure",here,mini(radius,32)):
		var r:Dictionary=w.resources[id]
		var d:int=w.distance(here,w.pos(r.cell))
		if d>mini(radius,32) or B.upper(r) or B.water_capacity(B.type_of(r))<=0 or B.network_water(w,r)<(5 if fill else 1):continue
		fixtures.append({"uid":id,"distance":maxi(0,d-1)})
	var options:Array=[]
	for q in w.indexed_banks(here,radius):
		if not w.walkable(q) or w.distance(here,q)>radius:continue
		for d in w.DIRS:
			var source:Vector2i=q+d
			if not w.Entities.potable_at(w,source):continue
			if w.Entities.Basins.at(w,source).get("stock",0)<(5 if fill else 1):continue
			options.append({"stand":q,"source":source,"distance":w.distance(here,q)});break
	for id in w.indexed_resource_ids("spring",here,radius):
		var r:Dictionary=w.resources[id]
		if r.stock<(5 if fill else 1):continue
		var source:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var q:Vector2i=source+d
			if w.walkable(q) and w.distance(here,q)<=radius:options.append({"stand":q,"source":source,"distance":w.distance(here,q)})
	options.sort_custom(func(x,y):return x.distance<y.distance)
	# Preserve the bounded natural search, and rank both source types
	# on walking distance to contact instead of privileging buildings.
	var candidates:Array=options.slice(0,6)+fixtures
	candidates.sort_custom(func(x,y):return x.distance<y.distance)
	for q in candidates:
		if q.has("uid"):
			var r:Dictionary=w.resources[q.uid]
			var p:Vector2i=w.pos(r.cell)
			if q.distance==0 and B.operate(w,a,r,here,"water_fill" if fill else "water_drink",who):
				receipt(w,a,"fill" if fill else "drink",true);return true
			if q.distance>0 and approach_site(w,a,p,radius):return true
			continue
		if w.distance(here,q.source)<=1:
			var ok:bool=E.fill_canteen(w,here,q.source,who) if fill else S.drink(w,a,here,q.source,who)
			if ok:
				a.activity="drink" if not fill else "observe";receipt(w,a,"fill" if fill else "drink",true);return true
		elif move_to(w,a,q.stand,radius):return true
	return false
static func consume(w,a:Dictionary,id:String)->bool:
	if id=="":return false
	var ok:bool=E.use_item(w,a,id,owner(a)) if E.usable(id) else S.eat(w,a,id,owner(a))
	if ok:
		a.activity="drink" if E.GOODS.get(id,{}).get("use",{}).get("thirst",0)>30 else "eat_seed"
		receipt(w,a,"consume:"+id,true)
	return ok
## Underground human tasks use the same bag/needs and native cave motor.
## No surface resource lookup is valid for a cave-local cell.
static func cave_execute(w,a:Dictionary)->void:
	if w.biology_pending() or w.get_meta("direct_control_uid","")==a.uid or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="" or w.minute<int(a.human_due):return
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or u.has("local_point"):return
	var c:Dictionary=w.caves.get(u.cave,{})
	if c.is_empty():return
	var bag:=E.counts(w,owner(a));var need:=Brain.need_goal(a)
	a.human_due=w.minute+5
	if need!="":
		var food:=Brain.bag_food(w,bag,E.GOODS,need=="water")
		if need=="food" and consume(w,a,food):return
		if need=="water":
			if E.GOODS.get(food,{}).get("use",{}).get("thirst",0)>0 and consume(w,a,food):return
			if w.Caves.seep_drink(w,a,c):return
			if consume(w,a,food):return
	else:
		var mode:=Brain.rest_goal(a,a.human_mind.get("rest_mode",""),w.Vitals.percent(a))
		a.human_mind.rest_mode=mode
		if mode!="":rest_here(w,a,mode=="sleep");return
	var here:Vector2i=w.pos(u.cell);var options:Array=[]
	for i in range(c.portals.size()):
		var e:Dictionary=c.portals[i]
		if e.get("aquatic",false) or not e.open or float(e.width)<w.Caves.required_width(a):continue
		var route:Array=w.Caves.actor_path(w,c,a,here,w.pos(e.inside))
		if not route.is_empty():options.append({"index":i,"route":route})
	options.sort_custom(func(x,y):return x.route.size()<y.route.size())
	for q in options:
		var e:Dictionary=c.portals[q.index]
		if here==w.pos(e.inside):
			if w.Caves.leave(w,a,q.index):return
		else:
			w.Caves.request_move(w,a,w.pos(e.inside))
			if u.has("motion"):return
static func rest_action(w,a:Dictionary,sleeping:bool)->bool:
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var site:Dictionary=B.furniture_at(w,a)
	var factor:float=B.sleep_bonus(site) if sleeping else B.rest_bonus(site)
	if factor<=1.0 and a.energy>=8:
		var choices:Array=[]
		for id in w.indexed_resource_ids("structure",here,12):
			var r:Dictionary=w.resources[id]
			var bonus:float=B.sleep_bonus(r) if sleeping else B.rest_bonus(r)
			if bonus>1.0:choices.append({"p":w.pos(r.cell),"upper":B.upper(r),"score":w.distance(here,w.pos(r.cell))/bonus})
		choices.sort_custom(func(x,y):return x.score<y.score)
		for q in choices.slice(0,3):
			if q.upper:
				if B.navigate_upper(w,a,q.p):return true
			elif B.deck_supported(w,a):
				if B.navigate_upper(w,a,q.p,true):return true
			elif move_to(w,a,q.p):return true
	rest_here(w,a,sleeping)
	w.Vitals.recover(w,a)
	return true
static func rest_here(w,a:Dictionary,sleeping:bool)->void:
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var underground:bool=a.has("underground")
	var site:Dictionary={} if underground else B.furniture_at(w,a)
	var factor:float=B.sleep_bonus(site) if sleeping else B.rest_bonus(site)
	if sleeping:
		var bed:=E.equipped(w,a.human_equipment,"camp",owner(a))
		if not bed.is_empty() and factor<float(bed.sleep_bonus):
			factor=float(bed.sleep_bonus)
			E.damage(w,a.human_equipment,bed.id,1,owner(a))
		if not underground and B.indoor(w,here):factor=maxf(factor,1.15)
	a.activity="sleep" if sleeping else "rest";a.target=""
	w.Vitals.restore_energy(a,(1.5 if sleeping else 0.75)*factor,sleeping)
	if sleeping:a.sleep_pressure=maxf(0.0,float(a.sleep_pressure)-1.6*(factor-1.0))
static func camp_tick(w,a:Dictionary)->void:
	if not a.alive or a.hp<=0 or not a.has("human_equipment"):return
	var who:=owner(a)
	if E.torch_lit(w,a.human_equipment,a,a.has("underground"),w.minute-5,who):
		var torch:=E.equipped(w,a.human_equipment,"offhand",who)
		E.damage(w,a.human_equipment,torch.id,1,who)
static func boots_factor(w,a:Dictionary)->float:
	if not a.has("human_equipment"):return 1.0
	var B=w.Entities.Buildings
	var terrain:float=1.0 if a.has("underground") or B.deck_supported(w,a) else B.surface_cost(w,w.pos(a.cell))
	return float(E.equipped(w,a.human_equipment,"feet",owner(a)).get("move_cost",1.0))*terrain
static func boots_step(w,a:Dictionary)->void:
	if not a.has("human_equipment"):return
	var boots:=E.equipped(w,a.human_equipment,"feet",owner(a))
	if not boots.is_empty():E.damage(w,a.human_equipment,boots.id,1,owner(a))
static func farm(w,a:Dictionary)->bool:
	var mind:Dictionary=a.human_mind;var who:=owner(a);var bag:=E.counts(w,who)
	var here:Vector2i=w.pos(a.cell);var berries=w.Entities.Berries
	var crops:Array=mind.get("crops",[])
	crops=crops.filter(func(id):return berries.is_plant(w.resources.get(id,{})) and w.resources[id].environment.health>0)
	mind.crops=crops
	for id in crops:
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell)
		var soil:Dictionary=w.Entities.soil_at(w,p)
		var item:String=berries.id_of(r)
		if r.environment.products.fruit>0 and Brain.food_stock(w,bag,E.GOODS)<12:
			if w.distance(here,p)<=1:
				var drop:String=berries.harvest(w,r,here,who,3)
				if drop!="":
					berries.pickup(w,w.resources[drop],here,who);receipt(w,a,"farm_harvest",true);return true
			elif approach_site(w,a,p):return true
		var water:bool=soil.moisture<=55 and bag.get("ECO_CANTEEN_FULL",0)>0 and a.thirst<20
		var compost:bool=soil.fertility<=65 and bag.get("ECO_COMPOST",0)>0
		if (water or compost) and r.environment.health>0:
			if w.distance(here,p)>1:
				if approach_site(w,a,p):return true
			elif berries.tend(w,r,here,a,water,who):
				receipt(w,a,"farm_water" if water else "farm_compost",true);return true
	if crops.size()>=4 or Brain.food_stock(w,bag,E.GOODS)<6 or a.energy<55:return false
	if not mind.home.is_empty() and w.distance(here,w.pos(mind.home.cell))>8:return false
	for item in bag:
		if not berries.wild_food(item) or bag[item]<3:continue
		for d in w.DIRS:
			var p:Vector2i=here+d
			if not berries.can_plant(w,item,p):continue
			if berries.plant_selected(w,item,here,p,who):
				S.spend(a,2);crops.append(w.resource_at(p));receipt(w,a,"farm_sow",true);return true
	return false
static func study(_w,_a:Dictionary)->bool:
	return false
static func train_talent(w,a:Dictionary,talent:String,interval:int=60)->bool:
	# Caller owns its transaction boundary (scene input or native biology).
	if a.get("species_id")!="HUMAN" or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="" or interval not in [60,240]:return false
	var mind:Dictionary=a.human_mind
	if w.minute<int(mind.get("study_due",0)):return false
	var state={"talents":mind.get("talents",{}),"practice_wait":0}
	if not H.train(state,a,talent):return false
	mind.talents=state.talents;mind.study_due=w.minute+interval
	receipt(w,a,"study:"+talent,true);return true
static func social(w,a:Dictionary)->bool:
	var who:=owner(a);var here:Vector2i=w.pos(a.cell)
	# This is a sparse, hourly local interaction, not a population-wide pair scan.
	for m in a.human_mind.memories:
		if m.task.begins_with("social:") and int(m.minute)+60>w.minute:return false
	var options:Array=[]
	for b in w.animals.values():
		if a.uid==b.uid or not b.alive or b.is_egg or b.hp<=0 or b.has("underground") or w.distance(here,w.pos(b.cell))>3:continue
		if w.Defense.active(b) or w.duel_of(b.uid)!="":continue
		var hungry:bool=b.get("trainer_id","")==who and b.hunger>=45 and a.hunger<30 and not b.has("rt_walk") and not b.has("rt_space") and not b.has("rt_air") and int(b.get("special_food_minute",-1))!=w.minute
		if hungry:options.append({"uid":b.uid,"score":2.0+float(b.hunger)/100.0,"feed":true})
		elif b.custody=="wild" and b.species_id!="HUMAN":
			options.append({"uid":b.uid,"score":w.Trainer.willingness(b,who),"feed":false})
	options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.uid<y.uid)
	for option in options.slice(0,6):
		var b:Dictionary=w.animals[option.uid]
		if not w.Trainer.contact(w,who,here,b,3):continue
		if option.feed:
			var item:=Brain.bag_food(w,E.counts(w,who),{},false)
			var bag=w.Trainer.bag(w,who)
			if item!="" and w.Entities.Berries.wild_food(item) and bag.remove(item) and w.Entities.Berries.nutrition(w,b,item,1):
				w.trainers[who].bag=bag.snapshot();receipt(w,a,"social:feed",true);return true
			continue
		if w.Trainer.willingness(b,who)>=0.65 and E.counts(w,who).get("POKEBALL",0)>0 and w.Trainer.join(w,who,here,b.uid):
			w.Trainer.set_mode(w,who,b.uid,"follow")
			receipt(w,a,"social:join",true);return true
		if w.Trainer.greet(w,who,here,b.uid):receipt(w,a,"social:greet",true);return true
	# Even an empty observation gets a real retry deadline.
	receipt(w,a,"social:observe",false)
	return false
static func place(w,a:Dictionary,item:String)->bool:
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	for d in w.DIRS:
		var p:Vector2i=here+d
		if not B.safe_cell(w,p,item):continue
		if B.place(w,a,item,p,here,false,owner(a)):
			a.activity="observe";receipt(w,a,"place:"+item,true);return true
	return false
static func station_busy(w,a:Dictionary,uid:String)->bool:
	return w.Entities.Buildings.station_busy(w,a,uid)
static func finish(w,a:Dictionary)->void:
	var j:Dictionary=a.human_job
	if j.is_empty():return
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var ok:bool=ready(w,a) and a.activity=="observe" and j.cell==a.cell and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air")
	if ok and j.has("station"):
		var r:Dictionary=w.resources.get(j.station,{})
		ok=B.station_matches(r,E.RECIPES[j.recipe].get("station","")) and B.near(w,r,here)
		if ok and j.has("heat_until"):ok=B.lit(w,r) and r.building.fuel_until==j.heat_until
	if ok and w.minute<int(j.due):return
	if ok and w.minute<=int(j.due)+5:
		ok=E.complete(w,a.human_equipment,a,j.recipe,false,owner(a),here,str(j.get("station",""))).ok
	else:ok=false
	a.human_job={}
	if a.activity=="awake":a.activity="observe"
	receipt(w,a,"craft:"+str(j.recipe),ok)
	a.human_due=w.minute+5
static func execute(w,a:Dictionary,shared_goal:String="",excluded:Array=[])->void:
	if a.has("underground"):
		cave_execute(w,a);return
	if not a.human_job.is_empty():finish(w,a);return
	if not available(w,a) or not near_player(w,a) or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.minute<int(a.human_due):return
	var who:=owner(a);var bag:=E.counts(w,who);var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var need:=Brain.need_goal(a)
	if B.deck_supported(w,a) and need!="":
		var food:=Brain.bag_food(w,bag,E.GOODS,need=="water")
		if need=="food" and consume(w,a,food) or need=="water" and E.GOODS.get(food,{}).get("use",{}).get("thirst",0)>0 and consume(w,a,food):
			a.human_due=w.minute+5;return
		if need=="water":
			for d in [Vector2i.ZERO]+w.DIRS:
				var r:Dictionary=B.upper_at(here+d,w.resources)
				if B.water_capacity(B.type_of(r))>0 and B.operate(w,a,r,here,"water_drink",who):
					a.human_due=w.minute+5;receipt(w,a,"drink",true);return
		B.navigate_upper(w,a,here,true)
		a.human_due=w.minute+5;return
	if need!="":
		a.human_mind.rest_mode=""
		var food:=Brain.bag_food(w,bag,E.GOODS,need=="water")
		var ok:=false
		if need=="water":
			if E.GOODS.get(food,{}).get("use",{}).get("thirst",0)>0:ok=consume(w,a,food)
			if not ok:ok=water_source(w,a,false)
			if not ok and a.thirst>=65:ok=consume(w,a,food)
		else:ok=consume(w,a,food) or food_source(w,a)
		a.human_due=w.minute+(5 if ok else 15)
		return
	if w.Vitals.percent(a)<65 and bag.get("ECO_DRESSING",0)>0 and consume(w,a,"ECO_DRESSING"):
		a.human_due=w.minute+5;return
	var rest:=Brain.rest_goal(a,a.human_mind.get("rest_mode",""),w.Vitals.percent(a))
	a.human_mind.rest_mode=rest
	if rest!="":
		rest_action(w,a,rest=="sleep")
		a.human_due=w.minute+5;return
	if B.deck_supported(w,a):
		B.navigate_upper(w,a,here,true)
		a.human_due=w.minute+5;return
	if not ready(w,a):return
	a.human_due=w.minute+15
	var mind:Dictionary=a.human_mind
	if mind.home.is_empty():mind.home={"region":str(w.get_meta("region_id","local")),"cell":a.cell.duplicate()}
	for item in ["ECO_SLEEPING_BAG","ECO_STONE_BLADE","ECO_STONE_HAMMER","ECO_TORCH","ECO_HIKING_BOOTS"]:
		if bag.get(item,0)>0 and not a.human_equipment.slots.has(E.GOODS[item].slot):
			receipt(w,a,"equip:"+item,E.equip(w,a.human_equipment,item,who));return
	if bag.get("ECO_CANTEEN",0)>0 and bag.get("ECO_CANTEEN_FULL",0)==0 and water_source(w,a,true):return
	if mind.traits.curiosity>=0.55 and study(w,a):return
	if mind.traits.sociability>=0.55 and social(w,a):return
	if farm(w,a):return
	var facilities:=stations(w,a)
	var goal:String=shared_goal if shared_goal!="" else mind.aim
	if goal in excluded:goal=""
	if goal=="" or facilities.has(goal) or not B.TYPES.has(goal) and bag.get(goal,0)>0:
		goal=Brain.choose_project(mind,bag,facilities,Brain.retry_projects(mind,str(w.get_meta("region_id","local")),w.minute),w.minute,E.GOODS,excluded)
	if shared_goal=="":mind.aim=goal
	if goal=="":return
	var step:=Brain.next_step(goal,1,bag,facilities,E.RECIPES,E.GOODS,B.TYPES)
	var ok:=false
	match step.kind:
		"ready":
			if B.TYPES.has(goal):ok=place(w,a,goal)
		"place":ok=place(w,a,step.item)
		"collect":
			var material:="wood" if step.item=="ECO_WOOD" else "stone" if step.item in ["ECO_STONE","ECO_RAW_METAL","ECO_RAW_STONE"] else ""
			if material!="":
				var best:="";var power:=0.0
				for id in a.human_equipment.wear:
					var tool:Dictionary=E.GOODS[id]
					if tool.get("work","")==material and float(tool.work_damage)>power:best=id;power=tool.work_damage
				if best!="" and a.human_equipment.slots.get("hand","")!=best:
					receipt(w,a,"equip:"+best,E.equip(w,a.human_equipment,best,who));return
			ok=collect(w,a,step.item)
		"fuel","craft":
			var station:String=step.item if step.kind=="fuel" else step.station
			var nearby:Dictionary=B.nearby(w,here,station) if station!="" else {}
			var needs_other:bool=station!="" and step.kind=="craft" and not E.heat_remaining(w,here,E.RECIPES[step.recipe],who)
			if station!="" and (nearby.is_empty() or needs_other):
				if facilities.has(station):
					var chosen:Dictionary=w.resources[facilities[station].uid]
					if not B.near(w,chosen,here):ok=approach_site(w,a,w.pos(chosen.cell))
			elif step.kind=="fuel":
				var r:Dictionary=B.nearby(w,here,station)
				if not r.is_empty() and not station_busy(w,a,r.id):
					if B.lit(w,r):ok=B.operate(w,a,r,here,"extinguish",who)
					else:ok=B.operate(w,a,r,here,"fuel",who)
					if ok:receipt(w,a,"fuel:"+station,true)
			elif E.can_work(w,a.human_equipment,a,step.recipe,false,who,here)=="" and E.heat_remaining(w,here,E.RECIPES[step.recipe],who):
				var r:Dictionary=E.RECIPES[step.recipe]
				var j={"recipe":step.recipe,"cell":a.cell.duplicate(),"started":w.minute,"due":w.minute+E.station_duration(w,here,r,who)}
				if station!="":
					var site:Dictionary=B.nearby(w,here,station)
					if station_busy(w,a,site.id):return
					j.station=site.id
					if station=="ECO_BUILD_FIRE" or r.get("hot",false):j.heat_until=site.building.fuel_until
				a.human_job=j;a.activity="observe";ok=true
				w.event("human_work_started",a.uid,{"recipe":step.recipe,"due":j.due})
	if not ok:
		receipt(w,a,"project:"+goal,false);mind.aim="";a.human_due=w.minute+60
static func local_settlements(w,ready_ids:Dictionary)->Dictionary:
	var assignments:Dictionary={}
	if ready_ids.is_empty():return assignments
	for g in w.tribes.values():
		if g.family!="human" or g.members.size()<2:continue
		var ids:Array=[]
		for uid in g.members:
			if not w.animals.has(uid):continue
			assignments[uid]={"goal":"","exclude":Settlement.PUBLIC}
			if ready_ids.has(uid) and Settlement.eligible(w,w.animals[uid]) and w.animals[uid].activity=="observe":ids.append(uid)
		if ids.is_empty():continue
		var job:=Settlement.plan(w,g,ids)
		if job.is_empty():continue
		var worker:Dictionary=w.animals[job.worker]
		assignments[job.worker]={"goal":job.goal,"exclude":[]}
		if not worker.human_job.is_empty():continue
		if job.has("progress") and Settlement.resume_native(w,worker,job):
			ready_ids.erase(job.worker)
			continue
		var step:=Brain.next_step(job.goal,1,E.counts(w,owner(worker)),stations(w,worker),E.RECIPES,E.GOODS,w.Entities.Buildings.TYPES,Settlement.offers(w,g,worker,ids))
		var donor:=Settlement.donate(w,g,worker,ids,step)
		if donor!="":
			for uid in [donor,job.worker]:
				w.animals[uid].human_due=w.minute+5
				ready_ids.erase(uid)
	return assignments
static func advance(w,ready_ids:Dictionary,pending_ids:Dictionary)->void:
	# Run only after the biological transaction releases its mutation lock.
	# Trainer IDs are an existing sparse index; no scan of every Pokemon.
	if w.biology_pending():return
	for uid in pending_ids:
		if ready_ids.has(uid):continue
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or a.get("human_job",{}).is_empty():continue
		var recipe:String=a.human_job.recipe
		a.human_job={};a.human_due=w.minute+5
		receipt(w,a,"craft:"+recipe,false)
	var assignments:=local_settlements(w,ready_ids)
	for uid in ready_ids:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not a.has("human_mind"):continue
		# Social, combat and archival phases can change admission after
		# reservation. Re-check actual state before mutating the ledger.
		var plan:Dictionary=assignments.get(uid,{})
		if a.activity=="observe" or not a.human_job.is_empty():execute(w,a,plan.get("goal",""),plan.get("exclude",[]))
