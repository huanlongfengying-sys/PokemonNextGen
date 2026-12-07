extends RefCounted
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
	for r in w.resources.values():
		if r.kind!=kind: continue
		var d:int=w.distance(p,w.pos(r.cell))
		if d<dist: best=r; dist=d
	return best
static func site_ok(w,p:Vector2i,kind:String)->bool:
	if not w.inside(p) or p.x<2 or p.y<2 or p.x>=w.map_width-2 or p.y>=w.map_height-2 or w.resource_at(p)!="" or p==w.player_obstacle or w.Caves.near_portal(w,p,2): return false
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
static func geometry(r:Dictionary)->Vector2:
	var size:Vector2={"log":Vector2(48,19.5),"fungus":Vector2(18.76,34),"ore":Vector2(24.62,40),"moss":Vector2(28,26.19),"vine":Vector2(20,48),"aquatic":Vector2(29,29),"reed":Vector2(32,48),"spring":Vector2(32,32)}[r.kind]
	return size
static func aquatic_limit(w,water:Dictionary)->int:
	return maxi(int(LIMITS.aquatic),ceili(float(water.size())/8.0)) if w.expanded_formal_kanto else int(LIMITS.aquatic)
static func install_water_producers(w,fresh:bool)->void:
	# Producer density scales with actual connected shore habitat, not
	# species names, founder counts, hunger or repeated population refills.
	if not w.expanded_formal_kanto or not w.environment_enabled or w.totals.get("aquatic_basins_v1",false): return
	var visited:Dictionary={}
	var wet:Array[Vector2i]=[]
	for cell in w.water_cells.values(): wet.append(w.pos(cell))
	wet.sort_custom(func(a,b):return a.y<b.y if a.y!=b.y else a.x<b.x)
	var available:int=aquatic_limit(w,w.water_cells)-count(w,"aquatic")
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
					if w.resources.get(w.resource_at(p+Vector2i(x,y)),{}).get("kind","")=="aquatic": near_plant=true; break
				if near_plant: break
			if near_plant: continue
			if not fresh and w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),p)<=1): continue
			w.add_resource("aquatic:habitat049_%d_%d"%[p.x,p.y],"aquatic",p,int(CAP.aquatic) if fresh else 0)
			existing+=1; available-=1
	w.totals.aquatic_basins_v1=true
static func forage_water(w,a:Dictionary)->bool:
	if not w.Profiles.aquatic_resident(a) or w.Profiles.get_profile(a).get("diet","")!="grass": return false
	var here:Vector2i=w.pos(a.cell)
	var r:Dictionary=w.resources.get(w.resource_at(here),{})
	if r.get("kind","")=="aquatic" and water_contact(w,a,w.Motor.point3(w,a)): return true
	var prior:=Reach.water_routes(w,here,w.ground_blockers(a.uid),64)
	# BFS insertion order is increasing real travel distance. Disconnected
	# lakes and occupied cells never enter this candidate set.
	for q in prior:
		if q==here: continue
		var food:Dictionary=w.resources.get(w.resource_at(q),{})
		if food.get("kind","")!="aquatic" or food.stock<=0 or food.environment.last_work==w.minute: continue
		var path:=Reach.path_from(prior,here,q)
		if not path.is_empty() and w.Motor.queue_ground(w,a,path[0],"swim"): a.target=food.id; return true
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
	for kind in ["fungus","moss","vine","aquatic","reed"]:
		if count(w,kind)>=(aquatic_limit(w,w.water_cells) if kind=="aquatic" else int(LIMITS[kind]))+3: continue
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
				established=true
				break
			if established: break
	w._rebuild_geometry()
static func hourly(w)->void:
	if not w.totals.get("habitats049",false): return
	for r in w.resources.values():
		if r.kind not in KINDS: continue
		var e:Dictionary=r.environment; e.age+=60
		var p:Vector2i=w.pos(r.cell)
		var s:Dictionary=w.Entities.soil_at(w,p)
		var before:int=r.stock
		if r.kind in SOLID and w.animals.values().any(func(a):return a.get("rt_space",{}).get("host","")==r.id): continue
		match r.kind:
			"log":
				if w.minute%1440==0 and r.stock>0:
					r.stock-=1
					wood_to_soil(w,r)
					log_flow(w,r.kind,"decayed",1)
			"fungus":
				var host:Dictionary=w.resources.get(r.host,{})
				if not s.is_empty() and s.moisture>=30 and host.get("stock",0)>0 and r.stock<r.capacity and w.minute%360==0:
					if w.animals.values().any(func(a):return a.get("rt_space",{}).get("host","")==host.id): continue
					host.stock-=1; r.stock+=1
					log_flow(w,"log","converted",1); log_flow(w,"fungus","grown",1)
					if host.stock==0:
						host.environment.health=0.0; w._rebuild_geometry()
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
			e.health=0.0; w._rebuild_geometry()
	propagate(w)
static func water_contact(w,a:Dictionary,point:Vector3)->bool:
	# Water contact uses the actual moving body, not the stale logical cell.
	var resident:bool=w.Profiles.aquatic_resident(a) and w.Profiles.get_profile(a).get("diet","")=="grass"
	if not resident and not w.Profiles.rodent(a): return false
	if a.hunger<(45 if resident else 30) or a.hp<=0 or point.z!=0.0 or (not resident and a.get("rt_space",{}).get("action") not in ["swim","water_dive"]): return false
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.Motor.point3(w,a).distance_to(point)>0.001: return false
	var p:=Vector2i(roundi(point.x/32.0),roundi(point.y/32.0))
	if point.distance_to(Vector3(p.x*32,p.y*32,0))>8.0 or (resident and w.pos(a.cell)!=p): return false
	var r:Dictionary=w.resources.get(w.resource_at(p),{})
	if r.get("kind")!="aquatic" or r.stock<=0 or r.environment.last_work==w.minute or not w.Entities.liquid_at(w,p): return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var amount:int=mini(int(r.stock),w.Profiles.Size.meal(a,int(profile.meal),profile)) if resident else 1
	r.stock-=amount; log_flow(w,"aquatic","used",amount); r.environment.last_work=w.minute
	a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.satiation(a,amount,4.0,profile))
	if resident: a.activity="eat_leaf"
	w.Experience.nutrition(w,a,"leaf" if resident else "seed",float(amount)/w.Profiles.Size.demand(a,profile))
	w.event("aquatic_grazed",a.uid,{"resource":r.id,"point":[point.x,point.y,point.z],"amount":amount})
	# Swimming rodents retain the physical swim action; stationary aquatic
	# feeders reuse the ordinary paid leaf animation, not a fabricated pose.
	if resident: w.event("eat_leaf",a.uid,{"resource":r.id,"amount":amount,"source_kind":"aquatic"})
	return true
static func can_use(w,a:Dictionary,r:Dictionary)->bool:
	return not a.has("underground") and w.Entities.reachable(w,a,r) and a.attached=="" and a.energy>=10 and r.stock>0 and r.environment.last_work!=w.minute and w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)<0.01
static func material_kind(r:Dictionary)->String:
	return {"log":"wood","ore":"stone","vine":"branch","reed":"branch"}.get(r.get("kind"),"")
static func take_material(w,a:Dictionary,r:Dictionary,kind:String,amount:int)->bool:
	if material_kind(r)!=kind or amount<=0 or not can_use(w,a,r) or r.stock<amount: return false
	if r.kind in SOLID and w.animals.values().any(func(b):return b.get("rt_space",{}).get("host","")==r.id): return false
	r.stock-=amount; log_flow(w,r.kind,"used",amount); r.environment.last_work=w.minute
	if r.kind in SOLID and r.stock==0: r.environment.health=0.0; w._rebuild_geometry()
	w.event("habitat_work",a.uid,{"resource":r.id,"action":"gather","amount":amount})
	return true
static func work(w,a:Dictionary,r:Dictionary,action:String)->bool:
	if r.kind not in KINDS or not can_use(w,a,r): return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var amount:=1
	match action:
		"eat":
			if not ((r.kind=="fungus" and w.Profiles.rodent(a)) or (r.kind=="moss" and profile.diet=="tree")): return false
			amount=mini(int(r.stock),w.Profiles.Size.meal(a,2,profile))
			a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.satiation(a,amount,5.0,profile))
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
			if r.kind not in ["log","moss","reed"] or a.hunger>=45 or a.thirst>=45: return false
			# The same finite site supports rest only while its real stock remains.
			# A solid log is approached from a neighbouring walkable cell.
			a.activity="rest"; w.Vitals.restore_energy(a,1.0)
			r.environment.last_work=w.minute
			w.event("habitat_rest",a.uid,{"resource":r.id})
			return true
		_: return false
	r.stock-=amount; log_flow(w,r.kind,"used",amount); r.environment.last_work=w.minute
	var d:Vector2i=w.pos(r.cell)-w.pos(a.cell)
	if d!=Vector2i.ZERO: a.direction=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	a.energy=maxf(0.0,float(a.energy)-0.5)
	if r.kind in SOLID and r.stock==0: r.environment.health=0.0; w._rebuild_geometry()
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
	var drink_first:bool=water and (not food or (95.0-float(a.thirst))/0.22<=(95.0-float(a.hunger))/maxf(0.01,float(profile.hunger_rate)))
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
		if r.kind not in ["log","moss","reed"] or r.stock<=0 or r.environment.last_work==w.minute: continue
		if w.distance(start,w.pos(r.cell))>FORAGE_RADIUS+1: continue
		for goal in w.available_cells(r,false):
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
		if int(counts[r.kind])>(aquatic_limit(w,water) if r.kind=="aquatic" else int(LIMITS[r.kind]))+(3 if r.kind in ["fungus","moss","vine","aquatic","reed"] else 0): return false
		if r.id!=r.kind+":habitat049_%d_%d"%[r.cell[0],r.cell[1]]: return false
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
	return true
