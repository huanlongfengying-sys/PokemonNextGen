extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## 09–16: records live in world.resources. All stock changes are explicit.
const KINDS=["log","fungus","ore","moss","vine","aquatic","reed","spring"]
const LIMITS={"log":6,"fungus":8,"ore":5,"moss":7,"vine":6,"aquatic":8,"reed":8,"spring":2}
const CAP={"log":36,"fungus":12,"ore":48,"moss":16,"vine":18,"aquatic":16,"reed":24,"spring":32}
const LABEL={"log":"倒木与枯木","fungus":"蘑菇与菌类","ore":"矿脉与晶石","moss":"苔藓与地衣","vine":"藤蔓","aquatic":"水生植物","reed":"芦苇与湿地植物","spring":"泉眼"}
const SOLID=["log","ore","vine"]
const COVER=["reed","moss"]
const FOOD=["fungus","moss","aquatic"]
static func count(w,kind:String)->int:
	var n:=0
	for r in w.resources.values():
		if r.kind==kind: n+=1
	return n
static func limit(w,kind:String,state:Dictionary={})->int:
	var totals:Dictionary=w.totals if state.is_empty() else state
	var factor:=clampi(ceili(float(w.map_width*w.map_height)/18432.0),1,6) if totals.get("natural_landforms_v2",false) else 1
	return int(LIMITS[kind])*factor
static func log_flow(w,kind:String,flow:String,n:int)->void:
	var k:="habitat049_"+kind+"_"+flow
	w.totals[k]=int(w.totals.get(k,0))+n
static func make(w,r:Dictionary)->void:
	var initial:int=clampi(int(r.stock),0,int(CAP[r.kind]))
	r.environment={"variant":0,"age":0,"size":1.0,"health":100.0,"trampled":0,"products":{"branch":0,"wood":0,"fruit":0,"stone":0,"pollen":0,"seed":0},"last_work":-1,"area":0,"pollen_seen":0}
	r.capacity=CAP[r.kind]; r.stock=initial
	if r.kind not in ["aquatic"]: w.Entities.soil_at(w,w.pos(r.cell))
	log_flow(w,r.kind,"created",int(r.stock))
static func near(w,p:Vector2i,kind:String,limit:int)->Dictionary:
	var best:Dictionary={}; var dist:=limit+1
	if w.expanded_formal_kanto and kind!="water":
		for y in range(-limit,limit+1):
			for x in range(-limit,limit+1):
				var q:=p+Vector2i(x,y)
				var d:int=w.distance(p,q)
				if d>=dist or not w.inside(q):continue
				var r:Dictionary=w.resources.get(w.resource_at(q),{})
				if r.get("kind")==kind:best=r;dist=d
		return best
	for r in w.resources.values():
		if r.kind!=kind: continue
		var d:int=w.distance(p,w.pos(r.cell))
		if d<dist: best=r; dist=d
	return best
static func site_ok(w,p:Vector2i,kind:String)->bool:
	if not w.inside(p) or p.x<2 or p.y<2 or p.x>=w.map_width-2 or p.y>=w.map_height-2 or w.resource_at(p)!="" or p==w.player_obstacle or w.Caves.near_portal(w,p,2): return false
	if w.Entities.Heightfield.reserved_public(w,p):return false
	var wet:bool=w.water_cells.has(w.key(p))
	if kind=="aquatic":
		if not wet or w.Entities.water_depth(w,p)!=1: return false
	elif wet or not w.walkable(p): return false
	if w.animals.values().any(func(a):return w.visible_body(a) and (w.distance(w.pos(a.cell),p)<=1 or str(a.get("rt_space",{})).contains(str(w.xy(p))) or a.get("rt_walk",{}).get("cell")==w.xy(p))): return false
	# Protect continuous-motion reservations during a live propagation or
	# legacy save upgrade. No new solid can appear along an active segment.
	if kind in SOLID:
		var center:=Vector2(p)*32.0
		for a in w.animals.values():
			var job:Dictionary=a.get("rt_space",{})
			var route:Array=job.get("route",[])
			for i in range(1,route.size()):
				var from:=Vector2(float(route[i-1][0]),float(route[i-1][1]))
				var to:=Vector2(float(route[i][0]),float(route[i][1]))
				if Geometry2D.get_closest_point_to_segment(center,from,to).distance_to(center)<64.0: return false
			var walk:Dictionary=a.get("rt_walk",{})
			if not walk.is_empty() and w.distance(w.pos(a.cell),p)<=3: return false
	if kind in SOLID and w.DIRS.any(func(d):return not w.walkable(p+d)): return false
	if not near(w,p,kind,2).is_empty(): return false
	match kind:
		"log": return not near(w,p,"tree",4).is_empty()
		"fungus": return not near(w,p,"log",3).is_empty()
		"ore":
			if not near(w,p,"rock",4).is_empty(): return true
			# Legacy formal forests can have no rock resources at all.
			# Mineral deposits may instead form on the mountain's outskirts.
			var cave:Dictionary=w.caves.get(w.Caves.MOUNTAIN_ID,{})
			for e in cave.get("portals",[]):
				var distance:int=w.distance(p,w.pos(e.surface))
				if distance>=3 and distance<=7: return true
			return false
		"moss": return not near(w,p,"rock",3).is_empty() or not near(w,p,"log",3).is_empty()
		"vine": return not near(w,p,"tree",2).is_empty()
		"reed","spring": return w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d)))
	return true
static func install(w)->void:
	if not w.environment_enabled or w.totals.get("habitats049",false): return
	for kind in KINDS:
		var cells:Array[Vector2i]=[]
		for y in range(2,w.HEIGHT-2):
			for x in range(2,w.WIDTH-2): cells.append(Vector2i(x,y))
		cells.sort_custom(func(a,b):return w.Entities.hash_cell(w,a,49+KINDS.find(kind))<w.Entities.hash_cell(w,b,49+KINDS.find(kind)))
		for p in cells:
			if count(w,kind)>=LIMITS[kind]: break
			if not site_ok(w,p,kind): continue
			var id:String=kind+":habitat049_%d_%d"%[p.x,p.y]
			w.add_resource(id,kind,p,int(CAP[kind]))
			if kind=="vine": w.resources[id].host=near(w,p,"tree",2).id
			if kind=="fungus": w.resources[id].host=near(w,p,"log",3).id
			if kind=="spring": w.resources[id].host="water:pond"
	w.totals.habitats049=true
	w._rebuild_geometry()
## Fresh regional generation, by host and shoreline rather than core-map
## quotas. The same stock, propagation and shelter owner remains in use.
static func install_regional(w)->void:
	if not w.totals.get("natural_landforms_v2",false) or w.minute!=0 or not w.animals.is_empty() or w.totals.get("regional_habitats049",false):return
	for kind in ["log","ore","fungus","moss","vine","reed","spring"]:
		var hosts:Array=[]
		if kind in ["reed","spring"]:
			for v in w.water_cells.values():
				var p:Vector2i=w.pos(v)
				if w.DIRS.any(func(d):return not w.water_cells.has(w.key(p+d))):hosts.append(p)
		else:
			for host_kind in (["tree"] if kind in ["log","vine"] else ["rock"] if kind=="ore" else ["log"] if kind=="fungus" else ["log","rock"]):
				for id in w.resource_kind_index.get(host_kind,[]):hosts.append(w.pos(w.resources[id].cell))
		hosts.sort_custom(func(a,b):return w.Entities.hash_cell(w,a,249+KINDS.find(kind))<w.Entities.hash_cell(w,b,249+KINDS.find(kind)))
		var needed:=limit(w,kind)-count(w,kind)
		if w.totals.get("kanto_regional_ecology_v1",false):
			needed=roundi(needed*preload("res://runtime/ecology/ecology_kanto_biomes.gd").abundance(w.get_meta("regional_climate",{}).get("biome",""),kind))
		for center:Vector2i in hosts:
			if needed<=0:break
			if kind=="ore" and w.Entities.Heightfield.height(w,center)<24 and not w.totals.get("kanto_regional_ecology_v1",false):continue
			var placed:=false
			for radius in range(1,3 if kind in ["vine","reed","spring"] else 4):
				for d:Vector2i in w.DIRS:
					var p:=center+d*radius
					if kind!="ore" and w.Entities.Heightfield.rocky(w,p):continue
					if not site_ok(w,p,kind):continue
					var host_id:=""
					if kind=="vine":host_id=near(w,p,"tree",2).get("id","")
					elif kind=="fungus":host_id=near(w,p,"log",3).get("id","")
					elif kind=="spring":
						for step:Vector2i in w.DIRS:
							host_id=w.Entities.Basins.id_at(w,p+step)
							if host_id!="":break
					if kind in ["vine","fungus","spring"] and host_id=="":continue
					var id:String=kind+":habitat049_%d_%d"%[p.x,p.y]
					if kind=="ore" and w.totals.get("kanto_regional_ecology_v1",false):id+=":"+preload("res://runtime/ecology/ecology_kanto_biomes.gd").mineral(w.get_meta("regional_climate",{}).get("biome",""),p)
					w.add_resource(id,kind,p,int(CAP[kind]))
					if host_id!="":w.resources[id].host=host_id
					needed-=1;placed=true;break
				if placed:break
	w.totals.regional_habitats049=true
	w._rebuild_geometry()
static func geometry(r:Dictionary)->Vector2:
	var size:Vector2={"log":Vector2(48,19.5),"fungus":Vector2(18.76,34),"ore":Vector2(24.62,40),"moss":Vector2(28,26.19),"vine":Vector2(20,48),"aquatic":Vector2(29,29),"reed":Vector2(32,48),"spring":Vector2(32,32)}[r.kind]
	return size
static func aquatic_limit(w,water:Dictionary)->int:
	return maxi(int(LIMITS.aquatic),ceili(float(water.size())/8.0)) if w.expanded_formal_kanto else int(LIMITS.aquatic)
static func water_producer_sites(w,fresh:bool)->Array:
	var visited:Dictionary={}
	var planned:Dictionary={};var sites:Array=[]
	var wet:Array[Vector2i]=[]
	for cell in w.water_cells.values(): wet.append(w.pos(cell))
	wet.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	var available:int=mini(aquatic_limit(w,w.water_cells),int(w.get_meta("water_producer_budget",2147483647)))-count(w,"aquatic")
	for origin in wet:
		if visited.has(origin): continue
		var basin:Array[Vector2i]=[origin]; visited[origin]=true
		var shore:Array[Vector2i]=[]; var cursor:=0; var existing:=0
		while cursor<basin.size():
			var p:Vector2i=basin[cursor]; cursor+=1
			var edge:=false
			for d in w.DIRS:
				var q:Vector2i=p+d
				if w.water_cells.has(w.key(q)):
					if not visited.has(q): visited[q]=true; basin.append(q)
				elif w.walkable(q): edge=true
			if w.resources.get(w.resource_at(p),{}).get("kind","")=="aquatic": existing+=1
			if edge: shore.append(p)
		var target:=ceili(float(shore.size())/4.0)
		shore.sort_custom(func(a,b):return w.Entities.hash_cell(w,a,149)<w.Entities.hash_cell(w,b,149))
		for p in shore:
			if available<=0 or existing>=target: break
			if w.resource_at(p)!="" or w.Caves.near_portal(w,p,2): continue
			var near_plant:=false
			for y in range(-2,3):
				for x in range(-2,3):
					if absi(x)+absi(y)>2: continue
					if planned.has(p+Vector2i(x,y)) or w.resources.get(w.resource_at(p+Vector2i(x,y)),{}).get("kind","")=="aquatic": near_plant=true; break
				if near_plant: break
			if near_plant: continue
			if not fresh and w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=1): continue
			planned[p]=true;sites.append(p)
			existing+=1; available-=1
		# Open ocean has no riverbank. Use spaced pelagic patches with the
		# same finite aquatic owner, not a second offshore food inventory.
		if w.get_meta("regional_climate",{}).get("geography",false) and w.Entities.Basins.medium(w,origin)=="marine":
			var pelagic:=mini(available,ceili(float(basin.size())/64.0))
			var candidates:Array[Vector2i]=[]
			for p in basin:
				if p.x%5==2 and p.y%5==2:candidates.append(p)
			# Spatially distribute the finite initial biomass rather than
			# exhaust the budget near the first BFS origin.
			candidates.sort_custom(func(a,b):return w.Entities.hash_cell(w,a,177)<w.Entities.hash_cell(w,b,177))
			for p in candidates:
				if pelagic<=0:break
				if w.resource_at(p)!="" or planned.has(p):continue
				planned[p]=true;sites.append(p);pelagic-=1;available-=1
	return sites
static func install_water_producers(w,fresh:bool)->void:
	# Same candidate policy, evaluated without mutating the terrain/stock.
	if not w.expanded_formal_kanto or not w.environment_enabled or w.totals.get("aquatic_basins_v1",false):return
	for p in water_producer_sites(w,fresh):
		w.add_resource("aquatic:habitat049_%d_%d"%[p.x,p.y],"aquatic",p,int(CAP.aquatic) if fresh else 0)
	w.totals.aquatic_basins_v1=true
## All four niches share the original aquatic stock/IDs and conservation
## counters. Classification is deterministic, including on legacy saves.
## No extra initial biomass, periodic refill, or parallel resource ledger.
static func water_food_kind(w,r:Dictionary)->String:
	if r.get("kind","")!="aquatic":return ""
	if not w.expanded_formal_kanto:return "plant"
	return water_food_at(int(w.rng.seed),w.pos(r.cell),w.water_cells,w.totals.get("world_geography_v3",false))
static func water_food_at(seed_value:int,p:Vector2i,water:Dictionary,modern:bool)->String:
	var h:=posmod(p.x*73856093+p.y*19349663+posmod(seed_value,65521)*83492791+173*971,2147483629)%10
	if modern and [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN].all(func(d):return water.has("%d,%d"%[p.x+d.x*4,p.y+d.y*4])):
		return "algae" if h<4 else "plankton" if h<8 else "benthos"
	return "plant" if h<4 else "algae" if h<7 else "plankton" if h<9 else "benthos"
static func water_diet(w,a:Dictionary)->Array:
	var p:Dictionary=w.Profiles.get_profile(a)
	if not w.Profiles.aquatic_resident(a):return []
	if not w.expanded_formal_kanto:return ["plant"] if p.get("diet","")=="grass" else []
	return water_diet_for_profile(p)
static func water_diet_for_profile(p:Dictionary)->Array:
	if p.get("body","")!="aquatic" or int(p.get("swim_depth",0))<=0:return []
	match str(p.get("tribe_family","")):
		"shellder","omanyte":return ["algae","plankton","benthos"]
		"horsea","tentacool":return ["plankton","benthos"]
		"kabuto","krabby","staryu":return ["benthos","plankton"]+(["plant","algae"] if p.get("diet","")=="grass" else [])
		"magikarp","poliwag","goldeen":
			if p.get("diet","")=="grass":return ["plant","algae","plankton"]
	return ["plant","algae"] if p.get("diet","")=="grass" else []
static func water_food_compatible(w,a:Dictionary,r:Dictionary)->bool:
	return water_food_kind(w,r) in water_diet(w,a) and w.Entities.Basins.supports(w,a,w.pos(r.cell))
## Common nutritional units. Trophic conversion still loses useful
## energy: 2 primary units x4 -> 1 plankton unit x6 or benthos unit x7.
static func water_food_value(kind:String)->float:
	return {"plant":4.0,"algae":4.0,"plankton":6.0,"benthos":7.0}.get(kind,4.0)
static func water_food_due(w,a:Dictionary)->bool:
	if water_diet(w,a).is_empty():return false
	if not w.expanded_formal_kanto:return a.hunger>=45
	# Sparse patches can provide less than one ordinary meal to a large
	# animal. Start collecting while healthy, rather than at starvation.
	return a.hunger>=clampf(45.0-5.0*w.Profiles.Size.food_demand(a,w.Profiles.get_profile(a)),18.0,40.0)
static func water_food_choice(w,a:Dictionary,prior:Dictionary)->Array:
	var here:Vector2i=w.pos(a.cell);var profile:Dictionary=w.Profiles.get_profile(a)
	var choices:Array=[]
	# The route map is still the authority for connectivity. Visit only
	# actual food records, not every traversable water tile in that map.
	for id in w.resource_kind_index.get("aquatic",[]):
		var food:Dictionary=w.resources.get(id,{})
		if food.is_empty():continue
		var q:Vector2i=w.pos(food.cell)
		if not prior.has(q) or w.resource_at(q)!=id or w.FoodSearch.rejected(w,a,id,q):continue
		if food.get("kind","")!="aquatic" or food.stock<=0 or food.environment.last_work==w.minute or not water_food_compatible(w,a,food):continue
		var path:=Reach.path_from(prior,here,q)
		var gain:float=minf(float(a.hunger),w.Profiles.Size.food_gain(a,int(food.stock),water_food_value(water_food_kind(w,food)),profile))
		var cost:float=float(path.size())*0.38*w.Profiles.Size.inertia(a,profile)*w.movement_energy_factor()
		if cost+3.0>float(a.energy):continue
		var speed:float=maxf(8.0,w.Motor.locomotion_speed(w,a,"crawl")*0.45)
		var biological_ticks:float=float(path.size())*32.0/speed/maxf(w.Motor.DT,float(w.realtime_clock_steps())*w.Motor.DT)
		var net:float=gain-cost*w.Profiles.Size.EXERTION_HUNGER-biological_ticks*w.Profiles.Size.hunger_step(profile)
		if net<=0.0:continue
		var score:float=net/(1.0+float(path.size())*0.10)
		if food.id==a.target:score*=1.1
		choices.append({"id":food.id,"path":path,"score":score,"goal":q})
	choices.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
	return choices
static func forage_water(w,a:Dictionary)->bool:
	if not water_food_due(w,a) or a.has("rt_walk") or a.has("rt_space"):return false
	var here:Vector2i=w.pos(a.cell)
	var r:Dictionary=w.resources.get(w.resource_at(here),{})
	if r.get("kind","")=="aquatic" and water_contact(w,a,w.Motor.point3(w,a)): return true
	var cached:Dictionary=w.journey_paths.get(a.uid,{})
	if cached.get("action","")=="water_food" and cached.get("resource","")==a.target and w.resources.has(a.target):
		var food:Dictionary=w.resources[a.target]
		var points:Array=cached.points;var cursor:int=cached.cursor
		var profile:Dictionary=w.Profiles.get_profile(a)
		var remaining:int=maxi(0,points.size()-cursor)
		var cost:float=float(remaining)*0.38*w.Profiles.Size.inertia(a,profile)*w.movement_energy_factor()
		var ticks:float=float(remaining)*32.0/maxf(8.0,w.Motor.locomotion_speed(w,a,"crawl")*0.45)/maxf(w.Motor.DT,float(w.realtime_clock_steps())*w.Motor.DT)
		var gain:float=minf(float(a.hunger),w.Profiles.Size.food_gain(a,int(food.stock),water_food_value(water_food_kind(w,food)),profile))
		if cost+3.0<=float(a.energy) and gain>cost*w.Profiles.Size.EXERTION_HUNGER+ticks*w.Profiles.Size.hunger_step(profile) and food.stock>0 and water_food_compatible(w,a,food) and cached.get("source",food.cell)==food.cell and w.advance_route(a,cached,"swim"):
			return true
		w.journey_paths.erase(a.uid)
	var prior:=Reach.water_routes(w,here,w.ground_blockers(a.uid),56 if a.hunger>=65 else 24,a)
	for choice in water_food_choice(w,a,prior).slice(0,8):
		if not choice.path.is_empty() and w.Motor.queue_ground(w,a,choice.path[0],"swim"):
			a.target=choice.id;w.remember_route(a,choice.path,{"resource":choice.id,"source":w.resources[choice.id].cell.duplicate(),"action":"water_food"});return true
		if not choice.path.is_empty():w.FoodSearch.reject(w,a,choice.id,choice.goal,"aquatic_route_contact")
	return false

## Trophic conversion uses actual nearby, connected producer biomass.
## 2 input units -> 1 microfauna unit; the remaining unit is metabolic loss.
static func grow_microfauna(w,r:Dictionary)->bool:
	var kind:=water_food_kind(w,r)
	if kind not in ["plankton","benthos"] or r.stock>=r.capacity:return false
	var here:Vector2i=w.pos(r.cell)
	# Filter the finite local donor candidates before pathfinding. Search
	# terminates at the first reachable donor in the original BFS order.
	# Empty/depleted niches do not build a reachability map every hour.
	var open:bool=w.water_cells.size()==w.map_width*w.map_height
	var allowed:Array=["algae","plant"] if kind=="plankton" else ["algae","plant","plankton"]
	var goals:Array=[]
	# Native spatial sections already own the geometry index. Detached
	# worlds without that index retain the cheap bounded diamond scan.
	if "resource_sections" in w and w.get("regional_resource_enabled"):
		for id in w.indexed_resource_ids("aquatic",here,6):
			var source:Dictionary=w.resources.get(id,{})
			if source.get("kind","")!="aquatic" or source.id==r.id or source.stock<3:continue
			var q:Vector2i=w.pos(source.cell)
			if w.distance(here,q)<=6 and w.resource_at(q)==id and water_food_kind(w,source) in allowed:goals.append(q)
		# Preserve the original diamond enumeration for equal distances.
		goals.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	else:
		for dy in range(-6,7):
			for dx in range(-6+absi(dy),7-absi(dy)):
				var q:=here+Vector2i(dx,dy)
				var source:Dictionary=w.resources.get(w.resource_at(q),{})
				if source.get("kind","")!="aquatic" or source.id==r.id or source.stock<3:continue
				if water_food_kind(w,source) in allowed:goals.append(q)
	if goals.is_empty():return false
	var candidates:Array=[]
	if open:
		candidates=goals
		candidates.sort_custom(func(a,b):return w.distance(here,a)<w.distance(here,b))
	else:
		var routes:=Reach.search(w,here,6,{},true,{},goals,Callable(),true)
		var target_set:Dictionary={}
		for q in goals:target_set[q]=true
		for q in routes:
			if target_set.has(q):candidates.append(q);break
	for q in candidates:
		var source:Dictionary=w.resources.get(w.resource_at(q),{})
		if open and Reach.water_path(w,here,q,{},6).is_empty():continue
		source.stock-=2;r.stock+=1
		log_flow(w,"aquatic","converted",2);log_flow(w,"aquatic","grown",1)
		w.event("aquatic_trophic_conversion","",{"source":source.id,"resource":r.id,"input":2,"output":1,"food_kind":kind})
		return true
	return false
static func trunk(r:Dictionary)->Vector3:
	var s:=geometry(r)
	return Vector3(minf(16.0,s.x*0.5),8,s.y*0.5)
static func wood_to_soil(w,r:Dictionary)->void:
	var s:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
	if not s.is_empty(): s.fertility=mini(100,int(s.fertility)+2)
static func propagate(w)->void:
	# Finite seeds/spores debited from a mature parent; only safe sites.
	if w.minute%1440!=0: return
	var changed:=false
	for kind in ["fungus","moss","vine","aquatic","reed"]:
		if count(w,kind)>=(aquatic_limit(w,w.water_cells) if kind=="aquatic" else limit(w,kind))+3: continue
		var ids:Array=w.resources.keys(); ids.sort()
		for id in ids:
			var r:Dictionary=w.resources[id]
			if r.kind!=kind or r.stock<r.capacity or int(r.environment.age)<2880: continue
			var established:=false
			for d in [Vector2i(3,0),Vector2i(-3,0),Vector2i(0,3),Vector2i(0,-3),Vector2i(2,1),Vector2i(-2,-1)]:
				var p:Vector2i=w.pos(r.cell)+d
				if not site_ok(w,p,kind): continue
				var child:String=kind+":habitat049_%d_%d"%[p.x,p.y]
				if w.resources.has(child): continue
				r.stock-=2; log_flow(w,kind,"used",2)
				w.add_resource(child,kind,p,2)
				var young:Dictionary=w.resources[child]
				if kind=="vine": young.host=near(w,p,"tree",2).id
				if kind=="fungus": young.host=near(w,p,"log",3).id
				w.event("habitat_propagated","",{"resource":child,"parent":id,"amount":2})
				established=true;changed=true
				break
			if established: break
	if changed:w._rebuild_geometry()
# Native and detached worlds execute the same ordered resource transaction.
# Freeze membership for this hour; no additional ecological clock exists.
static func hourly_host_busy(w,id:String,hosts:Variant)->bool:
	if hosts is Dictionary:return hosts.has(id)
	return w.animals.values().any(func(a):return a.get("rt_space",{}).get("host","")==id)
static func hourly(w)->void:
	var state:Dictionary={}
	while not advance_hourly(w,state):pass
static func advance_hourly(w,state:Dictionary)->bool:
	if not w.totals.get("habitats049",false):return true
	if state.is_empty():
		if w.totals.get("world_geography_v3",false):marine_nutrients(w)
		var hosts:Variant=null
		if w.get_meta("exact_more_hourly_hosts",true):
			hosts={}
			for a in w.animals.values():
				var id:String=a.get("rt_space",{}).get("host","")
				if id!="":hosts[id]=true
		var rows:Array=[]
		for r in w.resources.values():
			if r.kind in KINDS:rows.append(r)
		state.merge({"rows":rows,"cursor":0,"hosts":hosts})
	for i in range(32):
		if state.cursor>=state.rows.size():
			propagate(w);state.clear();return true
		var r:Dictionary=state.rows[state.cursor];state.cursor+=1
		hourly_one(w,r,state.hosts)
	return false
static func hourly_one(w,r:Dictionary,hosts:Variant)->void:
	if r.kind not in KINDS:return
	var e:Dictionary=r.environment; e.age+=60
	var p:Vector2i=w.pos(r.cell)
	var s:Dictionary=w.Entities.soil_at(w,p)
	var before:int=r.stock
	if r.kind in SOLID and hourly_host_busy(w,r.id,hosts):return
	match r.kind:
		"log":
			if w.minute%1440==0 and r.stock>0:
				r.stock-=1
				wood_to_soil(w,r)
				log_flow(w,r.kind,"decayed",1)
		"fungus":
			var host:Dictionary=w.resources.get(r.host,{})
			if not s.is_empty() and s.moisture>=30 and host.get("stock",0)>0 and r.stock<r.capacity and w.minute%360==0:
				if hourly_host_busy(w,host.id,hosts):return
				host.stock-=1; r.stock+=1
				log_flow(w,"log","converted",1); log_flow(w,"fungus","grown",1)
				if host.stock==0:
					host.environment.health=0.0; w.Entities.refresh_resource_geometry(w,host)
			elif (s.is_empty() or s.moisture<15) and r.stock>0 and w.minute%360==0:
				r.stock-=1; log_flow(w,r.kind,"decayed",1)
		"moss","vine","reed":
			if w.minute%360==0 and not s.is_empty() and s.moisture>=30 and s.fertility>=15 and r.stock<r.capacity and (r.kind!="vine" or r.stock>0):
				if r.kind!="vine" or w.resources.get(r.host,{}).get("environment",{}).get("health",0)>0:
					r.stock+=1; s.fertility-=1; log_flow(w,r.kind,"grown",1)
			if w.minute%360==0 and r.stock>0 and (s.is_empty() or s.moisture<15 or (r.kind=="vine" and w.resources.get(r.host,{}).get("environment",{}).get("health",0)<=0)):
				r.stock-=1; log_flow(w,r.kind,"decayed",1)
		"aquatic":
			if w.minute%(60 if w.expanded_formal_kanto else 360)==0 and w.Entities.liquid_at(w,p) and r.stock<r.capacity:
				if water_food_kind(w,r) in ["plankton","benthos"]:
					grow_microfauna(w,r);return
				if w.totals.get("world_geography_v3",false) and w.Entities.Basins.medium(w,p)=="marine":
					marine_primary(w,r,p);return
				# Shore runoff pays the nutrient cost of submerged growth.
				# The rooted water cell has no soil of its own.
				for d in w.DIRS:
					var bank:Vector2i=p+Vector2i(d)
					if not w.walkable(bank): continue
					var substrate:Dictionary=w.Entities.soil_at(w,bank)
					if substrate.is_empty() or int(substrate.fertility)<=0: continue
					substrate.fertility=int(substrate.fertility)-1
					w.totals.soil_growth_nutrient_spent=int(w.totals.get("soil_growth_nutrient_spent",0))+1
					r.stock+=1; log_flow(w,r.kind,"grown",1)
					break
		"spring":
			var input:=mini(2,int(r.capacity)-int(r.stock))
			r.stock+=input; log_flow(w,r.kind,"grown",input)
			var pond:Dictionary=w.resources.get(r.host,{})
			if not pond.is_empty():
				var flow:=mini(2,mini(int(r.stock),int(pond.capacity)-int(pond.stock)))
				r.stock-=flow; pond.stock+=flow
				log_flow(w,r.kind,"converted",flow)
				w.totals.water_growth=int(w.totals.get("water_growth",0))+flow
		"ore": pass
	if r.kind in SOLID and before>0 and r.stock==0:
		e.health=0.0; w.Entities.refresh_resource_geometry(w,r)
## Dissolved nutrients belong to the existing marine basin. A bounded daily
## upwelling input is recorded separately from photosynthetic biomass.
## Both native and dormant ecology invoke this same hourly transaction.
static func marine_nutrients(w)->void:
	for row in w.Entities.Basins.rows(w):
		var e:Dictionary=row.environment
		if e.get("water_medium")!="marine":continue
		var capacity:=maxi(1,int(e.area)/4)
		if not e.has("marine_nutrient"):
			e.marine_nutrient=capacity
			w.totals.marine_nutrient_input=int(w.totals.get("marine_nutrient_input",0))+capacity
		if w.minute%1440==0 and int(e.get("marine_nutrient_day",-1))!=int(w.minute/1440):
			var input:=mini(capacity-int(e.marine_nutrient),marine_daily_input(int(e.area)))
			e.marine_nutrient+=input;e.marine_nutrient_day=int(w.minute/1440)
			w.totals.marine_nutrient_input=int(w.totals.get("marine_nutrient_input",0))+input
static func marine_daily_input(area:int)->int:
	return maxi(1,area/16)
static func recycle_marine(w,p:Vector2i,amount:int)->int:
	if not w.totals.get("world_geography_v3",false) or amount<1000 or not w.Entities.liquid_at(w,p):return 0
	var basin:Dictionary=w.Entities.Basins.at(w,p)
	var e:Dictionary=basin.get("environment",{})
	if e.get("water_medium")!="marine":return 0
	var capacity:=maxi(1,int(e.area)/4)
	if not e.has("marine_nutrient"):
		e.marine_nutrient=capacity
		w.totals.marine_nutrient_input=int(w.totals.get("marine_nutrient_input",0))+capacity
	var n:=mini(amount/1000,capacity-int(e.marine_nutrient))
	if n<=0:return 0
	e.marine_nutrient+=n
	w.totals.marine_nutrient_input=int(w.totals.get("marine_nutrient_input",0))+n
	w.totals.marine_nutrient_recycled=int(w.totals.get("marine_nutrient_recycled",0))+n
	return n*1000
static func marine_primary(w,r:Dictionary,p:Vector2i)->bool:
	var light:float=w.Entities.Climate.light(w)
	if r.stock>=r.capacity or light<0.15:return false
	var basin:Dictionary=w.Entities.Basins.at(w,p)
	var e:Dictionary=basin.get("environment",{})
	if e.get("water_medium")!="marine" or int(e.get("marine_nutrient",0))<1:return false
	# Pelagic patches represent a real sunlit catchment. Irradiance governs
	# productivity rather than treating cloudy dawn and noon identically.
	# Every extra biomass unit still consumes one existing nutrient unit.
	var n:=mini(ceili(light*2.0),mini(int(r.capacity)-int(r.stock),int(e.marine_nutrient)))
	e.marine_nutrient-=n;r.stock+=n
	w.totals.marine_nutrient_used=int(w.totals.get("marine_nutrient_used",0))+n
	log_flow(w,"aquatic","grown",n)
	return true
static func water_contact(w,a:Dictionary,point:Vector3)->bool:
	# Water contact uses the actual moving body, not the stale logical cell.
	var resident:bool=not water_diet(w,a).is_empty()
	if not resident and not w.Profiles.rodent(a): return false
	if (not water_food_due(w,a) if resident else a.hunger<30) or a.hp<=0 or point.z!=0.0 or (not resident and a.get("rt_space",{}).get("action") not in ["swim","water_dive"]): return false
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.Motor.point3(w,a).distance_to(point)>0.001: return false
	var p:=Vector2i(roundi(point.x/32.0),roundi(point.y/32.0))
	if point.distance_to(Vector3(p.x*32,p.y*32,0))>8.0 or (resident and w.pos(a.cell)!=p): return false
	var r:Dictionary=w.resources.get(w.resource_at(p),{})
	if r.get("kind")!="aquatic" or r.stock<=0 or r.environment.last_work==w.minute or not w.Entities.liquid_at(w,p): return false
	if resident and not water_food_compatible(w,a,r):return false
	if not resident and water_food_kind(w,r) not in ["plant","algae"]:return false
	var activity:String=a.activity
	var amount:int=w.SpecialFood.ordinary_debit(w,a,r,"aquatic",2147483647 if resident else 1)
	if amount<=0:return false
	r.environment.last_work=w.minute
	if not resident:a.activity=activity
	w.event("aquatic_grazed",a.uid,{"resource":r.id,"point":[point.x,point.y,point.z],"amount":amount,"food_kind":water_food_kind(w,r)})
	# Swimming rodents retain the physical swim action; stationary aquatic
	# feeders reuse the ordinary paid leaf animation, not a fabricated pose.
	if resident: w.event("eat_leaf",a.uid,{"resource":r.id,"amount":amount,"source_kind":"aquatic"})
	return true
static func can_use(w,a:Dictionary,r:Dictionary)->bool:
	return not a.has("underground") and w.Entities.reachable(w,a,r) and a.attached=="" and a.energy>=10 and r.stock>0 and r.environment.last_work!=w.minute and w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)<0.01
static func material_kind(r:Dictionary)->String:
	return {"log":"wood","ore":"stone","vine":"branch","reed":"branch"}.get(r.get("kind"),"")
static func take_material(w,a:Dictionary,r:Dictionary,kind:String,amount:int)->bool:
	if not can_use(w,a,r):return false
	return material_debit(w,a,r,kind,amount)
## Contact and time are proved by the caller; this owns finite stock.
static func material_debit(w,a:Dictionary,r:Dictionary,kind:String,amount:int)->bool:
	if material_kind(r)!=kind or amount<=0 or r.stock<amount or r.environment.last_work==w.minute or not w.resources.has(r.id) or not is_same(w.resources[r.id],r):return false
	if r.kind in SOLID and w.animals.values().any(func(b):return b.get("rt_space",{}).get("host","")==r.id): return false
	r.stock-=amount; log_flow(w,r.kind,"used",amount); r.environment.last_work=w.minute
	if r.kind in SOLID and r.stock==0: r.environment.health=0.0; w.Entities.refresh_resource_geometry(w,r)
	w.event("habitat_work",a.uid,{"resource":r.id,"action":"gather","amount":amount})
	return true
static func work(w,a:Dictionary,r:Dictionary,action:String)->bool:
	if r.kind not in KINDS or not can_use(w,a,r): return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var amount:=1
	match action:
		"eat":
			if not ((r.kind=="fungus" and w.Profiles.rodent(a)) or (r.kind=="moss" and profile.diet=="tree")): return false
			amount=mini(int(r.stock),w.Profiles.Size.food_meal(a,5.0,profile))
			a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.food_satiation(a,amount,5.0,profile))
			a.activity="eat_seed" if r.kind=="fungus" else "eat_leaf"
			w.Experience.nutrition(w,a,"seed" if r.kind=="fungus" else "leaf",float(amount)/w.Profiles.Size.demand(a,profile))
		"drink":
			if r.kind!="spring": return false
			amount=mini(int(r.stock),w.Profiles.Size.meal(a,5,profile))
			a.thirst=maxf(0.0,float(a.thirst)-w.Profiles.Size.satiation(a,amount,12.0,profile))
			a.activity="drink"
			w.Experience.nutrition(w,a,"water",float(amount)/w.Profiles.Size.demand(a,profile))
		"gather":
			if not w.Profiles.rodent(a) or r.kind not in ["log","ore","vine","reed"]: return false
			return w.Materials.pick(w,a,r,material_kind(r),1)
		"rest":
			var thermal_bath:bool=r.kind=="spring" and int(r.environment.variant)==1 and w.pos(a.cell)==w.pos(r.cell)
			if (r.kind not in ["log","moss","reed"] and not thermal_bath) or a.hunger>=45 or a.thirst>=45: return false
			if thermal_bath:
				r.stock-=1;log_flow(w,r.kind,"used",1)
				a.cleanliness=minf(100.0,float(a.cleanliness)+6.0)
				a.stress=maxf(0.0,float(a.stress)-4.0)
				a.activity="groom"
			else:a.activity="rest"
			# The same finite site supports rest only while its real stock remains.
			# A solid log is approached from a neighbouring walkable cell.
			w.Vitals.restore_energy(a,1.0)
			r.environment.last_work=w.minute
			w.event("habitat_rest",a.uid,{"resource":r.id})
			return true
		_: return false
	r.stock-=amount; log_flow(w,r.kind,"used",amount); r.environment.last_work=w.minute
	var d:Vector2i=w.pos(r.cell)-w.pos(a.cell)
	if d!=Vector2i.ZERO: a.direction=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.5))
	if r.kind in SOLID and r.stock==0: r.environment.health=0.0; w.Entities.refresh_resource_geometry(w,r)
	w.event("habitat_work",a.uid,{"resource":r.id,"action":action,"amount":amount})
	if action in ["eat","drink"]:
		w.event(a.activity,a.uid,{"resource":r.id,"amount":amount,"source_kind":r.kind})
	return true
## Reuse the existing navigation and resource owner. No simulated food credit,
## saved route ledger or new stock. Ground foragers re-evaluate after each edge.
const FORAGE_RADIUS:=6
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
static func forage_target(w,a:Dictionary,kind:String)->Dictionary:
	if kind not in ["fungus","moss","spring"]: return {}
	var start:Vector2i=w.pos(a.cell)
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if w.spatial_motion_enabled: blocked.merge(w.SpatialMotion.ground_mask(w,a),true)
	var distances:=Reach.distances(w,start,FORAGE_RADIUS,blocked)
	var candidates:Array=[]
	for r in w.resources.values():
		if r.kind!=kind or r.stock<=0 or r.environment.last_work==w.minute: continue
		var root:Vector2i=w.pos(r.cell)
		if w.distance(start,root)>FORAGE_RADIUS+1: continue
		for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var goal:Vector2i=root+d
			if goal==w.player_obstacle or not w.walkable(goal) or (goal!=start and blocked.has(w.key(goal))): continue
			if not distances.has(goal): continue
			candidates.append({"id":r.id,"goal":goal,"distance":int(distances[goal])})
	candidates.sort_custom(func(x,y):
		if x.distance!=y.distance: return x.distance<y.distance
		if x.id!=y.id: return x.id<y.id
		return w.key(x.goal)<w.key(y.goal))
	return {} if candidates.is_empty() else candidates[0]
static func seek_forage(w,a:Dictionary)->bool:
	if not w.environment_enabled or not w.Profiles.mobile(a) or w.Profiles.flies(a) or a.attached!="" or a.has("underground") or a.has("rt_air") or a.has("rt_walk") or a.has("rt_space") or a.energy<20 or w.duel_of(a.uid)!="" or w.Defense.active(a): return false
	if a.play_partner!="" or a.leisure_id!="" or not a.courtship.is_empty() or w.Tribes.on_duty(w,a.uid) or a.has("cave_food") or a.has("material_carry"): return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var food:bool=a.hunger>=45 and (w.Profiles.rodent(a) or profile.diet=="tree")
	var water:bool=a.thirst>=60
	if not food and not water: return false
	var drink_first:bool=water and (not food or (95.0-float(a.thirst))/0.22<=(95.0-float(a.hunger))/maxf(0.01,w.Profiles.Size.hunger_step(profile)))
	var kind:String="spring" if drink_first else "fungus" if w.Profiles.rodent(a) else "moss"
	var t:=forage_target(w,a,kind)
	if t.is_empty(): return false
	# Existing primary diet remains preferred unless the alternate reachable
	# resource is closer (or the primary is unavailable). Do not chase every
	# new entity across the map or displace urgent ordinary survival.
	var primary:Dictionary=w.nearest(a,"water" if drink_first else str(profile.diet))
	if not primary.is_empty() and int(t.distance)>=int(primary.distance): return false
	var before:Vector2i=w.pos(a.cell)
	if w.approach(a,t,"crawl"):
		return work(w,a,w.resources[t.id],"drink" if drink_first else "eat")
	return a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)!=before

static func seek_shelter(w,a:Dictionary)->bool:
	if not w.environment_enabled or not w.Profiles.mobile(a) or w.Profiles.flies(a) or a.attached!="" or a.has("underground") or a.has("rt_air") or a.has("rt_walk") or a.has("rt_space") or a.energy<10 or a.energy>=35 or a.hunger>=45 or a.thirst>=45 or w.duel_of(a.uid)!="" or w.Defense.active(a): return false
	if a.play_partner!="" or a.leisure_id!="" or not a.courtship.is_empty() or w.Tribes.on_duty(w,a.uid) or a.has("cave_food") or a.has("material_carry") or a.has("material_job"): return false
	var start:Vector2i=w.pos(a.cell)
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if w.spatial_motion_enabled: blocked.merge(w.SpatialMotion.ground_mask(w,a),true)
	var distances:=Reach.distances(w,start,FORAGE_RADIUS,blocked)
	var choices:Array=[]
	for r in w.resources.values():
		var warm:bool=r.kind=="spring" and int(r.environment.variant)==1
		if (r.kind not in ["log","moss","reed"] and not warm) or r.stock<=0 or r.environment.last_work==w.minute: continue
		if w.distance(start,w.pos(r.cell))>FORAGE_RADIUS+1: continue
		for goal in ([w.pos(r.cell)] if warm else w.available_cells(r,false)):
			if goal==w.player_obstacle or (goal!=start and blocked.has(w.key(goal))) or w.distance(start,goal)>FORAGE_RADIUS: continue
			if not distances.has(goal) or int(distances[goal])<1: continue
			choices.append({"id":r.id,"goal":goal,"distance":int(distances[goal])})
	choices.sort_custom(func(x,y):
		if x.distance!=y.distance: return x.distance<y.distance
		if x.id!=y.id: return x.id<y.id
		return w.key(x.goal)<w.key(y.goal))
	if choices.is_empty(): return false
	var target:Dictionary=choices[0]
	var before:Vector2i=start
	if w.approach(a,target,"crawl"):
		return work(w,a,w.resources[target.id],"rest")
	return a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)!=before

static func opportunistic(w,a:Dictionary)->bool:
	if not w.totals.get("habitats049",false) or not w.Profiles.mobile(a) or a.attached!="" or a.has("rt_walk") or a.has("rt_space"): return false
	for p in [w.pos(a.cell),w.pos(a.cell)+Vector2i.LEFT,w.pos(a.cell)+Vector2i.RIGHT,w.pos(a.cell)+Vector2i.UP,w.pos(a.cell)+Vector2i.DOWN]:
		var r:Dictionary=w.resources.get(w.resource_at(p),{})
		if r.get("kind") not in KINDS: continue
		if a.thirst>=45 and work(w,a,r,"drink"): return true
		if a.hunger>=40 and work(w,a,r,"eat"): return true
		if a.energy<45 and work(w,a,r,"rest"): return true
	if seek_forage(w,a): return true
	return seek_shelter(w,a)
static func valid(w,rs:Dictionary,water:Dictionary,totals:Dictionary,enabled:bool,soil:Dictionary={}) ->bool:
	var sums:Dictionary={}
	var counts:Dictionary={}
	for kind in KINDS: sums[kind]=0; counts[kind]=0
	for r in rs.values():
		if r.kind not in KINDS: continue
		if not enabled or not totals.get("habitats049",false) or not r.has("environment") or not r.occupants.is_empty() or r.capacity!=CAP[r.kind] or not r.id.begins_with(r.kind+":habitat049_"): return false
		if water.has(w.key(w.pos(r.cell)))!=(r.kind=="aquatic"): return false
		if r.kind!="aquatic" and not soil.has(w.key(w.pos(r.cell))): return false
		counts[r.kind]+=1
		if int(counts[r.kind])>(aquatic_limit(w,water) if r.kind=="aquatic" else limit(w,r.kind,totals))+(3 if r.kind in ["fungus","moss","vine","aquatic","reed"] else 0): return false
		var canonical:String=r.kind+":habitat049_%d_%d"%[r.cell[0],r.cell[1]]
		if r.id!=canonical:
			if r.kind!="ore" or not totals.get("kanto_regional_ecology_v1",false) or not r.id.begins_with(canonical+":") or not preload("res://runtime/ecology/ecology_mineral_catalog.gd").ROWS.has(r.id.get_slice(":",2)) or r.id.get_slice_count(":")!=3:return false
		if r.kind in SOLID and (r.stock==0)!=(r.environment.health==0): return false
		if r.kind in ["fungus","vine","spring"]:
			var host:Dictionary=rs.get(r.get("host",""),{})
			if host.get("kind")!={"fungus":"log","vine":"tree","spring":"water"}[r.kind] or w.distance(w.pos(host.cell),w.pos(r.cell))>(3 if r.kind=="fungus" else 2 if r.kind=="vine" else w.map_width+w.map_height): return false
		sums[r.kind]+=int(r.stock)
	for kind in KINDS:
		var pre:String="habitat049_"+kind+"_"
		var total:=0
		for flow in ["created","grown","used","decayed","converted"]:
			var v:Variant=totals.get(pre+flow,0)
			if not w.Combat.integral(v) or v<0: return false
			total+=int(v)*(1 if flow in ["created","grown"] else -1)
		if total!=sums[kind]: return false
	var nutrients:=0
	for r in rs.values():
		var e:Dictionary=r.get("environment",{})
		if not e.has("marine_nutrient"):continue
		if not totals.get("world_geography_v3",false) or r.kind!="water" or e.get("water_medium")!="marine" or not w.Combat.integral(e.marine_nutrient) or e.marine_nutrient<0 or e.marine_nutrient>maxi(1,int(e.area)/4):return false
		nutrients+=int(e.marine_nutrient)
	var input:Variant=totals.get("marine_nutrient_input",0);var used:Variant=totals.get("marine_nutrient_used",0)
	if not w.Combat.integral(input) or not w.Combat.integral(used) or used<0 or input-used!=nutrients or used>int(totals.get("habitat049_aquatic_grown",0)):return false
	var recycled:Variant=totals.get("marine_nutrient_recycled",0)
	if not w.Combat.integral(recycled) or recycled<0 or recycled>input or int(recycled)*1000>int(totals.get("residue_mineralized",0)):return false
	return true
