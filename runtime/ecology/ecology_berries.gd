extends RefCounted
## One plant stock (environment.products.fruit), one physical loose
## resource stock, and the existing trainer bag. No parallel inventory.
## Growth follows ORAS stage/yield data, adapted to the shared
## hourly ecology clock and finite soil. Nutrition is explicitly fictional.
const PATH="res://runtime/ecology/data/berry_catalog.json"
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const STACK:=32
static var catalog:Dictionary={}
static var natures:Dictionary={}
static var medicinal_seeds:Dictionary={}
static var mutex:=Mutex.new()
static var images:Dictionary={}
static var textures:Dictionary={}
static func rows()->Dictionary:
	mutex.lock()
	if catalog.is_empty():
		var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if data is Dictionary:
			catalog=data.get("rows",{});catalog.merge(data.get("apricorns",{}));natures=data.get("natures",{})
			var crops:Dictionary=data.get("medicinal_crops",{})
			catalog.merge(crops);catalog.merge(data.get("medicinal_residue",{}))
			# Ordinary finite seed stock is already edible in the ecology.
			# Register its portable form with the same native food owner,
			# not as a new crop or a replenished berry entity.
			catalog.ECO_WILD_SEED={"item":{"id":"ECO_WILD_SEED","real_name":"野生食用种子","real_description":"从有限的地表种子采集的食物。","pocket":6,"price":4,"sell_price":2,"flags":[],"consumable":true,"field_use":0,"battle_use":0},"forage_only":true,"wild_food":true,"nutrition":8.0,"hydration":0.0,"edible_mass_g":6.4,"icon":{"path":"runtime/ecology/data/seed_food.png"}}
			for id in crops:medicinal_seeds[crops[id].seed]=id
	mutex.unlock()
	return catalog
static func known(id:String)->bool:return id!="" and rows().has(id)
static func item_rows()->Dictionary:
	var result:Dictionary={}
	for id in rows():result[id]=rows()[id].item
	return result
static func id_of(r:Dictionary)->String:
	return str(r.get("berry_id",r.get("environment",{}).get("berry_id","")))
static func is_plant(r:Dictionary)->bool:
	return r.get("kind")=="shrub" and known(id_of(r)) and not rows()[id_of(r)].get("forage_only",false)
static func eligible(w,a:Dictionary)->bool:
	# Berries are universal Pokemon food; diet controls ordinary forage,
	# not the ability to digest a real berry.
	return not w.Profiles.get_profile(a).is_empty()
static func contact(w,a:Dictionary,r:Dictionary)->bool:
	return near(w,w.pos(a.cell),r) and w.Motor.point(a).distance_to(Vector2(w.pos(r.cell))*32.0)<=48.0
static func wild_food(id:String)->bool:return known(id) and bool(rows()[id].get("wild_food",true))
static func apricorn(id:String)->bool:return known(id) and bool(rows()[id].get("apricorn",false))
static func medicinal(id:String)->bool:return known(id) and bool(rows()[id].get("medicinal_crop",false))
static func crop_id(id:String)->String:
	rows()
	return str(medicinal_seeds.get(id,id))
static func plantable(id:String)->bool:
	rows()
	return medicinal_seeds.has(id) or wild_food(id) and not rows()[id].get("forage_only",false) or apricorn(id)
static func crop_legal(id:String)->bool:return plantable(id) or medicinal(id)
static func taste(a:Dictionary,id:String)->float:
	if not known(id):return 0.0
	var flavors:Variant=rows()[id].get("flavors")
	if not flavors is Dictionary:return 0.0
	# Mints change stats, not the original nature's flavor preference.
	var n:Dictionary=natures.get(a.get("nature","HARDY"),{})
	var total:float=0.0
	for v in flavors.values():total+=float(v)
	if total<=0:return 0.0
	return (float(flavors.get(n.get("like",""),0))-float(flavors.get(n.get("dislike",""),0)))/total
static func taste_factor(a:Dictionary,id:String)->float:
	# Strong hunger gradually overrides preference. No refusal to survive.
	return 1.0+0.4*taste(a,id)*lerpf(1.0,0.15,clampf((float(a.hunger)-50.0)/45.0,0.0,1.0))
static func taste_text(id:String)->String:
	var f:Variant=rows().get(id,{}).get("flavors")
	if not f is Dictionary:return "口味未有可靠原著数值"
	return "辣%d 涩%d 甜%d 苦%d 酸%d%s"%[f.spicy,f.dry,f.sweet,f.bitter,f.sour,"（设定）" if str(rows()[id].get("flavor_source","")).begins_with("PKSA") else ""]
static func timing(r:Dictionary)->void:
	if not is_plant(r) or r.environment.get("berry_timing_v3",false):return
	var d:Dictionary=rows()[id_of(r)];var e:Dictionary=r.environment
	var old:int=d.get("legacy_stage_hours",d.stage_hours);var h:int=d.stage_hours
	e.berry_progress=clampi(roundi(float(e.berry_progress)*float(h)/maxi(1,old)),0,4*h)
	e.berry_wet_hours=0
	e.berry_timing_v3=true
static func install(w)->void:
	if not w.expanded_formal_kanto or not w.environment_enabled:return
	if not w.totals.get("berry_timing_v3",false):
		for key in w.resource_kind_index.get("shrub",[]):
			timing(w.resources[key])
		w.totals.berry_timing_v3=true
	if w.totals.get("berry_pairs_v4",false):
		install_apricorns(w);return
	var ids:Array=rows().keys().filter(func(id):return not apricorn(id) and not medicinal(id) and id!="WITHERED_APRIPLUM" and not rows()[id].get("forage_only",false));ids.sort()
	if w.totals.get("kanto_regional_ecology_v1",false):
		ids=preload("res://runtime/ecology/ecology_kanto_biomes.gd").berries(w.get_meta("regional_climate",{}).get("biome",""),ids)
	if ids.is_empty():
		w.totals.berry_pairs_v4=true;w.totals.apricorn_entities_v1=true
		return
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(str(w.rng.seed)+":"+str(w.get_meta("region_id","3,3"))+":berry-pairs-v4")
	var sites:Array=w.resource_kind_index.get("shrub",[]).duplicate();sites.sort()
	shuffle_seeded(sites,rng)
	var seen:Dictionary={};var available:Array=[];var protected:Dictionary={}
	for r in w.resources.values():
		if r.kind=="berry":protected[str(r.get("source",""))]=true
		if r.has("seed_parent"):protected[str(r.seed_parent)]=true
	for receipt in w.events:
		if receipt.kind=="berry_harvested":protected[str(receipt.data.get("tree",""))]=true
	# Preserve established crops and any player/naturally planted offspring.
	# Only surplus empty unreferenced procedural shrubs may be declassified.
	for key in sites:
		var r:Dictionary=w.resources[key]
		if not r.has("environment") or r.environment.health<=0:continue
		if is_plant(r):
			var id:=id_of(r)
			if apricorn(id):continue
			var keep:bool=protected.has(key) or str(key).begins_with("shrub:berry_") or str(key).contains("germinated") or r.environment.products.fruit>0 or r.environment.products.seed>0
			if keep or int(seen.get(id,0))<2:
				seen[id]=int(seen.get(id,0))+1;continue
			for field in ["berry_id","berry_progress","berry_timing_v3","berry_wet_hours"]:r.environment.erase(field)
		if not protected.has(key):available.append(key)
	var missing:Array=[]
	for id in ids:
		for i in range(maxi(0,2-int(seen.get(id,0)))):missing.append(id)
	shuffle_seeded(missing,rng)
	var added:=0
	# Random positions are selected from all suitable existing shrubs,
	# leaving the remainder as ordinary shrubs (no extra fruit stock).
	while not missing.is_empty() and not available.is_empty():
		var id:String=missing.pop_back();var r:Dictionary=w.resources[available.pop_back()]
		var e:Dictionary=r.environment;var h:int=rows()[id].stage_hours
		e.berry_id=id;e.berry_progress=4*h if int(e.products.fruit)>0 else 2*h+mini(h-1,int(e.get("fruit_hours",0))/3)
		e.berry_timing_v3=true;e.berry_wet_hours=0;e.erase("fruit_hours")
		seen[id]=int(seen.get(id,0))+1
	# Sparse regions may not have 158 shrubs. New sites use the existing
	# planting owner and real soil cost; they start empty, not ripe.
	for attempt in range(12000):
		if missing.is_empty():break
		var q:=Vector2i(rng.randi_range(3,w.map_width-4),rng.randi_range(3,w.map_height-4))
		if w.totals.get("kanto_regional_ecology_v1",false) and w.Entities.Heightfield.reserved_public(w,q):continue
		if not plant(w,missing[-1],q):continue
		var id:String=missing.pop_back();seen[id]=int(seen.get(id,0))+1;added+=1
	w.totals.berry_entities_v1=true;w.totals.berry_entities_v2=true
	w.totals.berry_pairs_v4=true
	w.totals.berry_varieties_installed=seen.size()
	w.totals.berry_initial_missing=missing.size()
	w.totals.berry_initial_new_seedlings=added
	install_apricorns(w)
	# Only the ordinary source crop is initially available. Rarer variants
	# use actual seed/fruit inventories, not blanket procedural spawning.
	if (not w.totals.get("kanto_regional_ecology_v1",false) or w.get_meta("regional_climate",{}).get("biome","") in ["forest","wetland"]) and not w.resource_kind_index.get("shrub",[]).any(func(key):return medicinal(id_of(w.resources[key]))):
		for attempt in range(512):
			var q:=Vector2i(rng.randi_range(3,w.map_width-4),rng.randi_range(3,w.map_height-4))
			if plant(w,"APRIPLUM",q):break
# Add new empty seedlings, never reclassify or refill existing food plants.
static func install_apricorns(w)->void:
	if w.totals.get("apricorn_entities_v1",false):return
	var ids:Array=rows().keys().filter(func(id):return apricorn(id));ids.sort()
	if w.totals.get("kanto_regional_ecology_v1",false):ids=preload("res://runtime/ecology/ecology_kanto_biomes.gd").berries(w.get_meta("regional_climate",{}).get("biome",""),ids,true)
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(str(w.rng.seed)+":"+str(w.get_meta("region_id","3,3"))+":apricorn-v1")
	var missing:Array=[]
	var counts:Dictionary={}
	for key in w.resource_kind_index.get("shrub",[]):
		var id:=id_of(w.resources[key])
		if apricorn(id):counts[id]=int(counts.get(id,0))+1
	for id in ids:
		for n in range(maxi(0,2-int(counts.get(id,0)))):missing.append(id)
	shuffle_seeded(missing,rng)
	for attempt in range(4096):
		if missing.is_empty():break
		var p:=Vector2i(rng.randi_range(3,w.map_width-4),rng.randi_range(3,w.map_height-4))
		if w.totals.get("kanto_regional_ecology_v1",false) and w.Entities.Heightfield.reserved_public(w,p):continue
		if not plant(w,missing[-1],p):continue
		missing.pop_back()
	w.totals.apricorn_entities_v1=true
	w.totals.apricorn_initial_missing=missing.size()
static func shuffle_seeded(items:Array,rng:RandomNumberGenerator)->void:
	for i in range(items.size()-1,0,-1):
		var j:=rng.randi_range(0,i);var old:Variant=items[i];items[i]=items[j];items[j]=old
static func convert_crossseed(w,trainer:String)->bool:
	if w.biology_pending():return false
	var bag=w.Trainer.bag(w,trainer)
	if bag==null or bag.quantity("CROSSSEED")<1 or bag.quantity("SACREDAQUA")<1 or not bag.can_add("CROSSROSE",1):return false
	# The temporary bag is an isolated copy; publish only the entire recipe.
	if not bag.remove("CROSSSEED") or not bag.remove("SACREDAQUA") or not bag.add("CROSSROSE",1):return false
	w.trainers[trainer].bag=bag.snapshot()
	w.event("crossseed_converted",trainer,{"seed":"CROSSSEED","reagent":"SACREDAQUA","output":"CROSSROSE","amount":1})
	return true
static func mix_for(id:String,roll:int)->String:
	var mix:Dictionary=rows().get(id,{}).get("mix",{})
	# Preserve source table insertion order; the same stored plant always
	# yields its selected companion crop, not a new draw on harvest.
	for target in mix:
		roll-=int(mix[target])
		if roll<0:return target
	return ""
static func stage(r:Dictionary)->int:
	if r.environment.get("medicinal_withered",false):return 4
	var d:Dictionary=rows()[id_of(r)]
	if r.environment.health<=0:return 0
	if int(r.environment.products.fruit)>0:return 4
	return clampi(int(r.environment.get("berry_progress",0))/int(d.stage_hours),0,3)
static func hourly(w,r:Dictionary,s:Dictionary)->void:
	var e:Dictionary=r.environment;var d:Dictionary=rows()[id_of(r)];var h:int=d.stage_hours
	if medicinal(id_of(r)):
		if e.get("medicinal_withered",false):return
		if e.products.fruit>0:e.medicinal_ripe_hours=mini(72,int(e.get("medicinal_ripe_hours",0))+1)
		if (e.berry_progress>0 and s.moisture==0) or int(e.get("medicinal_ripe_hours",0))>=72:
			w.totals.berry_spoiled=int(w.totals.get("berry_spoiled",0))+int(e.products.fruit)
			e.products.fruit=1;e.medicinal_withered=true;e.medicinal_mix_pending=false
			w.event("crop_withered","",{"resource":r.id,"berry":id_of(r)})
			return
	if e.health<45 or s.moisture<20 or s.fertility<10:return
	if e.products.fruit>0:
		if wild_food(id_of(r)) and not medicinal(id_of(r)) and w.minute%1440==0 and e.products.fruit>=2 and e.age>=2880:
			# Leave a standing meal and disperse one real ripe fruit.
			# The loose fruit owner alone handles soil, germination and spoilage.
			for delta in w.DIRS:
				var q:Vector2i=w.pos(r.cell)+delta
				if w.Entities.Heightfield.reserved_public(w,q) or w.resource_at(q)!="" or not w.walkable(q):continue
				var soil:Dictionary=w.Entities.soil_at(w,q)
				if soil.get("moisture",0)<35 or soil.get("fertility",0)<35 or soil.get("compaction",100)>60:continue
				if harvest(w,r,q,"",1)!="":break
		if apricorn(id_of(r)):
			e.apricorn_ripe_hours=mini(72,int(e.get("apricorn_ripe_hours",0))+1)
			# A ripe uncollected nut falls into the same finite physical pile
			# and uses the existing soil-dependent germination path.
			if int(e.apricorn_ripe_hours)>=72 and w.minute%1440==0:
				for delta in w.DIRS:
					if harvest(w,r,w.pos(r.cell)+delta,"",1)!="":break
		return
	if int(e.berry_progress)<4*h:
		e.berry_progress=mini(4*h,int(e.berry_progress)+1)
		if s.moisture>=60:e.berry_wet_hours=mini(4*h,int(e.get("berry_wet_hours",0))+1)
	if int(e.berry_progress)<4*h:return
	# Soil limits real harvest; use the original min/max yield, not
	# one generic fruit value. A ripe crop is paid for exactly once.
	# Moist-hour fraction replaces the player's watering count in a living
	# ecology. Fertility constrains realizable output; no free water or mass.
	var wet:float=clampf(float(e.get("berry_wet_hours",0))/maxi(1,4*h),0.0,1.0)
	var n:int=clampi(floori(lerpf(float(d.yield_min),float(d.yield_max),wet*minf(1.0,float(s.fertility)/60.0))),1,int(d.yield_max))
	var mass_cost:float=maxf(1.0/3.0,float(d.get("fruit_mass_g",0.0))/1000.0)
	n=mini(n,floori(float(s.fertility)/mass_cost))
	if n<=0:return
	if medicinal(id_of(r)) and e.get("medicinal_mix","")!="" and s.fertility>=ceili(float(n+1)*mass_cost):
		n+=1;e.medicinal_mix_pending=true
	var cost:=maxi(1,ceili(float(n)*mass_cost))
	if s.fertility<cost:return
	e.products.fruit=n;s.fertility-=cost
	if apricorn(id_of(r)):e.apricorn_ripe_hours=0
	if medicinal(id_of(r)):e.medicinal_ripe_hours=0
	w.totals.fruit_growth=int(w.totals.get("fruit_growth",0))+n
	w.event("fruit_ripened","",{"resource":r.id,"berry":id_of(r),"amount":n,"soil_cost":cost})
static func plant_metadata(r:Dictionary,id:String)->void:
	r.environment.berry_id=id;r.environment.berry_progress=0;r.environment.berry_timing_v3=true;r.environment.berry_wet_hours=0;r.environment.erase("fruit_hours")
	if apricorn(id):r.environment.apricorn_ripe_hours=0
	else:r.environment.erase("apricorn_ripe_hours")
static func plant_valid(w,r:Dictionary)->bool:
	var e:Dictionary=r.get("environment",{})
	if not e.has("berry_id") and not e.has("berry_progress"):return not e.has("apricorn_ripe_hours")
	var id:String=id_of(r)
	if r.kind!="shrub" or not known(id) or id=="WITHERED_APRIPLUM" or not w.Combat.integral(e.get("berry_progress")):return false
	var d:Dictionary=rows()[id];var h:int=d.stage_hours if e.get("berry_timing_v3",false) else d.get("legacy_stage_hours",d.stage_hours)
	if medicinal(id):
		var mix:Variant=e.get("medicinal_mix","")
		var pending:Variant=e.get("medicinal_mix_pending",false)
		var wilt:Variant=e.get("medicinal_withered",false)
		var hours:Variant=e.get("medicinal_ripe_hours",0)
		if not mix is String or mix!="" and not d.get("mix",{}).has(mix) or not pending is bool or not wilt is bool or not w.Combat.integral(hours) or hours<0 or hours>72:return false
		if pending and (mix=="" or wilt or int(e.products.fruit)<1) or wilt and int(e.products.fruit)!=1 or int(e.products.fruit)>int(d.yield_max)+int(pending):return false
	elif ["medicinal_mix","medicinal_mix_pending","medicinal_withered","medicinal_ripe_hours"].any(func(k):return e.has(k)):return false
	if apricorn(id):
		if not w.Combat.integral(e.get("apricorn_ripe_hours",0)) or int(e.get("apricorn_ripe_hours",0)) not in range(73) or int(e.products.fruit)>int(d.yield_max):return false
	elif e.has("apricorn_ripe_hours"):return false
	return e.berry_progress>=0 and e.berry_progress<=4*h and w.Combat.integral(e.get("berry_wet_hours",0)) and e.get("berry_wet_hours",0)>=0 and e.get("berry_wet_hours",0)<=4*h
static func loose_valid(w,r:Dictionary,rs:Dictionary,now:int)->bool:
	if r.kind!="berry":return not r.has("berry_id")
	var source:Dictionary=rs.get(r.get("source",""),{})
	var origin_ok:bool=is_plant(source) and (id_of(source)==id_of(r) or medicinal(id_of(source)) and id_of(r) in [source.environment.get("medicinal_mix",""),"WITHERED_APRIPLUM"])
	if r.get("source","")=="":origin_ok=wild_food(id_of(r)) and r.get("offered_by") is String and not r.offered_by.is_empty() and r.offered_by.length()<=96 and r.get("offer_owner") is String and not r.offer_owner.is_empty() and r.offer_owner.length()<=128
	return known(id_of(r)) and origin_ok and not r.has("environment") and w.Combat.integral(r.stock) and w.Combat.integral(r.capacity) and int(r.capacity)==STACK and r.stock>=0 and r.stock<=STACK and r.occupants.is_empty() and w.Combat.integral(r.get("picked_minute")) and r.picked_minute>=0 and r.picked_minute<=now and w.Combat.integral(r.get("plant_hours",0)) and r.get("plant_hours",0)>=0 and r.get("plant_hours",0)<=48
static func near(w,p:Vector2i,r:Dictionary)->bool:
	return w.inside(p) and w.distance(p,w.pos(r.cell))<=1 and w.resources.has(r.id) and is_same(w.resources[r.id],r)
static func harvest_id(r:Dictionary)->String:
	var e:Dictionary=r.get("environment",{})
	if e.get("medicinal_withered",false):return "WITHERED_APRIPLUM"
	if e.get("medicinal_mix_pending",false) and int(e.products.fruit)==1:return str(e.medicinal_mix)
	return id_of(r)
static func harvest(w,r:Dictionary,at:Vector2i,uid:String,count:int=1)->String:
	if not is_plant(r) or not near(w,at,r) or r.environment.health<=0 or count<1 or r.environment.products.fruit<=0:return ""
	var id:=harvest_id(r);var amount:=mini(count,int(r.environment.products.fruit))
	var e:Dictionary=r.environment
	var mixed:bool=e.get("medicinal_mix_pending",false) and id==e.get("medicinal_mix","")
	if e.get("medicinal_mix_pending",false) and not mixed:amount=mini(amount,int(e.products.fruit)-1)
	var origin:Vector2i=w.pos(r.cell)
	var candidates:Array=[at]
	for d in w.DIRS:
		var q:=origin+Vector2i(d)
		if not q in candidates:candidates.append(q)
	for q in candidates:
		var swimmer:Dictionary=w.animals.get(uid,{})
		var floating:bool=not swimmer.is_empty() and w.Profiles.aquatic_resident(swimmer) and q==at and w.Entities.liquid_at(w,q)
		if not w.walkable(q) and not floating:continue
		var existing:String=w.resource_at(q)
		var pile:Dictionary=w.resources.get(existing,{})
		if existing!="" and (pile.get("kind")!="berry" or (pile.stock>0 and (id_of(pile)!=id or pile.get("source","")!=r.id or int(pile.picked_minute)!=w.minute))):continue
		if existing=="":
			existing="berry:%d_%d"%[q.x,q.y]
			if w.resources.has(existing):continue
			w.add_resource(existing,"berry",q,STACK)
			pile=w.resources[existing];pile.stock=0
		var n:=mini(amount,STACK-int(pile.stock))
		if n<=0:continue
		if pile.stock==0:
			pile.erase("offered_by");pile.erase("offer_owner")
			pile.berry_id=id;pile.source=r.id;pile.picked_minute=w.minute;pile.plant_hours=0
		pile.stock+=n;r.environment.products.fruit-=n
		if mixed:e.medicinal_mix_pending=false
		if r.environment.products.fruit==0:
			r.environment.berry_progress=0 if e.get("medicinal_withered",false) else 2*int(rows()[id_of(r)].stage_hours)
			if medicinal(id_of(r)):
				e.medicinal_withered=false;e.medicinal_ripe_hours=0
			r.environment.berry_wet_hours=0
			if apricorn(id):r.environment.apricorn_ripe_hours=0
		w.totals.berry_harvested=int(w.totals.get("berry_harvested",0))+n
		w.event("berry_harvested",uid,{"tree":r.id,"resource":existing,"berry":id,"amount":n,"cell":pile.cell.duplicate()})
		return existing
	return ""
# A physical offering is an ordinary loose fruit, transferred out of the
# donor's existing bag. No forced feeding, ownership or instant trust.
static func offering_item(w,trainer:String)->String:
	var bag=w.Trainer.bag(w,trainer)
	if bag==null:return ""
	for id in bag.counts:
		if bag.quantity(id)>0 and wild_food(id) and not rows()[id].get("forage_only",false):return id
	return ""
## Choose from the real bag, using the same original-nature taste function
## as feeding. This is a menu suggestion, not an inventory transaction.
static func favorite_in_bag(w,a:Dictionary,trainer:String)->String:
	if not Partner.owned(w,a,trainer) or a.hp<=0 or w.duel_of(a.uid)!="" or (a.hunger<10 and a.thirst<10):return ""
	var bag=w.Trainer.bag(w,trainer)
	if bag==null:return ""
	var best:="";var merit:=0.0
	for id in bag.counts:
		if bag.quantity(id)<=0 or not wild_food(id):continue
		var score:=taste(a,id)
		if score>merit or score>0 and is_equal_approx(score,merit) and str(id)<best:
			best=str(id);merit=score
	return best
static func offer(w,hero:Dictionary,target:Vector2i)->String:
	if w.biology_pending() or not w.animals.has(hero.uid) or not is_same(w.animals[hero.uid],hero) or hero.species_id!="HUMAN" or not hero.alive or hero.hp<=0 or hero.has("underground") or w.duel_of(hero.uid)!="":return ""
	var who:String=w.HumanNPC.owner(hero);var bag=w.Trainer.bag(w,who)
	var id:=offering_item(w,who)
	if id=="":return ""
	var here:Vector2i=w.pos(hero.cell)
	var spots:Array=[]
	for d in w.DIRS:
		var p:Vector2i=here+d
		if not w.inside(p) or not w.walkable(p):continue
		var key:="berry:%d_%d"%[p.x,p.y]
		var existing:String=w.resource_at(p)
		if (existing=="" and not w.resources.has(key)) or (existing==key and w.resources[key].kind=="berry" and w.resources[key].stock==0):spots.append(p)
	spots.sort_custom(func(x,y):return w.distance(x,target)<w.distance(y,target))
	if spots.is_empty() or not bag.remove(id):return ""
	var p:Vector2i=spots[0];var key:="berry:%d_%d"%[p.x,p.y]
	if not w.resources.has(key):w.add_resource(key,"berry",p,STACK)
	var r:Dictionary=w.resources[key]
	r.stock=1;r.berry_id=id;r.source="";r.offered_by=hero.uid;r.offer_owner=who;r.picked_minute=w.minute;r.plant_hours=0
	w.trainers[who].bag=bag.snapshot()
	w.totals.berry_offered=int(w.totals.get("berry_offered",0))+1
	w.event("wild_offering_placed",hero.uid,{"resource":key,"berry":id,"owner":who})
	return key
static func pickup(w,r:Dictionary,at:Vector2i,trainer:String,limit:int=STACK)->int:
	if r.get("kind")!="berry" or not near(w,at,r) or r.stock<=0:return 0
	var bag=w.Trainer.bag(w,trainer)
	if bag==null:return 0
	var id:=id_of(r);var n:int=mini(limit,mini(int(r.stock),bag.capacity(id)-bag.quantity(id)))
	if n<=0 or not bag.add(id,n):return 0
	w.trainers[trainer].bag=bag.snapshot();r.stock-=n
	w.totals.berry_bagged=int(w.totals.get("berry_bagged",0))+n
	w.event("berry_picked_up",trainer,{"resource":r.id,"berry":id,"amount":n})
	return n
static func nutrition(w,a:Dictionary,id:String,amount:int)->bool:
	if not wild_food(id) or not a.alive or a.is_egg or a.hp<=0 or amount<=0 or not eligible(w,a):return false
	var d:Dictionary=rows()[id];var p:Dictionary=w.Profiles.get_profile(a)
	if d.get("forage_only",false):
		if not p.get("edible_seed",false) or a.hunger<=0:return false
		w.Birds.eat_seed(w,a,amount)
		a.special_food_minute=w.minute
		return true
	var before:float=a.hunger;var thirst:float=a.thirst
	a.hunger=maxf(0.0,before-Size.food_satiation(a,amount,float(d.nutrition),p))
	w.Birds.credit_fruit(a,before)
	a.thirst=maxf(0.0,thirst-float(amount)*float(d.hydration)/Size.food_demand(a,p))
	var preference:=taste(a,id)
	a.entertainment=clampf(float(a.entertainment)+4.0*preference,0.0,100.0)
	a.special_food_minute=w.minute
	a.activity="eat_seed"
	# Experience follows actual nutrition retained, not wasted food far in
	# excess of the animal's meal budget.
	w.Experience.nutrition(w,a,"seed",minf(float(amount)*float(d.nutrition),(before-a.hunger)*Size.food_demand(a,p)/Size.FOOD_UNIT_FACTOR)/8.0/Size.demand(a,p),0,before-a.hunger)
	w.totals.fruit_eaten=int(w.totals.get("fruit_eaten",0))+amount
	w.event("eat_seed",a.uid,{"source_kind":"berry","berry":id,"amount":amount,"nutrition":float(d.nutrition)*amount,"hunger_before":before,"hunger_after":a.hunger,"thirst_before":thirst,"thirst_after":a.thirst,"taste":preference})
	medical(w,a,id)
	return true
static func eat(w,a:Dictionary,r:Dictionary)->bool:
	if r.get("kind")!="berry" or r.stock<=0 or a.hunger<20 or int(a.get("special_food_minute",-1))==w.minute or not eligible(w,a) or not w.SpecialFood.ready(w,a) or not contact(w,a,r):return false
	var id:=id_of(r);var n:=mini(int(r.stock),Size.food_meal(a,float(rows()[id].nutrition),w.Profiles.get_profile(a)))
	if not wild_food(id) or rows()[id].get("forage_only",false) and not w.Profiles.get_profile(a).get("edible_seed",false):return false
	r.stock-=n
	var source:Dictionary=w.resources.get(r.source,{})
	if is_plant(source):source.environment.products.seed=mini(12,int(source.environment.products.seed)+n)
	var fed:=nutrition(w,a,id,n)
	# The animal must actually eat and perceive the real donor. An unknown
	# donor, a stolen pile, or food eaten far away cannot create friendship.
	if fed and r.has("offered_by") and a.get("custody","")=="wild" and a.species_id!="HUMAN":
		var donor:Dictionary=w.animals.get(r.offered_by,{})
		var who:String=r.get("offer_owner","")
		if not donor.is_empty() and donor.species_id=="HUMAN" and w.HumanNPC.owner(donor)==who and w.trainers.has(who) and w.Defense.human_visible(w,a,donor):
			var rel:Dictionary=w.Trainer.relation(a,who)
			if int(rel.last_contact)<0 or w.minute-int(rel.last_contact)>=60:
				w.Relations.interaction(a,who,"offering",1,w.minute)
				w.event("wild_offering_accepted",a.uid,{"resource":r.id,"berry":id,"owner":who})
	return fed
static func harvest_for(w,a:Dictionary,r:Dictionary)->bool:
	if not is_plant(r) or not wild_food(id_of(r)) or a.hunger<20 or int(a.get("special_food_minute",-1))==w.minute or not eligible(w,a) or not w.SpecialFood.ready(w,a) or not contact(w,a,r):return false
	var count:=Size.food_meal(a,float(rows()[id_of(r)].nutrition),w.Profiles.get_profile(a))
	var id:=harvest(w,r,w.pos(a.cell),a.uid,count)
	if id=="":return false
	# The physical berry exists first and is separately consumed on the
	# next decision. A player/competitor may pick it up in between.
	a.activity="eat_seed"
	return true
static func forage(w,a:Dictionary,local_only:bool=false,contact_only:bool=false)->bool:
	if not eligible(w,a) or not w.SpecialFood.ready(w,a) or a.hunger<20 or int(a.get("special_food_minute",-1))==w.minute:return false
	if w.Entities.Buildings.animal_supply(w,a,false,contact_only or local_only):return true
	var here:Vector2i=w.pos(a.cell);var radius:=1 if contact_only else 3 if local_only else 24 if a.hunger>=70 else 12
	var options:Array=[]
	# Read-only query-local profile and food catalog; all intake and
	# movement still use the native transaction after ranking.
	var profile:Dictionary=w.Profiles.get_profile(a)
	var demand:float=Size.food_demand(a,profile)
	var catalog:=rows()
	var rejects:Dictionary=w.FoodSearch.rejection_index(w,a)
	for kind in ["berry","shrub"]:
		for key in w.indexed_resource_ids(kind,here,radius):
			var r:Dictionary=w.resources[key]
			var item:=id_of(r)
			# The exact query-local catalog already owns both tests. Avoid
			# repeated mutex acquisitions for every visible shrub and fruit.
			if not catalog.has(item) or not bool(catalog[item].get("wild_food",true)):continue
			var n:int=int(r.stock) if kind=="berry" else int(r.environment.products.fruit)
			if n<=0:continue
			var dist:int=w.distance(here,w.pos(r.cell))
			if dist>radius or w.FoodSearch.indexed_rejected(rejects,key,w.pos(r.cell)):continue
			if contact_only and not contact(w,a,r):continue
			var value:float=minf(float(a.hunger),Size.food_satiation(a,n,float(catalog[item].nutrition),profile,demand))-float(dist)*0.16*Size.EXERTION_HUNGER
			if value<=0:continue
			options.append({"id":key,"distance":dist,"score":value/(1.0+dist)*(1.4 if kind=="berry" else 1.0)*taste_factor(a,item)})
	if w.Profiles.aquatic_resident(a) and not contact_only:options=w.FoodSearch.rank_shore_fruit(w,a,options)
	options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
	for entry in options.slice(0,6):
		var r:Dictionary=w.resources[entry.id]
		if near(w,here,r):
			if (eat(w,a,r) if r.kind=="berry" else harvest_for(w,a,r)):return true
		elif contact_only:continue
		elif w.Profiles.aquatic_resident(a):
			# A fish may eat at a reachable shore, never walk onto dry land.
			for q in entry.get("shore_goals",[]):
				if q!=here and w.FoodSearch.navigate_to(w,a,q,r.id):return true
		elif w.SpecialFood.approach_source(w,a,w.pos(r.cell),r.id):return true
	return false
static func root_near(w,p:Vector2i)->String:
	var best:="";var distance:=13
	for key in w.indexed_resource_ids("tree",p,12):
		var d:int=w.distance(p,w.pos(w.resources[key].cell))
		if d<distance:best=key;distance=d
	return best
static func can_plant(w,id:String,p:Vector2i)->bool:
	id=crop_id(id)
	var existing:Dictionary=w.resources.get(w.resource_at(p),{})
	if w.Entities.Heightfield.rocky(w,p) and w.Entities.Buildings.type_of(existing)!="ECO_BUILD_PLANTER":return false
	if not crop_legal(id) or not w.walkable(p) or (not existing.is_empty() and w.Entities.Buildings.type_of(existing)!="ECO_BUILD_PLANTER") or p==w.player_obstacle or w.Caves.near_portal(w,p,2):return false
	for a in w.animals.values():
		if a.alive and w.pos(a.cell)==p:return false
	var root:=root_near(w,p)
	if root=="" and not w.totals.get(w.Entities.Heightfield.Atlas.GEOGRAPHY,false):return false
	if w.get_meta("planned_road_index",{}).has(p):return false
	var s:Dictionary=w.Entities.soil_at(w,p)
	if s.is_empty() or s.moisture<25 or s.fertility<20 or s.compaction>60:return false
	return not w.resources.has("shrub:berry_%d_%d"%[p.x,p.y])
static func plant(w,id:String,p:Vector2i)->bool:
	id=crop_id(id)
	if not can_plant(w,id,p):return false
	var root:=root_near(w,p);var s:Dictionary=w.Entities.soil_at(w,p)
	var key:="shrub:berry_%d_%d"%[p.x,p.y]
	w.add_resource(key,"shrub",p,12)
	var r:Dictionary=w.resources[key];r.source=root
	r.interactions=0;r.last_interaction=-1
	r.environment.age=0;r.environment.size=0.5;r.environment.health=60.0
	for k in w.Entities.GOODS:r.environment.products[k]=0
	plant_metadata(r,id)
	if medicinal(id):
		r.environment.medicinal_mix=mix_for(id,posmod(hash(key+":"+str(w.rng.seed)+":"+id),100))
		r.environment.medicinal_mix_pending=false;r.environment.medicinal_withered=false;r.environment.medicinal_ripe_hours=0
	r.capacity=w.Entities.capacity(r);r.stock=0;s.fertility-=3
	if medicinal(id) and id!="APRIPLUM":w.event("rare_crop_planted","",{"resource":key,"item":id,"cell":w.xy(p)})
	w.event("berry_planted","",{"resource":key,"berry":id,"cell":w.xy(p)})
	return true
static func plant_from_bag(w,id:String,at:Vector2i,trainer:String)->bool:
	if w.biology_pending() or not w.inside(at):return false
	var bag=w.Trainer.bag(w,trainer)
	if bag==null or bag.quantity(id)<1 or not plantable(id):return false
	for d in w.DIRS:
		if not plant(w,id,at+Vector2i(d)):continue
		bag.remove(id);w.trainers[trainer].bag=bag.snapshot();return true
	return false
static func plant_selected(w,id:String,at:Vector2i,p:Vector2i,trainer:String)->bool:
	if w.biology_pending() or not w.inside(at) or not w.inside(p) or w.distance(at,p)!=1 or not plantable(id):return false
	var bag=w.Trainer.bag(w,trainer)
	if bag==null or not bag.remove(id):return false
	if not plant(w,id,p):return false
	w.trainers[trainer].bag=bag.snapshot()
	return true
static func tend(w,r:Dictionary,at:Vector2i,needs:Dictionary,water:bool,owner:String="trainer:player")->bool:
	if w.biology_pending() or not is_plant(r) or not near(w,at,r) or r.environment.health<=0 or needs.hp<=0 or needs.energy<2.0:return false
	var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
	if soil.is_empty():return false
	var bag=w.Trainer.bag(w,owner)
	if bag==null:return false
	var field:="moisture" if water else "fertility"
	var delta:=20 if water else 12
	# Refuse wasteful application; the packet is always fully accounted.
	if int(soil[field])+delta>100:return false
	if water:
		if not bag.remove("ECO_CANTEEN_FULL") or not bag.add("ECO_CANTEEN"):return false
	else:
		if not bag.remove("ECO_COMPOST"):return false
	if not preload("res://runtime/ecology/ecology_player_survival.gd").labor(w,needs,owner,at,w.pos(r.cell),field,2.0):return false
	var before:int=soil[field]
	soil[field]+=delta
	w.trainers[owner].bag=bag.snapshot()
	w.totals["player_irrigation_water" if water else "player_compost_applied"]=int(w.totals.get("player_irrigation_water" if water else "player_compost_applied",0))+(5 if water else 1)
	w.event("player_crop_tended" if owner==w.Trainer.PLAYER else "human_crop_tended","",{"owner":owner,"resource":r.id,"field":field,"before":before,"after":soil[field],"input":"ECO_CANTEEN_FULL" if water else "ECO_COMPOST"})
	return true
# Hourly collection only if actual empty offerings have expired. Protect
# live targets and competition venues; never erase an outstanding job.
static func retire_offerings(w)->int:
	var candidates:Array=[]
	for id in w.resource_kind_index.get("berry",[]) if w.kanto_test_profile else w.resources:
		var r:Dictionary=w.resources.get(id,{})
		if r.get("kind")=="berry" and r.has("offered_by") and r.stock==0 and w.minute-int(r.picked_minute)>=1440:candidates.append(id)
	if candidates.is_empty():return 0
	var busy:Dictionary={}
	for rows in [w.animals,w.habitat_records]:
		for a in rows.values():
			for key in ["target","attached"]:busy[a.get(key,"")]=true
			var search:Dictionary=a.get("forage_search",{})
			if int(search.get("until",-1))>w.minute:busy[search.get("resource","")]=true
			for key in ["rt_walk","rt_space"]:busy[a.get(key,{}).get("journey",{}).get("resource","")]=true
	for s in w.duels.values():busy[s.get("competition",{}).get("resource","")]=true
	for g in w.tribes.values():busy[g.get("mission",{}).get("resource","")]=true
	var count:=0
	for id in candidates:
		if not busy.has(id) and w.retire_empty_berry(id):count+=1
	return count
static func loose_hourly(w,r:Dictionary)->void:
	if r.stock<=0:return
	var p:Vector2i=w.pos(r.cell);var s:Dictionary=w.Entities.soil_at(w,p)
	if not s.is_empty() and s.moisture>=35 and s.fertility>=35 and s.compaction<=60:r.plant_hours=mini(48,int(r.get("plant_hours",0))+1)
	if r.plant_hours>=48 and plantable(id_of(r)):
		for d in w.DIRS:
			if plant(w,id_of(r),p+Vector2i(d)):
				r.stock-=1;r.plant_hours=0;return
	# Real loose stock can spoil, never regenerate on the ground.
	if w.minute-int(r.picked_minute)>=4320:
		w.totals.berry_spoiled=int(w.totals.get("berry_spoiled",0))+int(r.stock)
		r.stock=0;r.plant_hours=0
static func medical(w,a:Dictionary,id:String)->bool:
	# Persistent recovery uses the existing canonical item handler, not an
	# extra HP/status/stat balance. Battle-local triggers remain in combat.
	if not a.alive or a.is_egg or a.hp<=0 or w.duel_of(a.uid)!="":return false
	var p=w.individual.unit(a)
	var use=preload("res://runtime/pokemon_item_use.gd")
	var old_hp:int=a.hp
	var changed:=false
	# Both wild feeding and manual medicine read the unified program.
	# Only wild-food-compatible healing/cure/EV operations are admitted.
	var rule:Dictionary=use.program(id,true)
	if id in ["LEPPABERRY","HOPOBERRY"]:
		var energy_before:float=a.energy
		changed=Stamina.restore_berry(a,id)
		if changed:w.event("berry_stamina",a.uid,{"berry":id,"before":energy_before,"after":a.energy,"amount":a.energy-energy_before})
	elif id.begins_with("G") and not use.effect_step(id.substr(1),"ev").is_empty():
		var ev:Dictionary=use.effect_step(id.substr(1),"ev")
		var derived:Dictionary={"ops":[{"op":"iv","stat":ev.stat,"amount":-1},{"op":"happiness","curve":"vitamin"}]}
		changed=bool(use.execute(derived,p).ok)
	elif not rule.is_empty() and rule.outputs.is_empty() and rule.ops.all(func(op):return op.op in ["heal","cure","ev","happiness"]):
		var heal:=func(target:Dictionary,amount:int)->bool:return w.Vitals.change(target,100.0*amount/maxi(1,w.Vitals.maximum(target)))>0.0
		changed=bool(use.execute(rule,p,-1,{"heal":heal}).ok)
	if changed:w.event("berry_medical",a.uid,{"berry":id,"hp_before":old_hp,"hp_after":a.hp})
	return changed
static func feed_from_bag(w,id:String,uid:String,trainer:String)->bool:
	if w.biology_pending() or not wild_food(id):return false
	var bag=w.Trainer.bag(w,trainer);var a:Dictionary=w.animals.get(uid,{})
	if bag==null or bag.quantity(id)<1 or a.is_empty() or a.get("trainer_id")!=trainer or not a.alive or a.is_egg or a.hp<=0 or w.duel_of(uid)!="":return false
	if not eligible(w,a) or (a.hunger<=0 and a.thirst<=0):
		if not medical(w,a,id):return false
		bag.remove(id);w.trainers[trainer].bag=bag.snapshot()
		Partner.note(w,a,trainer,"care",w.individual.catalog.display_name("items",id));w.Experience.witnessed_care(w,a,trainer);return true
	if not bag.remove(id):return false
	w.trainers[trainer].bag=bag.snapshot()
	var fed:=nutrition(w,a,id,1)
	if fed:
		var preference:=taste(a,id)
		Partner.note(w,a,trainer,"food",w.individual.catalog.display_name("items",id)+(" · 喜欢的口味" if preference>0 else ""),int(preference>0))
		w.Experience.witnessed_care(w,a,trainer)
	return fed
static func art_key(r:Dictionary)->String:
	if not is_plant(r):return "fruit:"+id_of(r)
	var n:=stage(r);var id:=id_of(r)
	return id+":"+str(n)+(":withered" if r.environment.get("medicinal_withered",false) else ":"+str(r.environment.get("medicinal_mix","")) if n==4 and r.environment.get("medicinal_mix_pending",false) else "")
static func tree_image(r:Dictionary)->Image:
	var id:=id_of(r);var n:=stage(r);var key:=art_key(r)
	if images.has(key):return images[key]
	var sheet:=Image.new()
	var filename:="planted" if n==0 else "tree_"+id
	if apricorn(id) and n>0:filename="apricorn_sapling" if n==1 else "apricorn_shrub" if n==2 else "apricorn_tree"
	if medicinal(id) and n>0 and n<4:filename="apricorn_sapling" if n==1 else "apricorn_shrub" if n==2 else "apriplum_unripe"
	if r.environment.get("medicinal_withered",false):filename="apriplum_withered"
	elif n==4 and r.environment.get("medicinal_mix_pending",false):filename="tree_"+id+"_plus_"+str(r.environment.medicinal_mix)
	if sheet.load(ProjectSettings.globalize_path("res://runtime/ecology/data/berries/"+filename+".png"))!=OK:return null
	var cell:=Vector2i(sheet.get_width()/4,sheet.get_height()/4)
	var row:=0 if (apricorn(id) or medicinal(id)) and n>0 else clampi(n-1,0,3)
	var image:=sheet.get_region(Rect2i(Vector2i(0,row*cell.y),cell))
	if rows()[id].shared_tree_art and n==4:
		# Hopo lacks an exact plaintext local tree sheet. Use the
		# original leafy stage + its authentic fruit icon, not painted art.
		if not apricorn(id):image=sheet.get_region(Rect2i(Vector2i(0,cell.y),cell))
		var icon:=fruit_image(id)
		if icon!=null:
			var piece:=icon.duplicate() as Image
			image.convert(Image.FORMAT_RGBA8);piece.convert(Image.FORMAT_RGBA8)
			piece.resize(12,12,Image.INTERPOLATE_NEAREST)
			image.blend_rect(piece,Rect2i(Vector2i.ZERO,piece.get_size()),Vector2i(cell.x/2-6,cell.y/2-6))
	var used:=image.get_used_rect()
	if used.size.x>0 and used.size.y>0:image=image.get_region(used)
	images[key]=image;return image
static func fruit_image(id:String)->Image:
	var key:="fruit:"+id
	if images.has(key):return images[key]
	var im:=Image.new()
	var path:String="res://runtime/ecology/data/berries/fruit_"+id+".png"
	if rows().get(id,{}).get("forage_only",false):path="res://"+str(rows()[id].icon.path)
	if im.load(ProjectSettings.globalize_path(path))!=OK:return null
	var used:=im.get_used_rect()
	if used.size.x>0 and used.size.y>0:im=im.get_region(used)
	images[key]=im;return im
static func texture(r:Dictionary)->Texture2D:
	var key:=art_key(r)
	if not textures.has(key):
		var im:=tree_image(r) if is_plant(r) else fruit_image(id_of(r))
		if im==null:return null
		textures[key]=ImageTexture.create_from_image(im)
	return textures[key]
