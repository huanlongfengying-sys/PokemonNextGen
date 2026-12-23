extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
## Shared special nutrition, not a second resource inventory.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const KINDS=["charge","gas","life_energy","root_light","fruit","mineral"]
const MINERAL_NUTRITION:=80.0
const MineralCatalog=preload("res://runtime/ecology/ecology_mineral_catalog.gd")
# Fictional Pokemon lithotrophy; these are gameplay nutrition values,
# not claims about real animals metabolizing stone.
const MINERALS={"limestone":{"nutrition":65.0,"hardness":3.0},"basalt":{"nutrition":80.0,"hardness":6.0},"quartz":{"nutrition":90.0,"hardness":7.0},"iron_ore":{"nutrition":110.0,"hardness":5.5},"clay":{"nutrition":45.0,"hardness":2.0}}
## Common intake policy and authoritative finite-stock transaction.
## Contact/route and time budget are proved by the calling execution tier.
static func ordinary_value(a:Dictionary,kind:String,p:Dictionary={})->float:
	if p.is_empty():p=Profiles.get_profile(a)
	match kind:
		"grass":return Profiles.grass_nutrition(a,p)
		"tree":return 3.0 if p.diet=="tree" and not Profiles.aquatic_resident(a,p) else 0.0
		"seed","flower":return 8.0 if (p.diet==kind or kind=="seed" and p.get("edible_seed",false)) and not Profiles.aquatic_resident(a,p) else 0.0
		"fruit":return 10.0 if p.diet=="seed" else 16.0
		"aquatic":return 4.0
	return 0.0
static func ordinary_debit(w,a:Dictionary,r:Dictionary,kind:String,limit:int=2147483647)->int:
	var p:=Profiles.get_profile(a)
	var value:=ordinary_value(a,kind,p)
	if kind=="aquatic" and r.get("kind","")=="aquatic":
		if not w.Entities.More.water_food_compatible(w,a,r):return 0
		value=w.Entities.More.water_food_value(w.Entities.More.water_food_kind(w,r))
	if value<=0.0 or not a.alive or a.is_egg or a.hp<=0 or a.hunger<=0.0 or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not w.resources.has(r.id) or not is_same(w.resources[r.id],r):return 0
	var e:Dictionary=r.get("environment",{})
	if float(e.get("health",100))<(15.0 if kind=="grass" else 0.000001):return 0
	if kind=="fruit":
		if r.kind not in ["tree","shrub"] or w.Entities.Berries.is_plant(r):return 0
	elif r.kind!=kind:return 0
	var stock:int=e.get("products",{}).get("fruit",0) if kind=="fruit" else r.stock
	var n:=mini(limit,mini(stock,Profiles.Size.food_meal(a,value,p)))
	if n<=0:return 0
	if kind=="seed":
		r.stock-=n;w.Birds.eat_seed(w,a,n)
		return n
	var before:float=a.hunger
	var xp:String="leaf" if kind in ["tree","grass","aquatic"] else "nectar" if kind=="flower" else "seed"
	if kind=="fruit":
		e.products.fruit-=n;e.products.seed=mini(12,int(e.products.seed)+n)
		w.totals.fruit_eaten=int(w.totals.get("fruit_eaten",0))+n
	else:
		r.stock-=n
		if kind=="aquatic":w.Entities.More.log_flow(w,"aquatic","used",n)
		else:
			var counter:String={"tree":"leaf_eaten","grass":"grass_eaten","seed":"seed_eaten","flower":"nectar_eaten"}[kind]
			w.totals[counter]=int(w.totals.get(counter,0))+n
			var field:String="leaf_eaten" if kind=="grass" else counter
			a[field]=int(a.get(field,0))+n
			if kind in ["tree","grass"]:a.reserve=minf(100.0,float(a.reserve)+Profiles.Size.satiation(a,n,1.0,p))
			if kind=="grass" and not e.is_empty():e.health=maxf(0.0,float(e.health)-1.0)
	a.hunger=maxf(0.0,before-Profiles.Size.food_satiation(a,n,value,p))
	a.activity="eat_leaf" if xp=="leaf" else "nectar" if xp=="nectar" else "eat_seed"
	if kind=="fruit":w.Birds.credit_fruit(a,before)
	if kind=="flower" and p.get("pollinates",false):
		if a.pollination_pollen and a.last_flower!=r.id:
			r.pollinated+=1;w.totals.pollinations+=1;w.event("pollinate",a.uid,{"flower":r.id,"from":a.last_flower})
		a.pollination_pollen=true;a.last_flower=r.id
	w.Experience.nutrition(w,a,xp,float(n)/Profiles.Size.demand(a,p),0,before-a.hunger)
	return n
## One medium rule for native movement, dormant cohorts and migration.
## A submerged resident in its supported habitat can osmoregulate; an
## ordinary land creature (including a surface swimmer) cannot drink sea water.
static func water_compatible(w,a:Dictionary,r:Dictionary)->bool:
	if r.get("kind")!="water":return false
	if r.get("environment",{}).get("water_medium","fresh")=="fresh":return true
	if r.environment.water_medium!="marine" or not Profiles.aquatic_resident(a):return false
	var here:Vector2i=w.pos(a.cell)
	return w.Entities.liquid_at(w,here) and w.Entities.Basins.id_at(w,here)==r.id and w.Entities.Basins.supports(w,a,here)
static func water_debit(w,a:Dictionary,r:Dictionary)->int:
	if not water_compatible(w,a,r) or not a.alive or a.is_egg or a.hp<=0 or a.thirst<=0.0 or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not w.resources.has(r.id) or not is_same(w.resources[r.id],r):return 0
	var p:=Profiles.get_profile(a);var n:=mini(int(r.stock),Profiles.Size.meal(a,5,p))
	if n<=0:return 0
	r.stock-=n
	water_intake(w,a,n)
	return n
static func water_intake(w,a:Dictionary,n:int)->void:
	if n<=0:return
	var p:=Profiles.get_profile(a)
	w.totals.water_drunk=int(w.totals.get("water_drunk",0))+n
	a.thirst=maxf(0.0,float(a.thirst)-Profiles.Size.satiation(a,n,12.0,p));a.activity="drink"
	w.Experience.nutrition(w,a,"water",float(n)/Profiles.Size.demand(a,p))
static func mineral_type(source:String,cave:String="",kind:String="ore")->String:
	return MineralCatalog.type_of(source,cave,kind)
static func mineral_preference(a:Dictionary,kind:String)->float:
	if a.species_id=="ONIX":return 1.25 if kind in ["basalt","iron_ore"] else 0.85 if kind=="clay" else 1.0
	return 1.2 if kind in ["limestone","quartz"] else 1.0
static func mineral_eaten(w,a:Dictionary,n:int,source:String,cave:String="",kind:String="ore")->bool:
	if n<=0:return false
	var before:float=a.hunger
	var mineral:=mineral_type(source,cave,kind);var value:float=MINERALS[mineral].nutrition
	a.hunger=maxf(0.0,before-Profiles.Size.food_satiation(a,n,value,Profiles.get_profile(a)))
	a.special_food_minute=w.minute;a.activity="eat_seed"
	w.event("eat_seed",a.uid,{"resource":source,"source_kind":"mineral","cave":cave,"amount":n,"mineral":mineral,"nutrition":n*value,"hunger_before":before,"hunger_after":a.hunger})
	w.totals.mineral_eaten=int(w.totals.get("mineral_eaten",0))+n
	return true
static func mineral_surface_debit(w,a:Dictionary,r:Dictionary)->int:
	if not intake_actor(w,a,["mineral"]) or a.hunger<=0 or r.get("kind") not in ["ore","rock"] or not w.resources.has(r.id) or not is_same(w.resources[r.id],r) or r.environment.last_work==w.minute:return 0
	var mineral:=mineral_type(r.id,"",r.kind)
	var n:=mini(w.Materials.source_stock(w,r,"stone"),Profiles.Size.food_meal(a,float(MINERALS[mineral].nutrition),Profiles.get_profile(a)))
	var cost:float=0.5+float(MINERALS[mineral].hardness)*0.2
	if n<=0 or a.energy<10+cost:return 0
	if r.kind=="ore":
		if not w.Entities.More.material_debit(w,a,r,"stone",n):return 0
	else:
		r.environment.products.stone-=n;r.environment.last_work=w.minute
	Profiles.Size.pay_energy(a,float(a.energy)-cost)
	mineral_eaten(w,a,n,r.id,"",r.kind)
	return n
static func mineral_cave_debit(w,a:Dictionary,c:Dictionary,k:String)->int:
	if not intake_actor(w,a,["mineral"]) or a.hunger<=0 or a.get("underground",{}).get("cave","")!=c.id or not w.caves.has(c.id) or not is_same(w.caves[c.id],c):return 0
	var t:Dictionary=c.tiles.get(k,{})
	var mineral:=mineral_type(k,c.id)
	var n:=mini(int(t.get("mineral",0)),Profiles.Size.food_meal(a,float(MINERALS[mineral].nutrition),Profiles.get_profile(a)))
	if n<=0:return 0
	t.mineral-=n;c.mineral_consumed=int(c.get("mineral_consumed",0))+n
	mineral_eaten(w,a,n,k,c.id)
	return n
static func mineral(w,a:Dictionary)->bool:
	var here:Vector2i=w.pos(a.cell);var options:Array=[]
	var radius:=24 if a.hunger>=65 else 12
	# Actual mineral-body remains are finite and remain attached to their
	# original source UID rather than spawning a second resource entity.
	var scraps:Array=[]
	for b in w.animals.values():
		if w.Meat.material_stock(b)<=0 or b.body_remains.kind not in ["metal","stone"] or b.has("underground") or b.has("corpse_height") or b.attached!="":continue
		var d:int=w.distance(here,w.pos(b.cell))
		if d<=radius:scraps.append({"uid":b.uid,"distance":d})
	scraps.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.uid<y.uid)
	for row in scraps.slice(0,4):
		var b:Dictionary=w.animals[row.uid]
		if row.distance<=1 and w.Habitat.sight_clear(w,Vector3(w.Motor.point(a).x,w.Motor.point(a).y,8),Vector3(w.Motor.point(b).x,w.Motor.point(b).y,8)):
			var kind:="iron_ore" if b.body_remains.kind=="metal" else "basalt"
			var n:=mini(w.Meat.material_stock(b),Profiles.Size.food_meal(a,float(MINERALS[kind].nutrition),Profiles.get_profile(a)))
			if a.energy>=12 and w.Meat.material_debit(w,a,b,n):Profiles.Size.pay_energy(a,float(a.energy)-1.5);return true
		elif approach_source(w,a,w.pos(b.cell)):return true
	for kind in ["ore","rock"]:
		for id in w.indexed_resource_ids(kind,here,radius):
			var r:Dictionary=w.resources[id]
			var stock:int=w.Materials.source_stock(w,r,"stone")
			if stock<=0 or r.environment.last_work==w.minute:continue
			var d:int=w.distance(here,w.pos(r.cell))
			if d>radius:continue
			var mineral:=mineral_type(id,"",kind)
			options.append({"id":id,"score":minf(a.hunger,Profiles.Size.food_satiation(a,stock,float(MINERALS[mineral].nutrition),Profiles.get_profile(a)))*mineral_preference(a,mineral)/(1.0+d)})
	options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
	for row in options.slice(0,6):
		var r:Dictionary=w.resources[row.id]
		if w.Entities.reachable(w,a,r) and w.Motor.point(a).distance_to(Vector2(here)*32.0)<0.01 and mineral_surface_debit(w,a,r)>0:return true
		if approach_source(w,a,w.pos(r.cell)):return true
	return false
static func supports(a:Dictionary)->bool:
	return Profiles.get_profile(a).get("diet","") in KINDS
static func ready(w,a:Dictionary)->bool:
	return w.expanded_formal_kanto and w.environment_enabled and a.alive and not a.is_egg and a.hp>0 and w.animals.has(a.uid) and is_same(w.animals[a.uid],a) and w.duel_of(a.uid)=="" and not a.has("underground") and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and a.attached=="" and not Profiles.airborne(a)
static func settle(w,a:Dictionary,kind:String,amount:int,source:Vector2i,extra:Dictionary={}) -> bool:
	if amount<=0: return false
	a.special_food_minute=w.minute
	var old:float=a.hunger
	a.hunger=maxf(0.0,old-Profiles.Size.food_satiation(a,amount,8.0,Profiles.get_profile(a)))
	a.activity="absorb_"+kind
	var data:Dictionary={"cell":w.xy(source),"amount":amount,"hunger_before":old,"hunger_after":a.hunger,"contact":w.Motor.pack(Vector2(source)*32+Vector2(16,16))}
	data.merge(extra,true)
	w.event(a.activity,a.uid,data)
	var element:String={"charge":"ELECTRIC","gas":"POISON","life_energy":"GHOST","root_light":"GRASS","fruit":"GRASS"}.get(kind,"")
	if element!="":w.Realtime.Program.Energy.environment(w,a,element,amount)
	return true
static func nearby(w,a:Dictionary,source:Vector2i)->bool:
	return w.distance(w.pos(a.cell),source)<=1 and w.Motor.point(a).distance_to(Vector2(source)*32)<=48.0
## Shared stock transactions. Executors prove reach and elapsed time.
static func intake_actor(w,a:Dictionary,diets:Array)->bool:
	return a.alive and not a.is_egg and a.hp>0 and w.animals.has(a.uid) and is_same(w.animals[a.uid],a) and Profiles.get_profile(a).diet in diets
static func ambient_debit(w,a:Dictionary,node:String)->int:
	if not intake_actor(w,a,["charge","gas"]) or a.hunger<=0:return 0
	var kind:String=Profiles.get_profile(a).diet
	var channel:="charge" if kind=="charge" else "solute"
	var n:=mini(int(w.AmbientTransport.node_amount(w,node,channel)/8),Profiles.Size.food_meal(a,8.0,Profiles.get_profile(a)))
	if n<=0:return 0
	w.AmbientTransport.add_node(w,node,channel,-n*8)
	var key:="ambient_"+channel+"_sink"
	w.totals[key]=int(w.totals.get(key,0))+n*8
	if w.ambient_energy.is_empty():w.ambient_minute=-1
	settle(w,a,kind,n,w.AmbientTransport.point(node),{"channel":channel,"units":n*8,"node":node})
	return n
static func residue_debit(w,a:Dictionary,source:Vector2i)->int:
	if not intake_actor(w,a,["gas","waste"]) or a.hunger<=0:return 0
	var ground:Dictionary=w.soil.get(w.key(source),{})
	var n:=mini(int(ground.get("waste_units",0))/1000,Profiles.Size.food_meal(a,8.0,Profiles.get_profile(a)))
	if n<=0:return 0
	ground.waste_units-=n*1000
	if ground.waste_units==0:ground.erase("waste_units")
	w.totals.residue_ingested=int(w.totals.get("residue_ingested",0))+n*1000
	if Profiles.get_profile(a).diet=="gas":
		settle(w,a,"gas",n,source,{"residue_units":n*1000})
	else:
		a.hunger=maxf(0.0,float(a.hunger)-Profiles.Size.food_satiation(a,n,8.0,Profiles.get_profile(a)))
		a.activity="eat_waste";a.special_food_minute=w.minute
		w.event("waste_eaten",a.uid,{"cell":w.xy(source),"units":n*1000,"contact":w.Motor.pack(Vector2(source)*32+Vector2(16,16))})
	return n
static func life_debit(w,a:Dictionary,b:Dictionary)->int:
	if not intake_actor(w,a,["life_energy"]) or a.hunger<=0 or b.is_empty():return 0
	if b.uid==a.uid or not b.alive or b.is_egg or b.hp<=0 or not w.animals.has(b.uid) or not is_same(w.animals[b.uid],b) or b.activity!="sleep" or b.energy<25 or b.attached!="" or b.has("underground") or b.has("rt_walk") or b.has("rt_space") or b.has("rt_air") or w.duel_of(b.uid)!="" or Profiles.get_profile(b).diet=="life_energy":return 0
	var n:=mini(8,floori(float(b.energy)-20))
	Profiles.Size.pay_energy(b,float(b.energy)-n)
	b.activity="wake"
	w.event("life_energy_drained",b.uid,{"source":a.uid,"units":n,"cell":b.cell.duplicate()})
	settle(w,a,"life_energy",n,w.pos(b.cell),{"prey":b.uid,"units":n})
	return n
static func root_debit(w,a:Dictionary,windows:int)->int:
	if windows<=0 or not intake_actor(w,a,["root_light"]):return 0
	var here:Vector2i=w.pos(a.cell)
	if w.resources.get(w.resource_at(here),{}).get("kind","")=="tree":return 0
	var ground:Dictionary=w.Entities.soil_at(w,here)
	var n:=mini(windows,mini(int(ground.get("fertility",0)),int(ground.get("moisture",0))))
	if n<=0:return 0
	ground.fertility-=n;ground.moisture-=n
	w.totals.root_nutrients=int(w.totals.get("root_nutrients",0))+n
	w.totals.root_moisture=int(w.totals.get("root_moisture",0))+n
	a.thirst=maxf(0.0,float(a.thirst)-12.0*n)
	settle(w,a,"root_light",2*n,here,{"nutrient":n,"moisture":n})
	return n
static func approach_source(w,a:Dictionary,source:Vector2i,resource:String="",query:Dictionary={})->bool:
	if not Profiles.mobile(a): return false
	var here:Vector2i=w.pos(a.cell)
	var options:Array=[source]
	for d in w.DIRS: options.append(source+d)
	options.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	for q in options:
		if Profiles.aquatic_resident(a):
			if q!=here and w.Entities.liquid_at(w,q) and w.Entities.Basins.supports(w,a,q) and w.FoodSearch.navigate_to(w,a,q,resource):return true
			continue
		if q==here or not w.walkable(q) or w.FoodSearch.rejected(w,a,"",q): continue
		if w.expanded_formal_kanto:
			if not w.SpatialMotion.landing_clear(w,a,q):continue
			if w.FoodSearch.navigate_to(w,a,q,resource,query):return true
		else:
			if w.route(here,q,false,w.ground_blockers(a.uid)).is_empty():continue
			w.approach(a,{"id":"","goal":q},"crawl")
			if a.has("rt_walk") or a.has("rt_space"):return true
	return false
static func ambient(w,a:Dictionary,kind:String)->bool:
	var channel:="charge" if kind=="charge" else "solute"
	var here:Vector2i=w.pos(a.cell)
	var choices:Array=[]
	# Address the authoritative sparse field by nearby cells. Per feeder work
	# stays bounded even when the formal world has many distant deposits.
	var radius:int=20 if a.hunger>=65 else 12
	for dy in range(-radius,radius+1):
		for dx in range(-radius+absi(dy),radius+1-absi(dy)):
			var d:int=absi(dx)+absi(dy)
			var q:Vector2i=here+Vector2i(dx,dy)
			if not w.inside(q): continue
			var k:String=w.AmbientTransport.air_key(w,q) if kind=="gas" else w.key(q)
			var stock:int=w.AmbientTransport.node_amount(w,k,channel)
			if stock<8:continue
			var value:float=Profiles.Size.food_satiation(a,float(stock/8),8.0,Profiles.get_profile(a))/(1.0+float(d)*0.12)
			choices.append({"node":k,"score":value,"distance":d})
	choices.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.node<y.node)
	for choice in choices.slice(0,8):
		var best:String=choice.node
		var source:Vector2i=w.AmbientTransport.point(best)
		if not nearby(w,a,source):
			if approach_source(w,a,source):return true
			continue
		if ambient_debit(w,a,best)>0:return true
	return gas_source(w,a) if kind=="gas" else false
static func gas_source(w,a:Dictionary)->bool:
	# Capture fumes directly from decomposing waste. Finite residue is
	# consumed by conversion, never duplicated as ambient matter.
	var here:Vector2i=w.pos(a.cell)
	var choices:Array=[];var radius:int=20 if a.hunger>=65 else 8
	for y in range(maxi(0,here.y-radius),mini(w.map_height,here.y+radius+1)):
		for x in range(maxi(0,here.x-radius),mini(w.map_width,here.x+radius+1)):
			var q:=Vector2i(x,y);var d:int=w.distance(here,q);var stock:int=w.soil.get(w.key(q),{}).get("waste_units",0)
			if d<=radius and stock>=1000:choices.append({"p":q,"score":float(stock/1000)/(1.0+float(d)*0.15)})
	choices.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else w.key(x.p)<w.key(y.p))
	for choice in choices.slice(0,8):
		var best:Vector2i=choice.p
		if not nearby(w,a,best):
			if approach_source(w,a,best):return true
			continue
		if residue_debit(w,a,best)>0:return true
	return false
static func ghost(w,a:Dictionary)->bool:
	var here:Vector2i=w.pos(a.cell)
	var best:Dictionary={}; var distance:=999
	for prey in w.animals.values():
		if prey.uid==a.uid or not prey.alive or prey.is_egg or prey.hp<=0 or not w.visible_body(prey) or prey.activity!="sleep" or prey.energy<25 or prey.attached!="" or prey.has("rt_air") or prey.has("rt_space") or prey.has("rt_walk") or w.duel_of(prey.uid)!="" or Profiles.get_profile(prey).get("diet","")=="life_energy": continue
		var d:int=w.distance(here,w.pos(prey.cell))
		if d<=8 and d<distance and not w.Defense.concealed(w,prey) and w.Habitat.sight_clear(w,w.Motor.point3(w,a)+Vector3(0,0,8),w.Motor.point3(w,prey)+Vector3(0,0,8)): best=prey; distance=d
	if best.is_empty(): return false
	var source:Vector2i=w.pos(best.cell)
	if not nearby(w,a,source): return approach_source(w,a,source)
	# Transfer an actual finite physiological energy reserve from sleeping prey.
	# It is nonlethal and wakes the victim; no imaginary battle damage.
	return life_debit(w,a,best)>0
static func root_light(w,a:Dictionary)->bool:
	# Stationary seed cluster: daylight supplies energy; existing finite
	# root-zone moisture and mineral fertility pay for assimilation.
	if Climate.light(w)<0.12 or w.minute%15!=0: return false
	return root_debit(w,a,1)>0
static func fruit(w,a:Dictionary,alternative:Dictionary={})->bool:
	if w.Entities.Berries.forage(w,a):return true
	return ordinary_fruit(w,a,alternative,24 if a.hunger>=70 else 12)
static func ordinary_fruit(w,a:Dictionary,alternative:Dictionary={},radius:int=12,contact_only:bool=false,query:Dictionary={})->bool:
	if not ready(w,a) or a.hunger<20 or int(a.get("special_food_minute",-1))==w.minute:return false
	var here:Vector2i=w.pos(a.cell);var options:Array=[]
	var profile:Dictionary=Profiles.get_profile(a)
	var rejects:Dictionary=w.FoodSearch.rejection_index(w,a)
	var per:float=ordinary_value(a,"fruit")
	var best_seed:float=-1.0
	if not alternative.is_empty() and w.resources.has(alternative.id):
		var r:Dictionary=w.resources[alternative.id]
		best_seed=minf(40.0,Profiles.Size.food_satiation(a,float(r.stock),8.0,profile))/(1.0+float(alternative.get("distance",0)))
	for kind in ["shrub","tree"]:
		for id in w.indexed_resource_ids(kind,here,radius):
			var r:Dictionary=w.resources[id]
			var e:Dictionary=r.get("environment",{})
			if w.Entities.Berries.is_plant(r):continue
			if int(e.get("products",{}).get("fruit",0))<=0 or e.get("last_work",-1)==w.minute or e.get("health",0)<=0:continue
			var q:Vector2i=w.pos(r.cell)
			var d:int=w.distance(here,q)
			if d>radius:continue
			if contact_only and not nearby(w,a,q):continue
			if w.FoodSearch.indexed_rejected(rejects,id,q):continue
			var value:float=minf(40.0,Profiles.Size.food_satiation(a,float(e.products.fruit),per,profile))/(1.0+float(d))
			if value<=best_seed:continue
			options.append({"id":id,"score":value,"distance":d})
	if Profiles.aquatic_resident(a) and not contact_only:options=w.FoodSearch.rank_shore_fruit(w,a,options)
	options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
	for opt in options.slice(0,6):
		var best:Dictionary=w.resources[opt.id]
		var source:Vector2i=w.pos(best.cell)
		if not nearby(w,a,source):
			if opt.has("shore_goals"):
				for q in opt.shore_goals:
					if q!=here and w.FoodSearch.navigate_to(w,a,q):return true
				continue
			if approach_source(w,a,source,"",query):return true
			continue
		if profile.diet=="seed":
			if w.Entities.reachable(w,a,best) and w.Entities.work(w,a,best,"fruit"):return true
			if approach_source(w,a,source,"",query):return true
			continue
		var e:Dictionary=best.environment
		var old:float=a.hunger
		var amount:=ordinary_debit(w,a,best,"fruit")
		if amount<=0:continue
		e.last_work=w.minute;a.special_food_minute=w.minute;a.activity="absorb_fruit"
		w.event("absorb_fruit",a.uid,{"cell":w.xy(source),"amount":2*amount,"hunger_before":old,"hunger_after":a.hunger,"contact":w.Motor.pack(Vector2(source)*32+Vector2(16,16)),"resource":best.id,"fruit":amount,"variant":int(e.get("variant",0))})
		w.Realtime.Program.Energy.environment(w,a,"GRASS",2*amount)
		return true
	return false
static func forage(w,a:Dictionary)->bool:
	if not ready(w,a) or not supports(a) or int(a.get("special_food_minute",-1))>=w.minute or (a.hunger<15 and (Profiles.get_profile(a).diet!="root_light" or a.thirst<20)): return false
	match str(Profiles.get_profile(a).diet):
		"charge": return ambient(w,a,"charge")
		"gas": return ambient(w,a,"gas")
		"life_energy": return ghost(w,a)
		"root_light": return root_light(w,a)
		"fruit": return fruit(w,a)
		"mineral": return mineral(w,a)
	return false
