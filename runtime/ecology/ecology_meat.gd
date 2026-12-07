extends RefCounted
## One material family, source-UID-owned mass ledger. All amounts are integer grams.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const DATA={"CATERPIE":[0.60,120],"METAPOD":[0.25,145],"BUTTERFREE":[0.35,105],"PIDGEY":[0.55,160],"PIDGEOTTO":[0.55,160],"PIDGEOT":[0.55,160],"RATTATA":[0.65,180],"RATICATE":[0.65,180]}
const NAMES={"CATERPIE":"绿毛虫","METAPOD":"铁甲蛹","BUTTERFREE":"巴大蝶","PIDGEY":"波波","PIDGEOTTO":"比比鸟","PIDGEOT":"大比鸟","RATTATA":"小拉达","RATICATE":"拉达"}
const FRESH_MINUTES:=720
const LIFE_MINUTES:=2160
static func recipe(a:Dictionary)->Array:
	return Profiles.get_profile(a).get("meat",[])
static func yield_g(w,a:Dictionary)->int:
	var row:=recipe(a)
	if a.is_egg or row.size()!=2: return 0
	var depletion:float=clampf((snappedf(float(a.hunger),0.001)-75.0)/25.0,0,1)
	var condition:float=1.0-0.30*depletion
	var integrity:float=1.0-clampf(float(a.get("wound",0))/100.0,0,1)*0.65
	return maxi(0,floori(Profiles.Size.mass_kg(w,a)*1000.0*float(row[0])*condition*integrity))
static func location(a:Dictionary)->Dictionary:
	var u:Dictionary=a.get("underground",{})
	return {"cave":u.get("cave",""),"cell":u.get("cell",a.cell).duplicate(),"point":Motor.pack(Motor.point(a))}
static func density(a:Dictionary)->int:
	var row:=recipe(a)
	if row.size()!=2: return 0
	var deficiency:=clampf((snappedf(float(a.hunger),0.001)-75.0)/25.0,0,1)
	return maxi(1,roundi(float(row[1])*(1.0-0.2*deficiency)))
static func generate(w,a:Dictionary,cause:String="unknown",killer:String="")->void:
	if a.alive or a.has("meat") or a.is_egg or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a): return
	var amount:=yield_g(w,a)
	if amount<=0: return
	var loc:=location(a)
	loc.g=amount; loc.holder=""; loc.anchor=true
	a.meat={"species":a.species_id,"level":int(a.level),"created":w.minute,"initial_g":amount,"nutrition_per_kg":density(a),"source_weight_g":roundi(Profiles.Size.mass_kg(w,a)*1000.0),"cause":cause,"killer":killer,"eaten_g":0,"spoiled_g":0,"lots":[loc]}
	w.totals.meat_generated_g=int(w.totals.get("meat_generated_g",0))+amount
	w.event("meat_created",a.uid,{"amount_g":amount,"species":a.species_id,"nutrition_per_kg":a.meat.nutrition_per_kg,"cause":cause,"killer":killer,"cave":loc.cave,"cell":loc.cell})
static func freshness(w,m:Dictionary)->float:
	var age:float=maxf(0,float(w.minute)-float(m.created))
	return clampf(1.0-maxf(0,age-FRESH_MINUTES)/float(LIFE_MINUTES-FRESH_MINUTES),0,1)
static func lot_location(source:Dictionary,lot:Dictionary)->Dictionary:
	return location(source) if lot.anchor else lot
static func accessible(w,a:Dictionary,source:Dictionary,lot:Dictionary)->bool:
	if not a.alive or a.is_egg or a.hp<=0 or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not lot.holder.is_empty() or lot.g<=0 or freshness(w,source.meat)<=0: return false
	if lot.anchor and (source.has("corpse_height") or source.attached!=""): return false
	var loc:=lot_location(source,lot); var here:=location(a)
	if loc.cave!=here.cave: return false
	if here.cave!="": return w.pos(here.cell).distance_to(w.pos(loc.cell))<=1.0 and not a.underground.has("motion") and not a.underground.has("local_point")
	var point:=Motor.unpack(loc.point)
	var reach:=maxf(32.0,float(w.SpatialMotion.volume(a).x)+(float(w.SpatialMotion.volume(source).x) if lot.anchor else 6.0)+18.0)
	if Profiles.aquatic_resident(a):
		return w.Entities.liquid_at(w,w.pos(a.cell)) and w.Entities.liquid_at(w,w.pos(loc.cell)) and not a.has("rt_walk") and not a.has("rt_space") and Motor.point(a).distance_to(point)<=reach and w.Habitat.sight_clear(w,Motor.point3(w,a),Vector3(point.x,point.y,0.0))
	return w.Defense.grounded(a) and a.attached=="" and not a.has("rt_walk") and not a.has("rt_space") and Motor.point(a).distance_to(point)<=reach and w.Habitat.sight_clear(w,Motor.point3(w,a),Vector3(point.x,point.y,0.0))
static func edible(a:Dictionary,source:Dictionary)->bool:
	var diet:Variant=Profiles.get_profile(a).get("meat_diet","")
	if diet=="none": return false
	if a.species_id==source.species_id or Profiles.same_family(a,source): return false
	return diet in ["carnivore","omnivore","scavenger"] or Profiles.prey_for(a,source)
static func portion(w,a:Dictionary,source:Dictionary)->int:
	var density:float=float(source.meat.nutrition_per_kg)*freshness(w,source.meat)
	if density<=0: return 0
	var demand:=Profiles.Size.demand(a,Profiles.get_profile(a))
	return maxi(0,ceili(float(a.hunger)*demand*1000.0/density))
static func credit(w,a:Dictionary,source:Dictionary,grams:int)->void:
	if grams<=0: return
	var m:Dictionary=source.meat
	var effective:float=float(grams)*float(m.nutrition_per_kg)/1000.0*freshness(w,m)
	w.Waste.intake(w,a,"meat",float(grams)/100.0)
	m.eaten_g=int(m.eaten_g)+grams
	w.totals.meat_eaten_g=int(w.totals.get("meat_eaten_g",0))+grams
	a.hunger=maxf(0,float(a.hunger)-effective/Profiles.Size.demand(a,Profiles.get_profile(a)))
	a.activity="eat_meat"
	w.Experience.grant(w,a,int(m.level),effective*0.65,"nutrition:meat",true,{"source":source.uid,"grams":grams})
	var quality:=freshness(w,m)
	if quality<0.35 or float(source.get("infection_load",0))>=20:
		var before:float=a.get("infection_load",0.0)
		var risk:float=maxf(0.0,0.35-quality)*20.0+float(source.get("infection_load",0))*0.08
		a.infection_load=snappedf(minf(100.0,before+risk*float(grams)/1000.0/maxf(0.1,Profiles.Size.demand(a,Profiles.get_profile(a)))),0.001)
		if before<20.0 and a.infection_load>=20.0: w.event("infection_started",a.uid,{"load":a.infection_load,"source":source.uid})
	w.event("meat_eaten",a.uid,{"source":source.uid,"species":m.species,"amount_g":grams,"nutrition":effective,"cave":a.get("underground",{}).get("cave","")})
	# Compatibility receipt for existing hunt observers, not a second gram ledger.
	if source.get("predation_consumed",false) and Profiles.bird(a):
		w.totals.prey_consumed=int(w.totals.get("prey_consumed",0))+1
		w.event("prey_consumed",a.uid,{"prey":source.uid,"amount":grams,"unit":"g","material":"meat"})
static func eat_ground(w,a:Dictionary,source:Dictionary)->bool:
	if not w.animals.has(source.uid) or not is_same(w.animals[source.uid],source) or not source.has("meat") or not edible(a,source): return false
	for lot in source.meat.lots:
		if not accessible(w,a,source,lot): continue
		var grams:=mini(int(lot.g),portion(w,a,source))
		if grams<=0: return false
		lot.g=int(lot.g)-grams
		credit(w,a,source,grams)
		prune(source.meat)
		return true
	return false
static func take(w,a:Dictionary,source:Dictionary,child:Dictionary)->Dictionary:
	if not w.animals.has(source.uid) or not is_same(w.animals[source.uid],source) or not source.has("meat") or a.has("bird_carry") or a.has("meat_carry") or child.is_empty() or not edible(child,source) or not w.Birds.dependent(child) or a.uid not in child.parents: return {}
	for lot in source.meat.lots:
		if not accessible(w,a,source,lot): continue
		var grams:=mini(int(lot.g),mini(portion(w,child,source),floori(Profiles.Size.carry_capacity(w,a)*1000.0)))
		if grams<=0: return {}
		var loc:=location(a)
		loc.g=grams; loc.holder=a.uid; loc.anchor=false
		lot.g=int(lot.g)-grams
		source.meat.lots.append(loc); prune(source.meat)
		var pack:Dictionary={"kind":"prey","meat":true,"prey":source.uid,"amount":grams,"source_level":int(source.level),"child":child.uid,"holder":a.uid}
		a.bird_carry=pack
		w.event("meat_carried",a.uid,{"source":source.uid,"amount_g":grams,"child":child.uid})
		return pack
	return {}
static func release(w,pack:Dictionary,consumer:Dictionary={})->bool:
	var source:Dictionary=w.animals.get(pack.get("prey",""),{})
	var carrier:Dictionary=w.animals.get(pack.get("holder",""),{})
	if source.is_empty() or carrier.is_empty() or not source.has("meat"): return false
	var field:="bird_carry" if pack.get("kind")=="prey" else "meat_carry"
	if not is_same(carrier.get(field,{}),pack): return false
	if not consumer.is_empty() and (not w.animals.has(consumer.uid) or not is_same(w.animals[consumer.uid],consumer)): return false
	if not consumer.is_empty() and consumer.uid!=carrier.uid:
		if pack.get("child")!=consumer.uid or carrier.uid not in consumer.parents or carrier.attached=="" or carrier.attached!=consumer.attached or not w.resources.has(carrier.attached): return false
		var occupants:Array=w.resources[carrier.attached].occupants
		if carrier.uid not in occupants or consumer.uid not in occupants: return false
	for lot in source.meat.lots:
		if lot.holder!=carrier.uid or int(lot.g)!=int(pack.amount): continue
		var grams:=0
		if not consumer.is_empty() and consumer.alive and consumer.hp>0 and edible(consumer,source):
			grams=mini(int(lot.g),portion(w,consumer,source))
			credit(w,consumer,source,grams)
		lot.g=int(lot.g)-grams
		var loc:=location(carrier)
		lot.cell=loc.cell; lot.point=loc.point; lot.cave=loc.cave; lot.holder=""; lot.anchor=false
		carrier.erase(field)
		prune(source.meat)
		return true
	return false
static func prune(m:Dictionary)->void:
	for i in range(m.lots.size()-1,-1,-1):
		if int(m.lots[i].g)<=0: m.lots.remove_at(i)
static func decay(w)->void:
	for source in w.animals.values():
		if not source.has("meat") or freshness(w,source.meat)>0 or source.meat.lots.is_empty(): continue
		var m:Dictionary=source.meat
		for lot in m.lots:
			var grams:int=lot.g
			if lot.holder!="" and w.animals.has(lot.holder):
				var owner:Dictionary=w.animals[lot.holder]
				if owner.get("bird_carry",{}).get("meat",false): owner.erase("bird_carry")
				owner.erase("meat_carry")
			m.spoiled_g=int(m.spoiled_g)+grams
			w.totals.meat_spoiled_g=int(w.totals.get("meat_spoiled_g",0))+grams
			var loc:=lot_location(source,lot)
			if lot.holder!="" and w.animals.has(lot.holder): loc=location(w.animals[lot.holder])
			if w.environment_enabled and loc.cave=="":
				var soil:Dictionary=w.Entities.soil_at(w,w.pos(loc.cell))
				if not soil.is_empty():
					var fertility:int=mini(100-int(soil.fertility),floori(float(grams)/250.0))
					soil.fertility+=fertility
					w.totals.meat_fertility_added=int(w.totals.get("meat_fertility_added",0))+fertility
			w.event("meat_spoiled",source.uid,{"amount_g":grams})
		m.lots.clear()
static func forage(w,a:Dictionary)->bool:
	if (not Profiles.bird(a) and not Profiles.hunts(a) and Profiles.get_profile(a).get("meat_diet","") not in ["carnivore","omnivore","scavenger"]) or a.has("bird_carry") or a.has("meat_carry") or a.has("material_carry") or (a.attached!="" and not w.kanto_test_profile) or a.has("underground") or a.thirst>=70 or not Profiles.mobile(a): return false
	var aquatic:bool=Profiles.aquatic_resident(a)
	var collect:bool=Profiles.rodent(a) and a.hunger<(25 if w.kanto_test_profile else 35) and a.energy>=55 and a.get("burrow_home","")!="" and not a.has("cave_food") and w.Rodents.child_for(w,a).is_empty()
	if not collect and a.hunger<(25 if w.kanto_test_profile else 65 if Profiles.rodent(a) else 45): return false
	var nearest:Dictionary={}; var goal:=Vector2i(-1,-1); var best:=9 if w.kanto_test_profile else 5
	for source in w.animals.values():
		if not w.animals.has(source.uid) or not is_same(w.animals[source.uid],source) or not source.has("meat") or not edible(a,source) or freshness(w,source.meat)<=0: continue
		for lot in source.meat.lots:
			if lot.holder!="" or (lot.anchor and (source.has("corpse_height") or source.attached!="")): continue
			if accessible(w,a,source,lot): return not pickup(w,a,source).is_empty() if collect else eat_ground(w,a,source)
			var loc:=lot_location(source,lot)
			if loc.cave!="": continue
			var cell:Vector2i=w.pos(loc.cell)
			if aquatic and not w.Entities.liquid_at(w,cell): continue
			if w.distance(w.pos(a.cell),cell)>best+1: continue
			# Only local visible food; no omniscient global prey scan.
			if not w.Habitat.sight_clear(w,Motor.point3(w,a),Vector3(loc.point[0],loc.point[1],0)): continue
			for d in w.DIRS:
				var q:=cell+Vector2i(d)
				var n:int=w.distance(w.pos(a.cell),q)
				if n>=best or (aquatic and not w.Entities.liquid_at(w,q)) or (not aquatic and (not w.walkable(q) or not w.SpatialMotion.landing_clear(w,a,q))): continue
				var flying:=Profiles.flies(a)
				if not aquatic and w.pos(a.cell)!=q and w.route(w.pos(a.cell),q,flying,{} if flying else w.ground_blockers(a.uid)).is_empty(): continue
				best=n; goal=q; nearest=source
	if nearest.is_empty(): return false
	if aquatic:
		var here:Vector2i=w.pos(a.cell)
		if here==goal: return eat_ground(w,a,nearest)
		var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
		var path:Array=reach.path_from(reach.water_routes(w,here,w.ground_blockers(a.uid),16),here,goal)
		if not path.is_empty(): return Motor.queue_ground(w,a,path[0],"swim")
		return false
	var before:=Motor.point3(w,a)
	var reached:bool=w.approach(a,{"id":"","goal":goal},"fly" if Profiles.flies(a) else "crawl")
	if reached:
		return not pickup(w,a,nearest).is_empty() if collect else eat_ground(w,a,nearest)
	return a.has("rt_space") or a.has("rt_walk") or Motor.point3(w,a).distance_to(before)>0.001
static func pickup(w,a:Dictionary,source:Dictionary)->Dictionary:
	if not w.animals.has(source.uid) or not is_same(w.animals[source.uid],source) or not source.has("meat") or not edible(a,source) or a.has("meat_carry") or a.has("bird_carry") or a.has("cave_food") or a.has("material_carry"): return {}
	for lot in source.meat.lots:
		if not accessible(w,a,source,lot): continue
		var grams:=mini(int(lot.g),floori(Profiles.Size.carry_capacity(w,a)*1000.0))
		if grams<=0: return {}
		var loc:=location(a)
		loc.g=grams; loc.holder=a.uid; loc.anchor=false
		lot.g=int(lot.g)-grams
		source.meat.lots.append(loc); prune(source.meat)
		var pack:Dictionary={"kind":"meat","meat":true,"prey":source.uid,"amount":grams,"holder":a.uid}
		a.meat_carry=pack; a.activity="leaf_pick"
		w.event("meat_carried",a.uid,{"source":source.uid,"amount_g":grams})
		return pack
	return {}
static func deposit(w,a:Dictionary)->bool:
	if not a.has("meat_carry") or not a.has("underground") or a.underground.has("motion") or a.underground.has("local_point"): return false
	var c:Dictionary=w.caves[a.underground.cave]
	if w.Caves.tile(c,w.pos(a.underground.cell)).get("room")!="storage": return false
	var pack:Dictionary=a.meat_carry
	var grams:int=pack.amount; var source:String=pack.prey
	if not release(w,pack): return false
	w.event("meat_stored",a.uid,{"source":source,"amount_g":grams,"cave":c.id})
	a.activity="nest_deposit"
	return true
static func forage_cave(w,a:Dictionary,c:Dictionary)->bool:
	if not a.has("underground") or a.hunger<(25 if w.kanto_test_profile else 38) or a.thirst>=48: return false
	var here:Vector2i=w.pos(a.underground.cell); var best:Array=[]; var goal:=Vector2i(-1,-1)
	for source in w.animals.values():
		if not w.animals.has(source.uid) or not is_same(w.animals[source.uid],source) or not source.has("meat") or not edible(a,source) or freshness(w,source.meat)<=0: continue
		for lot in source.meat.lots:
			if lot.holder!="": continue
			var loc:=lot_location(source,lot)
			if loc.cave!=c.id: continue
			if accessible(w,a,source,lot): return eat_ground(w,a,source)
			for d in w.Caves.DIRS:
				var q:Vector2i=w.pos(loc.cell)+Vector2i(d)
				var route:Array=w.Caves.path(c,here,q,w.Caves.required_width(a),w.Caves.blocked(w,c.id,a.uid))
				if not route.is_empty() and (best.is_empty() or route.size()<best.size()): best=route; goal=q
	if best.is_empty(): return false
	return w.Caves.request_move(w,a,goal)
static func description(w,source:Dictionary,lot:Dictionary)->String:
	var m:Dictionary=source.meat
	var quality:=freshness(w,m)
	var cause:String={"predation":"猎食","battle":"战斗","dehydration":"脱水","starvation":"饥饿","infection":"感染","bleeding":"失血","age":"衰老","unknown":"未记录"}.get(m.cause,m.cause)
	return "%s肉 · %.3f kg · 营养%d/kg · 有效总营养%.1f · 新鲜度%d%%\n来源 %s Lv.%d · 原体重%.3f kg · %s"%[NAMES.get(m.species,m.species),float(lot.g)/1000.0,int(m.nutrition_per_kg),float(lot.g)*float(m.nutrition_per_kg)*quality/1000.0,roundi(quality*100),source.uid,int(m.level),float(m.source_weight_g)/1000.0,cause]
static func valid(w,actors:Dictionary,totals:Dictionary,caves:Dictionary,now:int,history:Dictionary={})->bool:
	var made:=0; var eaten:=0; var spoiled:=0; var holders:Dictionary={}
	for a in actors.values():
		if a.has("meat_carry") and not a.meat_carry is Dictionary: return false
		if a.has("bird_carry") and not a.bird_carry is Dictionary: return false
	for a in actors.values():
		if not a.has("meat"): continue
		var m:Variant=a.meat
		if a.alive or a.is_egg or not m is Dictionary or not m.get("lots") is Array or m.get("species")!=a.species_id or m.get("level")!=a.level or m.get("created")!=a.get("death_minute"): return false
		for k in ["created","initial_g","nutrition_per_kg","eaten_g","spoiled_g"]:
			if not w.Combat.integral(m.get(k)) or m[k]<0: return false
		var row:=recipe(a)
		if row.size()!=2 or m.nutrition_per_kg!=density(a) or m.get("source_weight_g")!=roundi(Profiles.Size.mass_kg(w,a)*1000.0) or not m.get("cause") is String or not m.get("killer") is String or (m.killer!="" and not actors.has(m.killer) and not history.has(m.killer)) or m.initial_g!=yield_g(w,a) or m.initial_g<=0 or m.created>now: return false
		var left:=0
		var anchors:=0
		for lot in m.lots:
			if not lot is Dictionary or not w.Combat.integral(lot.get("g")) or lot.g<=0 or not lot.get("holder") is String or not lot.get("anchor") is bool or not lot.get("cave") is String: return false
			if not lot.get("cell") is Array or lot.cell.size()!=2 or not lot.cell.all(func(v):return w.Combat.integral(v)): return false
			if not lot.get("point") is Array or lot.point.size()!=2 or not lot.point.all(func(v):return (v is int or v is float) and is_finite(float(v))): return false
			if lot.anchor:
				anchors+=1
				if anchors>1 or lot.holder!="": return false
			var point:=Motor.unpack(lot.point)
			if Vector2(w.pos(lot.cell)*32).distance_to(point)>23.0: return false
			if lot.cave=="":
				if not w.inside(w.pos(lot.cell)): return false
			elif not caves.has(lot.cave) or not w.Caves.inside(caves[lot.cave],w.pos(lot.cell)) or w.Caves.tile(caves[lot.cave],w.pos(lot.cell)).is_empty(): return false
			if lot.holder!="":
				if lot.anchor or holders.has(lot.holder) or not actors.has(lot.holder): return false
				var carrier:Dictionary=actors[lot.holder]; var pack:Dictionary=carrier.get("meat_carry",carrier.get("bird_carry",{}))
				if not carrier.alive or (carrier.has("meat_carry") and (carrier.has("bird_carry") or carrier.has("cave_food") or pack.get("kind")!="meat" or not edible(carrier,a))) or pack.get("meat")!=true or pack.get("prey")!=a.uid or pack.get("holder")!=carrier.uid or pack.get("amount")!=lot.g: return false
				holders[lot.holder]=true
			left+=int(lot.g)
		if left+int(m.eaten_g)+int(m.spoiled_g)!=int(m.initial_g): return false
		made+=int(m.initial_g); eaten+=int(m.eaten_g); spoiled+=int(m.spoiled_g)
	for a in actors.values():
		if (a.has("meat_carry") or a.get("bird_carry",{}).get("meat",false)) and not holders.has(a.uid): return false
	return totals.get("meat_generated_g",0)==made and totals.get("meat_eaten_g",0)==eaten and totals.get("meat_spoiled_g",0)==spoiled
