extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")

## Lossless identity index plus dormant habitat-cohort transaction policy.
## The native actor records and resource ledgers remain authoritative.
const VERSION := 1
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const Kernel=preload("res://runtime/ecology/ecology_cohort_kernel.gd")
const LocalSupply=preload("res://runtime/ecology/ecology_local_supply.gd")

static func _group_key(a:Dictionary, social:String, basin:String, habitat:String = "")->String:
	# Evolution is represented by species_id. A social group and aquatic
	# basin must never be merged just because the species matches.
	return JSON.stringify([
		str(a.get("species_id", "")),
		social,
		str(a.get("underground", {}).get("cave", "")),
		basin,
		habitat
	])

static func _habitat(a:Dictionary, basin:String)->String:
	# A surface sector and each cave are separate ecological domains. The
	# sector keeps a resident near its actual food and portal catchment;
	# the cave cell is signed and must not be confused with a surface cell.
	var underground:Dictionary = a.get("underground", {})
	var cell:Variant = underground.get("cell", []) if not underground.is_empty() else a.get("cell", [])
	if not cell is Array or cell.size() != 2: return ""
	var sector_x:int = floori(float(cell[0]) / 24.0)
	var sector_y:int = floori(float(cell[1]) / 24.0)
	if not underground.is_empty():
		return "cave:%s:%d,%d" % [str(underground.get("cave", "")), sector_x, sector_y]
	return "surface:%d,%d:%s" % [sector_x, sector_y, basin]

static func _aggregate(a:Dictionary, group:Dictionary)->void:
	group.count += 1
	var sex := str(a.get("gender", "unknown"))
	group.sex[sex] = int(group.sex.get(sex, 0)) + 1
	var age := float(a.get("age", 0.0))
	var age_band := "egg" if bool(a.get("is_egg", false)) else "juvenile" if age < 60.0 else "adult"
	group.ages[age_band] = int(group.ages.get(age_band, 0)) + 1
	group.hunger_sum += float(a.get("hunger", 0.0))
	group.thirst_sum += float(a.get("thirst", 0.0))
	group.energy_sum = float(group.get("energy_sum",0.0)) + float(a.get("energy", 0.0))
	group.hp_sum = float(group.get("hp_sum",0.0)) + float(a.get("hp", 0.0))

static func _has_unresolved_action(a:Dictionary)->bool:
	if a.has("projection") and a.get("alive",false):return true
	# A remote cohort may account for idle residents only. Keep an actor
	# explicit while another owner holds its position, relationship, item,
	# target, or timed action; a later transaction must resolve that action.
	for key in ["region_journey", "rt_walk", "rt_air", "rt_space", "realtime_combat", "material_carry", "bird_carry", "meat_carry", "cave_food", "space_destination", "containment"]:
		if a.has(key): return true
	if str(a.get("attached", "")) != "" or str(a.get("leisure_id", "")) != "" or str(a.get("play_partner", "")) != "": return true
	if not a.get("courtship", {}).is_empty() or not a.get("defense", {}).is_empty(): return true
	return false

static func capture(snapshot:Dictionary, protected_ids:Dictionary = {})->Dictionary:
	if not snapshot.get("animals") is Dictionary or not snapshot.get("population_retired", {}) is Dictionary or not snapshot.get("tribes", {}) is Dictionary or not snapshot.get("resources") is Dictionary:
		return {}
	var groups:Dictionary = {}
	var protected:Dictionary = {}
	var members:Dictionary = {}
	var social_by_uid:Dictionary = {}
	var water_by_cell:Dictionary = {}
	for resource_id in snapshot.resources:
		var resource:Variant = snapshot.resources[resource_id]
		if not resource is Dictionary: return {}
		if resource.get("kind") != "water": continue
		for cell in resource.get("environment", {}).get("basin_cells", []):
			if water_by_cell.has(cell): return {}
			water_by_cell[cell] = str(resource_id)
	for group_id in snapshot.get("tribes", {}):
		var tribe:Variant = snapshot.tribes[group_id]
		if not tribe is Dictionary or not tribe.get("members") is Dictionary: return {}
		for member in tribe.members:
			if social_by_uid.has(member): return {}
			social_by_uid[member] = str(group_id)
	var animals:Dictionary = snapshot.animals
	var ids := animals.keys()
	ids.sort()
	for uid in ids:
		var a:Variant = animals[uid]
		if not uid is String or not a is Dictionary or str(a.get("species_id", "")) == "": return {}
		# Known, owned, tagged, quest, and unresolved action records retain
		# their individual authority and cannot enter statistical updates.
		if protected_ids.has(uid) or not bool(a.get("alive", false)) or a.get("custody", "wild") != "wild" or a.has("trainer_id") or str(a.get("nickname", "")) != "" or a.has("quest_id") or _has_unresolved_action(a):
			protected[uid] = true
			continue
		var cell:Variant = a.get("cell", [])
		if not cell is Array or cell.size() != 2: return {}
		var cave:Dictionary = a.get("underground", {})
		if not cave.is_empty() and (str(cave.get("cave", "")) == "" or not cave.get("cell", []) is Array or cave.cell.size() != 2): return {}
		var basin:String = "" if not cave.is_empty() else str(water_by_cell.get("%d,%d" % [int(cell[0]), int(cell[1])], ""))
		var habitat:String = _habitat(a, basin)
		if habitat == "": return {}
		var social:String = str(social_by_uid.get(uid, ""))
		var key := _group_key(a, social, basin, habitat)
		if not groups.has(key):
			groups[key] = {"count":0, "sex":{}, "ages":{}, "hunger_sum":0.0, "thirst_sum":0.0,
				"energy_sum":0.0, "hp_sum":0.0, "species_id":str(a.species_id),
				"social":social, "cave":str(cave.get("cave", "")), "basin":basin,
				"habitat":habitat}
		_aggregate(a, groups[key])
		members[uid] = key
	return {"version":VERSION, "groups":groups, "members":members, "protected":protected, "population":animals.size()}

static func valid(snapshot:Dictionary, index:Variant, protected_ids:Dictionary = {})->bool:
	if not index is Dictionary or index.get("version") != VERSION or not index.get("groups") is Dictionary or not index.get("members") is Dictionary or not index.get("protected") is Dictionary or not snapshot.get("animals") is Dictionary:
		return false
	if index.get("population") != snapshot.animals.size(): return false
	var rebuilt := capture(snapshot, protected_ids)
	if rebuilt.is_empty(): return false
	# Compare the aggregate and exact ownership partition. The source
	# snapshot remains the one authority; this index is disposable.
	# JSON reload converts integer counters to floats. Compare normalized
	# content so the same cohort proof survives the canonical journal codec.
	return _serialized_hash(rebuilt) == _serialized_hash(index)

static func _serialized_hash(snapshot:Dictionary)->String:
	# JSON decoding normalizes number types and key order. Use the same
	# normalized form before and after dormant save/reload.
	return JSON.stringify(JSON.parse_string(JSON.stringify(snapshot))).sha256_text()

static func _normalized_json_hash(raw:String)->String:
	return JSON.stringify(JSON.parse_string(raw)).sha256_text()

# Transfer ownership of eligible actors out of the native snapshot. Their
# complete records remain archived under the cohort owner until a later
# statistical transaction can replace the archive with explicit receipts.
# No actor is present in both representations. The input is a disposable
# snapshot: transfer its nested immutable values instead of copying the
# entire regional resource and identity graph. Mutation after transfer is
# caught by the source hash during thaw.
static func freeze(snapshot:Dictionary, protected_ids:Dictionary = {})->Dictionary:
	var index:Dictionary = capture(snapshot, protected_ids)
	if index.is_empty() or not valid(snapshot, index, protected_ids): return {}
	var base:Dictionary = snapshot.duplicate()
	base.animals = snapshot.animals.duplicate()
	var records:Dictionary = {}
	var order:Array = snapshot.animals.keys()
	for uid in index.members:
		records[uid] = base.animals[uid]
		base.animals.erase(uid)
	var raw_source:String=JSON.stringify(snapshot)
	return {"version":VERSION, "base":base, "index":index,
		"records":records, "order":order, "protected_ids":protected_ids.duplicate(true),
		"source_hash":_normalized_json_hash(raw_source),
		"source_raw_hash":raw_source.sha256_text()}

# Rebuild the original insertion order as well as every actor field. This is
# an entry/rollback primitive; it does not simulate elapsed remote time.
static func thaw(frozen:Variant)->Dictionary:
	if not frozen is Dictionary or frozen.get("version") != VERSION or not frozen.get("base") is Dictionary or not frozen.get("index") is Dictionary or not frozen.get("records") is Dictionary or not frozen.get("order") is Array or not frozen.get("protected_ids") is Dictionary or not frozen.get("source_hash") is String: return {}
	var base:Dictionary = frozen.base
	if not base.get("animals") is Dictionary: return {}
	var index:Dictionary = frozen.index
	var records:Dictionary = frozen.records
	if not index.get("members") is Dictionary or not index.get("protected") is Dictionary or records.size() != index.members.size(): return {}
	var ordered:Dictionary = {}
	for uid in frozen.order:
		if not uid is String or ordered.has(uid): return {}
		if records.has(uid):
			if base.animals.has(uid) or not index.members.has(uid) or not records[uid] is Dictionary: return {}
			ordered[uid] = records[uid]
		elif base.animals.has(uid) and index.protected.has(uid):
			ordered[uid] = base.animals[uid]
		else: return {}
	if ordered.size() != int(index.get("population",-1)) or base.animals.size() + records.size() != ordered.size(): return {}
	var restored:Dictionary = base.duplicate()
	restored.animals = ordered
	# In-memory rollback keeps the original JSON number representation.
	# A journal roundtrip may turn integers into floats, so it still uses
	# the normalized proof. Both branches check the entire restored state.
	var raw_restored:String=JSON.stringify(restored)
	if raw_restored.sha256_text()!=frozen.get("source_raw_hash","") and _normalized_json_hash(raw_restored)!=frozen.source_hash: return {}
	if not valid(restored,index,frozen.protected_ids): return {}
	return restored

## A cohort never takes ownership of a player/quest body or an in-flight
## transaction. Ordinary flyers share the surface habitat and retain
## legal flight/landing jobs. Underground groups use their own cave pool.
static func local_far(w,a:Dictionary)->bool:
	if a.get("player_avatar",false):return false
	if not w.get_meta("local_cohort_policy",false):return true
	if a.has("underground"):
		return a.underground.cave!=w.get_meta("lod_cave_focus","")
	var focus:Vector2i=w.get_meta("lod_motion_focus",Vector2i(-1,-1));var p:Vector2i=w.pos(a.cell)
	# The additional margin bounds a full coarse biological interval.
	# Every candidate and prey rechecks the current camera before work.
	if w.inside(focus) and maxi(absi(p.x-focus.x),absi(p.y-focus.y))<=int(w.get_meta("lod_motion_radius",32))+12:return false
	if w.inside(w.player_obstacle) and w.distance(p,w.player_obstacle)<=40:return false
	return true

static func eligible(w,a:Dictionary)->bool:
	if not local_far(w,a):return false
	# Detailed human owners with a real party must not have their native
	# work decisions consumed by the quiet-rest shortcut.
	if a.get("species_id","")=="HUMAN":return false
	if not a.alive or a.is_egg or a.hp<=0 or a.get("custody","wild")!="wild" or a.has("trainer_id") or a.has("quest_id") or str(a.get("nickname",""))!="" or _has_unresolved_action(a):return false
	if not w.Profiles.mobile(a) or w.Caves.residence(a) or not (w.Motor.ground_actor(a) or w.Profiles.air_support(a)):return false
	if w.Profiles.aquatic_resident(a) and (not w.Entities.Basins.supports(w,a,w.pos(a.cell)) or absf(w.Motor.point3(w,a).z)>0.001):return false
	if w.Birds.dependent(a) or w.duel_of(a.uid)!="" or w.Tribes.on_duty(w,a.uid) or w.Defense.active(a) or w.rampage_ids.has(a.uid) or w.Injury.needs_rest(a) or w.Profiles.larva_ready(a):return false
	for k in ["bird_hunt","bird_home","material_job","skill_research","caught_by","underground","body_shape"]:
		if a.has(k):return false
	if not centered(w,a):return false
	return a.status=="NONE" and (w.Profiles.aquatic_resident(a) or w.Profiles.hunts(a) or w.Profiles.get_profile(a).get("meat_diet","") in ["carnivore","omnivore","scavenger"] or w.Profiles.get_profile(a).get("diet","") in ["grass","tree","seed","flower","fruit","meat","mineral"])

static func centered(w,a:Dictionary)->bool:
	return not a.has("rt_position") or w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)<=0.001

static func cave_eligible(w,a:Dictionary)->bool:
	if not local_far(w,a):return false
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or not w.caves.has(u.get("cave","")) or u.has("motion") or u.has("local_point"):return false
	return a.alive and not a.is_egg and a.hp>0 and a.get("custody","wild")=="wild" and not a.has("trainer_id") and not a.has("quest_id") and str(a.get("nickname",""))=="" and not _has_unresolved_action(a) and not w.Rodents.dependent(a) and not w.Birds.dependent(a) and not w.Injury.needs_rest(a) and w.duel_of(a.uid)=="" and not w.rampage_ids.has(a.uid) and a.status=="NONE"

static func prepare(w)->Dictionary:
	var groups:Dictionary={};var members:Dictionary={};var habitats:Dictionary={};var social:Dictionary=w.Tribes.membership(w)
	var cave_groups:Dictionary={};var cave_members:Dictionary={};var cave_pools:Dictionary={}
	var ids:Array=w.animals.keys();ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if w.cohort_clock_members.has(uid):continue
		if cave_eligible(w,a):
			var cave_id:String=a.underground.cave
			var cave_key:=_group_key(a,str(social.get(uid,"")),cave_id)
			if not cave_groups.has(cave_key):cave_groups[cave_key]={"count":0,"sex":{},"ages":{},"hunger_sum":0.0,"thirst_sum":0.0,"ids":[],"cave":cave_id}
			_aggregate(a,cave_groups[cave_key]);cave_groups[cave_key].ids.append(uid);cave_members[uid]=cave_key
			if not cave_pools.has(cave_id):cave_pools[cave_id]={"groups":[],"mineral_ids":[],"tile_count":-1}
			if not cave_key in cave_pools[cave_id].groups:cave_pools[cave_id].groups.append(cave_key)
			continue
		if not eligible(w,a):continue
		var p:Vector2i=w.pos(a.cell);var sector:=Vector2i(p.x/24,p.y/24)
		var basin:String=w.Entities.Basins.id_at(w,p) if w.Profiles.aquatic_resident(a) else ""
		var hkey:="%d,%d:%s"%[sector.x,sector.y,basin]
		var key:=_group_key(a,str(social.get(uid,"")),hkey)
		if not groups.has(key):groups[key]={"count":0,"sex":{},"ages":{},"hunger_sum":0.0,"thirst_sum":0.0,"ids":[],"habitat":hkey}
		_aggregate(a,groups[key]);groups[key].ids.append(uid);members[uid]=key
		if not habitats.has(hkey):habitats[hkey]={"center":sector*24+Vector2i(12,12),"basin":basin,"groups":[],"pools":{},"attempts":0}
		if not key in habitats[hkey].groups:habitats[hkey].groups.append(key)
	var kernel:=Kernel.plan(w.animals,groups,w.need_factor()) if w.get_meta("remote_group_kernel_enabled",true) else {}
	return {"groups":groups,"members":members,"habitats":habitats,"cave_groups":cave_groups,"cave_members":cave_members,"cave_pools":cave_pools,"minute":w.minute,"travel":{},"travel_seconds":{},"kernel":kernel}

static func grouped_basal(w,a:Dictionary)->bool:
	if not local_far(w,a):return false
	var state:Dictionary=w.remote_cohort_state
	if not w.get_meta("remote_cohort_enabled",false) or state.get("minute",-1)!=w.minute:return false
	var kernel:Dictionary=state.get("kernel",{})
	if kernel.get("members",{}).get(a.uid,"")!=a.species_id:return false
	Kernel.basal(a,kernel.rates[a.species_id],w.basal_energy_factor(a))
	w.remote_group_basal_ticks+=1
	return true

static func quiet_rest(w,a:Dictionary)->bool:
	var state:Dictionary=w.remote_cohort_state
	if not w.get_meta("remote_cohort_enabled",false) or state.get("minute",-1)!=w.minute or not state.get("kernel",{}).get("quiet",{}).has(a.uid):return false
	if not Kernel.quiet_record(a) or not eligible(w,a) or (w.player_perception_enabled and w.inside(w.player_obstacle)):return false
	# Healthy, grounded, unowned residents with no prey tag have no
	# defense, migration or trainer task to dispatch. Preserve the real
	# cave exit reservation and clear the native survival watchdog.
	if w.FoodSearch.watch_progress(w,a) or w.Caves.yield_surface_mouth(w,a):return true
	a.activity="rest";w.Vitals.restore_energy(a,0.45)
	w.remote_cohort_actor_ticks+=1;w.remote_group_rest_ticks+=1
	return true

static func cave_pool(w,a:Dictionary,c:Dictionary)->Dictionary:
	var state:Dictionary=w.remote_cohort_state
	if not w.get_meta("remote_cohort_enabled",false) or state.get("minute",-1)!=w.minute or not state.get("cave_members",{}).has(a.uid) or not cave_eligible(w,a):return {}
	var group:Dictionary=state.cave_groups[state.cave_members[a.uid]]
	if group.cave!=c.id:return {}
	return state.cave_pools[c.id]

static func cave_seep(w,a:Dictionary,c:Dictionary,p:Dictionary)->bool:
	if p.is_empty():return w.Caves.seep_drink(w,a,c)
	var old:float=a.thirst
	var handled:bool=w.Caves.seep_drink(w,a,c)
	if a.thirst<old:w.remote_cohort_meals+=1
	return handled

static func cave_mineral(w,a:Dictionary,c:Dictionary,p:Dictionary)->bool:
	if p.is_empty():return w.Caves.mineral_forage(w,a,c)
	# One shared candidate inventory per cave per biological interval. Each
	# claim reads the live tile stock, so a depleted mineral is never reused.
	if int(p.tile_count)!=c.tiles.size():
		p.mineral_ids=[];p.tile_count=c.tiles.size()
		for key in c.tiles:
			if int(c.tiles[key].get("mineral",0))>0:p.mineral_ids.append(key)
	var old:float=a.hunger
	var handled:bool=w.Caves.mineral_forage(w,a,c,p.mineral_ids)
	if a.hunger<old:w.remote_cohort_meals+=1
	return handled

# All members of a habitat compete for the same actual resource IDs.
# No per-species copy of the food supply; every debit occurs via the
# existing intake owner, and a later member sees the reduced stock.
static func pool(w,h:Dictionary,kind:String)->Array:
	if h.pools.has(kind):return h.pools[kind]
	var ids:Array=[];var center:Vector2i=h.center
	if kind=="water":
		var seen:Dictionary={}
		for q in w.indexed_banks(center,32):
			for id in w.Entities.Basins.bank_owners(w,q):
				if not seen.has(id):seen[id]=true;ids.append(id)
	elif kind=="fruit":
		for k in ["berry","shrub","tree"]:ids.append_array(w.indexed_resource_ids(k,center,32))
	else:ids=w.indexed_resource_ids(kind,center,32)
	ids.sort();h.pools[kind]=ids;return ids

static func available(w,r:Dictionary,kind:String)->int:
	if kind!="fruit":return int(r.stock)
	if r.kind=="berry":return int(r.stock) if w.Entities.Berries.wild_food(w.Entities.Berries.id_of(r)) else 0
	if w.Entities.Berries.is_plant(r) and not w.Entities.Berries.wild_food(w.Entities.Berries.id_of(r)):return 0
	return int(r.get("environment",{}).get("products",{}).get("fruit",0)) if int(r.get("environment",{}).get("health",0))>0 else 0

static func travel(w,a:Dictionary,goal:Vector2i,context:Dictionary={})->bool:
	var here:Vector2i=w.pos(a.cell)
	if w.Profiles.air_support(a):
		if here==goal:return w.SpatialMotion.arrive(w,a,goal) or a.has("rt_space") or a.has("rt_walk")
		w.approach(a,{"id":"","goal":goal},"fly" if w.Profiles.flies(a) else "hover")
		return a.has("rt_space") or a.has("rt_walk") or w.pos(a.cell)!=here
	if here==goal:return true
	var wet:bool=w.Profiles.aquatic_resident(a)
	var shared:bool=w.get_meta("cohort_supply_routes",false)
	if shared and not context.has("blockers"):
		context.blockers=w.ground_blockers(a.uid)
	var blocked:Dictionary=context.blockers if shared else w.ground_blockers(a.uid)
	var path:Array=[]
	if wet:
		if shared and not context.has("water_prior"):context.water_prior=Reach.water_routes(w,here,blocked,24,a)
		path=Reach.path_from(context.water_prior if shared else Reach.water_routes(w,here,blocked,24,a),here,goal)
	else:path=w.route(here,goal,false,blocked)
	if shared:w.set_meta("cohort_supply_route_uses",int(w.get_meta("cohort_supply_route_uses",0))+1)
	if path.is_empty() or path.size()>24:return false
	# Coarse elapsed-time budget: the preceding biological five minutes
	# correspond to eight simulated seconds. Reserve energy and pay every
	# admitted adjacent edge through the actual motor and terrain owner.
	var speed:float=w.Motor.locomotion_speed(w,a,"crawl")*(0.45 if wet else 1.0)
	var accounting:Dictionary=w.remote_cohort_state.get("travel",{})
	var seconds_account:Dictionary=w.remote_cohort_state.get("travel_seconds",{})
	var elapsed:float=float(seconds_account.get(a.uid,0.0))
	var spent:int=int(accounting.get(a.uid,0))
	var budget:int=clampi(floori(speed*float(w.realtime_clock_steps())*w.Motor.DT/32.0)-spent,0,8-spent)
	var moved:=false
	for q in path.slice(0,budget):
		if a.energy<12 or w.distance(w.pos(a.cell),q)!=1:break
		var edge_speed:float=w.Motor.swim_speed(w,a,w.Motor.point(a),Vector2(q-w.pos(a.cell))) if wet else speed
		var duration:float=32.0/maxf(1.0,edge_speed)
		if elapsed+duration>float(w.realtime_clock_steps())*w.Motor.DT:break
		if wet and not w.Entities.Basins.supports(w,a,q):break
		if not w.Motor.move(w,a,Vector2(q)*32.0,false,true,-1.0,[],duration):break
		moved=true;w.remote_cohort_edges+=1;spent+=1;accounting[a.uid]=spent
		elapsed+=duration;seconds_account[a.uid]=elapsed
	if moved:a.activity="swim" if wet else "crawl"
	return moved or w.pos(a.cell)==goal

static func food(w,a:Dictionary,h:Dictionary,kind:String)->bool:
	var here:Vector2i=w.pos(a.cell);var options:Array=[];var context:Dictionary={}
	for id in pool(w,h,kind):
		var r:Dictionary=w.resources.get(id,{})
		if r.is_empty():continue
		var stock:=available(w,r,kind)
		if stock<=0:continue
		var p:Vector2i=w.pos(r.cell)
		if w.distance(here,p)>24:continue
		options.append({"id":id,"distance":w.distance(here,p),"stock":stock})
	for row in Kernel.nearest(options,6):
		var r:Dictionary=w.resources[row.id]
		var p:Vector2i=w.pos(r.cell);var stands:Array=[]
		if kind=="fruit":
			stands=[p];for d in w.DIRS:stands.append(p+d)
		else:stands=w.resource_cells(a,r,w.Profiles.flies(a),24)
		stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		for q in stands.slice(0,4):
			if not w.walkable(q) or q==w.player_obstacle:continue
			if q!=here and not travel(w,a,q,context):continue
			if a.has("rt_space") or a.has("rt_walk"):return true
			if w.pos(a.cell)!=q:return true
			if w.SpatialMotion.airborne(a):
				if w.SpatialMotion.arrive(w,a,q) or a.has("rt_space"):return true
				continue
			var before:float=a.hunger
			var harvested:bool=false
			if kind=="fruit":
				if w.Entities.Berries.is_plant(r):harvested=w.Entities.Berries.harvest_for(w,a,r)
				elif r.kind=="berry":w.Entities.Berries.eat(w,a,r)
				else:w.SpecialFood.ordinary_fruit(w,a,{},1,true)
			else:w.eat(a,kind,{"id":r.id,"goal":q},false)
			if a.hunger<before:w.FoodSearch.fulfilled(a);w.remote_cohort_meals+=1
			if harvested or a.hunger<before or w.FoodSearch.pending(a) or a.has("rt_space") or a.has("rt_walk") or here!=w.pos(a.cell):return true
			# An actual intake callback can alter peer custody or geometry.
			context.clear()
	return false

static func encounter(w,a:Dictionary,h:Dictionary,state:Dictionary)->bool:
	if not w.Birds.hunt_ready(w,a) or not w.optional_due(a,30):return false
	var best:Dictionary={};var value:Dictionary={}
	for key in h.groups:
		for uid in state.groups[key].ids:
			var b:Dictionary=w.animals.get(uid,{})
			if b.is_empty() or not eligible(w,b) or not w.Profiles.prey_for(a,b) or w.Defense.concealed(w,b) or w.SpatialMotion.airborne(b):continue
			var d:int=w.distance(w.pos(a.cell),w.pos(b.cell))
			if d>8 or not w.Birds.Life.seen(w,a,b,w.Birds.Life.hunt_radius(w,a)):continue
			var v:Dictionary=w.Birds.hunt_value(w,a,b,float(d))
			if v.get("viable",false) and (value.is_empty() or v.score>value.score):best=b;value=v
	if best.is_empty():return false
	var here:Vector2i=w.pos(a.cell);var target:Vector2i=w.pos(best.cell)
	if w.distance(here,target)>1:
		var stands:Array=[]
		for d in w.DIRS:
			if w.Entities.Basins.supports(w,a,target+d) if w.Profiles.aquatic_resident(a) else w.walkable(target+d):stands.append(target+d)
		stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		var context:Dictionary={}
		for q in stands:
			if travel(w,a,q,context):break
	if a.has("rt_space") or a.has("rt_walk") or w.distance(w.pos(a.cell),w.pos(best.cell))>1:return true
	if w.SpatialMotion.airborne(a):
		w.SpatialMotion.arrive(w,a,w.pos(a.cell));return true
	# A statistical encounter is not a fake realtime hit receipt. Use the
	# existing risk model, actual remaining stamina and vitality/death owner.
	var cost:float=maxf(1.0,float(value.energy)-float(value.steps)*0.16*w.Profiles.Size.inertia(a,w.Profiles.get_profile(a))*w.movement_energy_factor())
	if a.energy<cost+8.0:return here!=w.pos(a.cell)
	w.Profiles.Size.pay_energy(a,maxf(0.0,float(a.energy)-cost))
	var roll:float=w.rng.randf();var success:bool=roll<float(value.success)
	var injury:float=float(value.injury)*(0.25 if success else 0.75)
	var loss:float=w.Vitals.harm(w,a,injury)
	var prey_loss:float=w.Vitals.harm(w,best,100.0 if success else 15.0*float(value.success))
	if success and best.hp==0 and a.hp>0:
		w.die(best,"predation",a.uid);w.Meat.eat_ground(w,a,best)
		w.remote_cohort_kills+=1
	a.bird_hunt_retry=w.minute+30
	w.event("remote_cohort_encounter",a.uid,{"prey":best.uid,"chance":value.success,"roll":roll,"energy":cost,"predator_loss":loss,"prey_loss":prey_loss,"killed":not best.alive})
	w.remote_cohort_encounters+=1
	return true

static func aquatic_food(w,a:Dictionary,h:Dictionary)->bool:
	if not w.Entities.More.water_food_due(w,a):return false
	var here:Vector2i=w.pos(a.cell)
	var blocked:Dictionary=w.ground_blockers(a.uid)
	var prior:=Reach.water_routes(w,here,blocked,24,a)
	var choices:Array=[]
	for id in pool(w,h,"aquatic"):
		var r:Dictionary=w.resources[id];var q:Vector2i=w.pos(r.cell)
		if not prior.has(q) or r.stock<=0 or r.environment.last_work==w.minute or not w.Entities.More.water_food_compatible(w,a,r):continue
		var path:=Reach.path_from(prior,here,q)
		var gain:float=minf(float(a.hunger),w.Profiles.Size.food_satiation(a,float(r.stock),w.Entities.More.water_food_value(w.Entities.More.water_food_kind(w,r)),w.Profiles.get_profile(a)))
		var cost:float=float(path.size())*0.38*w.Profiles.Size.inertia(a,w.Profiles.get_profile(a))*w.movement_energy_factor()
		if cost+3.0>a.energy or gain<=cost*w.Profiles.Size.EXERTION_HUNGER:continue
		choices.append({"id":id,"goal":q,"score":(gain-cost*w.Profiles.Size.EXERTION_HUNGER)/(1.0+path.size())})
	choices.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
	for row in choices.slice(0,6):
		if row.goal!=here and not travel(w,a,row.goal,{"blockers":blocked,"water_prior":prior}):continue
		if w.pos(a.cell)!=row.goal:return true
		var old:float=a.hunger
		if w.Entities.More.water_contact(w,a,w.Motor.point3(w,a)):
			if a.hunger<old:w.remote_cohort_meals+=1;w.FoodSearch.fulfilled(a)
			return true
		if w.pos(a.cell)!=here:return true
	return false

static func act(w,a:Dictionary,state:Dictionary)->bool:
	if state.get("minute",-1)!=w.minute or not state.get("members",{}).has(a.uid) or not eligible(w,a):return false
	var g:Dictionary=state.groups[state.members[a.uid]];var h:Dictionary=state.habitats[g.habitat]
	w.remote_cohort_actor_ticks+=1
	# Individual physiology, age, injury, and reproduction clocks have
	# already advanced through the native biological owner. Group pressure
	# determines common resource competition, not equalized individual needs.
	if w.SpatialMotion.airborne(a) and (a.energy<22 or a.sleep_pressure>=70 or (a.hunger<30 and a.thirst<60)):
		w.SpatialMotion.arrive(w,a,w.pos(a.cell));return true
	if a.energy<22 or a.sleep_pressure>=70:
		a.activity="sleep";w.Vitals.restore_energy(a,1.5,true);return true
	if a.thirst>=60 and (a.hunger<45 or w.FoodSearch.water_first(w,a)):
		# Water contact and bank reservation retain their specialized owner.
		var old:float=a.thirst
		w.drink(a,{},false)
		if a.thirst<old or w.FoodSearch.pending(a) or a.has("rt_space") or a.has("rt_walk"):return true
		return false
	if w.Profiles.aquatic_resident(a):
		if aquatic_food(w,a,h):return true
		if a.hunger>=30 and (w.Meat.forage(w,a) or encounter(w,a,h,state)):return true
		if a.hunger>=30 or w.Entities.More.water_food_due(w,a):return w.FoodSearch.nutrition_job(w,a)
		a.activity="rest";w.Vitals.restore_energy(a,0.45);return true
	if a.hunger>=30:
		var diet:String=w.Profiles.get_profile(a).diet
		if w.Profiles.hunts(a) and w.Meat.forage(w,a):return true
		if w.Profiles.hunts(a) and encounter(w,a,h,state):return true
		if w.get_meta("local_cohort_allocation",false) and w.get_meta("local_cohort_policy",false) and w.Defense.grounded(a) and not w.Profiles.hunts(a) and diet in ["grass","tree","seed","flower"]:
			# One ordinary habitat decision per rare bucket. Urgent residents
			# and actual travel goals continue through the original owner.
			var ordinary:bool=a.hunger<70 and a.thirst<60 and a.target=="" and not a.get("forage_search",{}).has("goal")
			if ordinary and not w.optional_due(a,15):
				a.activity="rest";w.Vitals.restore_energy(a,0.45)
				w.set_meta("local_cohort_deferred",int(w.get_meta("local_cohort_deferred",0))+1);return true
			if diet in ["grass","tree","seed","flower"] and LocalSupply.feed(w,a,h,diet,pool(w,h,diet)):return true
			if diet=="tree" and w.Profiles.capability(a,"grazes") and LocalSupply.feed(w,a,h,"grass",pool(w,h,"grass")):return true
			if LocalSupply.feed(w,a,h,"fruit",pool(w,h,"fruit")):return true
			# A failed allocation admits one real native expedition, rather
			# than retrying both complete cohort and native searches.
			if w.FoodSearch.nutrition_job(w,a):return true
			if ordinary:a.activity="rest";w.Vitals.restore_energy(a,0.45);return true
		if diet in ["grass","tree","seed","flower"] and food(w,a,h,diet):return true
		if food(w,a,h,"fruit"):return true
		# Specialized food and real migration searches are explicit fallback,
		# never synthetic calories or a frozen starving population.
		if w.FoodSearch.nutrition_job(w,a):return true
	a.activity="rest";w.Vitals.restore_energy(a,0.45)
	return true

static func mate_ready(w,a:Dictionary)->bool:
	return eligible(w,a) and Climate.active(w,a) and w.Courtship.ready(w,a) and a.activity in ["rest","idle","sleep"] and a.courtship_retry<=w.minute

## Demographic opportunity is calculated only in the relevant habitat
## population, then handed to the existing real mate/venue/incubation
## owner. No invented clutch, synthetic parents or direct birth counter.
static func reproduction(w,state:Dictionary)->void:
	if state.get("minute",-1)!=w.minute or w.minute%30!=0:return
	var groups:Dictionary=state.groups;var habitats:Dictionary=state.habitats
	var ordered:Array=groups.keys();ordered.sort()
	for key in ordered:
		var g:Dictionary=groups[key];var h:Dictionary=habitats[g.habitat]
		for uid in g.ids:
			var a:Dictionary=w.animals.get(uid,{})
			if a.is_empty() or not mate_ready(w,a):continue
			var choices:Array=[]
			for other_key in h.groups:
				for bid in groups[other_key].ids:
					if uid==bid:continue
					var b:Dictionary=w.animals.get(bid,{})
					if b.is_empty() or not mate_ready(w,b) or not w.KantoRules.pair_supported(w.kanto_catalog,a,b) or not w.Courtship.Traits.willing(a,b,"courtship") or not w.Courtship.Traits.willing(b,a,"courtship"):continue
					var d:int=w.distance(w.pos(a.cell),w.pos(b.cell))
					if d<=12:choices.append({"uid":bid,"cost":float(d)+w.Reproduction.kinship(a,b)*8.0})
			choices.sort_custom(func(x,y):return x.cost<y.cost if x.cost!=y.cost else x.uid<y.uid)
			for row in choices:
				var b:Dictionary=w.animals[row.uid]
				if w.Courtship.kanto_plan(w,a,b):
					w.remote_cohort_pairings+=1;break
