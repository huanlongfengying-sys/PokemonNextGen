extends RefCounted
## ENV053: existing world.resources, soil, physical motor and cave owner only.
## Reuses ENV052 donor range search and nutrient factor; no independent clock.
const KINDS=["litter","humus","mud","sand","bamboo","roots","floating","hollow"]
const CAP={"litter":16,"humus":16,"mud":1,"sand":1,"bamboo":24,"roots":12,"floating":12,"hollow":1}
const LIMITS={"litter":5,"humus":5,"mud":4,"sand":4,"bamboo":5,"roots":5,"floating":5,"hollow":2}
const LABEL={"litter":"落叶堆","humus":"腐殖质","mud":"泥潭","sand":"沙地","bamboo":"竹林","roots":"灌木与树木根系","floating":"浮萍与荷叶","hollow":"树洞"}
const COVER=["litter"]
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
static func log_flow(w,kind:String,flow:String,n:int)->void:
	var k:="habitat053_"+kind+"_"+flow
	w.totals[k]=int(w.totals.get(k,0))+n
static func make(w,r:Dictionary)->void:
	r.capacity=int(CAP[r.kind]); r.stock=clampi(int(r.stock),0,int(r.capacity))
	r.environment={"variant":0,"age":0,"size":1.0,"health":100.0,"trampled":0,"products":{"branch":0,"wood":0,"fruit":0,"stone":0,"pollen":0,"seed":0},"last_work":-1,"area":0,"pollen_seen":0}
	if r.kind!="floating":
		var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
		if r.kind=="sand": soil.type="sand"; soil.moisture=mini(soil.moisture,35)
		if r.kind=="mud": soil.type="clay"
	log_flow(w,r.kind,"created",int(r.stock))
static func geometry(r:Dictionary)->Vector2:
	return {"litter":Vector2(32,24),"humus":Vector2(32,32),"mud":Vector2(48,48),"sand":Vector2(32,32),"bamboo":Vector2(32,84),"roots":Vector2(32,24),"floating":Vector2(28,28),"hollow":Vector2(42,76)}[r.kind]
static func trunk(r:Dictionary)->Vector3:
	return Vector3(6,6,34) if r.kind=="bamboo" else Vector3.ZERO
static func solid(r:Dictionary)->bool:
	return r.kind=="bamboo" and int(r.stock)>0 and float(r.environment.health)>0
static func insert(w,kind:String,p:Vector2i,host:String="",stock:int=-1)->Dictionary:
	var id:String=kind+":habitat053_%d_%d"%[p.x,p.y]
	w.add_resource(id,kind,p,int(CAP[kind]) if stock<0 else stock)
	var r:Dictionary=w.resources[id]
	if host!="": r.host=host
	return r
static func safe_site(w,p:Vector2i,kind:String)->bool:
	if kind=="floating":
		# Shore-connected plant sites are on legal real swim lanes, not arbitrary
		# shoreline decoration a swimmer can never touch.
		if not w.inside(p) or w.resource_at(p)!="" or not w.water_cells.has(w.key(p)) or w.Entities.water_depth(w,p)!=1 or w.Caves.near_portal(w,p,2): return false
		for d in w.DIRS:
			var left:=1; var right:=1
			while left<8 and w.water_cells.has(w.key(p-d*left)): left+=1
			while right<8 and w.water_cells.has(w.key(p+d*right)): right+=1
			if left+right<=8 and w.walkable(p-d*left) and w.walkable(p+d*right): return true
		return false
	if kind=="roots":
		if not w.inside(p) or not w.walkable(p) or w.resource_at(p)!="" or p==w.player_obstacle or not w.Caves.portal_at(w,p).is_empty() or w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==p): return false
		return true
	if not w.Entities.More.site_ok(w,p,"vine" if kind=="bamboo" else kind): return false
	# Hollow entrances are installed after the earlier habitat layer. Keep
	# that layer's existing two-cell portal exclusion valid in both directions.
	if kind=="hollow" and w.resources.values().any(func(r):return r.kind in w.Entities.More.KINDS and w.distance(p,w.pos(r.cell))<=2): return false
	if kind=="bamboo" and w.DIRS.any(func(d):return not w.walkable(p+d)): return false
	return true
static func choose_near(w,root:Vector2i,kind:String,range_min:int,range_max:int)->Vector2i:
	for radius in range(range_min,range_max+1):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if absi(x)+absi(y)!=radius: continue
				var p:=root+Vector2i(x,y)
				if safe_site(w,p,kind) and w.Entities.More.near(w,p,kind,2).is_empty(): return p
	return Vector2i(-1,-1)
static func make_hollow(w,r:Dictionary,host:Dictionary,other:Vector2i)->void:
	# Same Cave owner, compact rooms and two physical escape paths.
	var p:Vector2i=w.pos(r.cell)
	var id:String="hollow:"+str(r.id)
	var c:Dictionary={"id":id,"kind":"hollow","site":r.id,"host":host.id,"size":[8,7],"tiles":{},"portals":[],"owner":"","cache":[],"excavated":0,"created":w.minute,"last_used":w.minute,"dig":{}}
	w.Caves.corridor(c,Vector2i(1,3),Vector2i(6,3),36)
	w.Caves.room(c,Rect2i(2,1,2,2),"rest",44)
	w.Caves.room(c,Rect2i(4,1,2,2),"storage",44)
	w.Caves.room(c,Rect2i(2,4,4,2),"nursery",44)
	c.portals=[{"surface":w.xy(p),"inside":[1,3],"width":36,"open":true},{"surface":w.xy(other),"inside":[6,3],"width":36,"open":true}]
	w.caves[id]=c; r.cave=id
static func install(w)->void:
	if not w.environment_enabled or w.totals.get("habitats053",false) or w.kanto_test_profile: return
	var ids:Array=w.resources.keys(); ids.sort()
	var trees:Array=[]; var shrubs:Array=[]
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind=="tree" and float(r.get("environment",{}).get("health",0))>0: trees.append(r)
		if r.kind=="shrub": shrubs.append(r)
	var counts:Dictionary={}
	for kind in KINDS: counts[kind]=0
	for tree in trees:
		var root:Vector2i=w.pos(tree.cell)
		for kind in ["litter","bamboo"]:
			if counts[kind]>=LIMITS[kind]: continue
			var p:=choose_near(w,root,kind,1 if kind=="roots" else 2,3 if kind!="bamboo" else 2)
			if p.x<0: continue
			var r:=insert(w,kind,p,tree.id,8 if kind=="litter" else int(CAP[kind]))
			counts[kind]+=1
			if kind=="litter" and counts.humus<LIMITS.humus:
				var h:=choose_near(w,p,"humus",1,2)
				if h.x>=0: insert(w,"humus",h,r.id,4); counts.humus+=1
		if counts.hollow>=LIMITS.hollow or not w.caves_enabled or w.caves.size()>=w.Caves.capacity(w) or w.Entities.tree_size(tree)<1.1: continue
		var entries:Array[Vector2i]=[]
		for d in w.DIRS:
			var p:Vector2i=root+d
			if safe_site(w,p,"hollow"): entries.append(p)
		if entries.size()<2: continue
		var r:=insert(w,"hollow",entries[0],tree.id)
		make_hollow(w,r,tree,entries[1]); counts.hollow+=1
	for c in w.caves.values():
		if c.kind!="hollow" or counts.roots>=2: continue
		var host:Dictionary=w.resources[c.host]
		var p:=choose_near(w,w.pos(host.cell),"roots",1,2)
		if p.x>=0:
			var root:=insert(w,"roots",p,host.id)
			root.root_cave=c.id; root.root_tile=[2,1]; counts.roots+=1
	for shrub in shrubs:
		if counts.roots>=LIMITS.roots: break
		var p:=choose_near(w,w.pos(shrub.cell),"roots",1,2)
		if p.x>=0: insert(w,"roots",p,shrub.id); counts.roots+=1
	for tree in trees:
		if counts.roots>=LIMITS.roots: break
		var p:=choose_near(w,w.pos(tree.cell),"roots",1,2)
		if p.x>=0: insert(w,"roots",p,tree.id); counts.roots+=1
	var cells:Array[Vector2i]=[]
	for y in range(2,w.map_height-2):
		for x in range(2,w.map_width-2): cells.append(Vector2i(x,y))
	cells.sort_custom(func(a,b):return w.Entities.hash_cell(w,a,53)<w.Entities.hash_cell(w,b,53))
	for kind in ["mud","sand","floating"]:
		for p in cells:
			if counts[kind]>=LIMITS[kind]: break
			if not safe_site(w,p,kind) or not w.Entities.More.near(w,p,kind,2).is_empty(): continue
			if kind=="mud" and not w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d))): continue
			if kind=="sand" and w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d))): continue
			if kind=="sand" and not w.Caves.clear_surface(w,p): continue
			insert(w,kind,p); counts[kind]+=1
	w.totals.habitats053=true
	w._rebuild_geometry()
static func hourly(w)->void:
	if not w.totals.get("habitats053",false): return
	var ids:Array=w.resources.keys(); ids.sort()
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind not in KINDS: continue
		var e:Dictionary=r.environment; e.age+=60; e.trampled=maxi(0,int(e.trampled)-6)
		if e.has("track") and w.minute-int(e.track.minute)>=w.Entities.Thermal.track_lifetime(r): e.erase("track")
		var s:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
		var host:Dictionary=w.resources.get(r.get("host",""),{})
		if w.minute%360!=0: continue
		match r.kind:
			"litter":
				if r.stock<r.capacity and not host.is_empty() and host.stock>0 and host.environment.health>0 and w.Entities.free_tree(w,host):
					host.stock-=1; r.stock+=1
					w.totals.leaf_lost=int(w.totals.get("leaf_lost",0))+1
					log_flow(w,r.kind,"grown",1)
				if r.stock>0 and not s.is_empty() and s.moisture>=25:
					var humus:Dictionary={}
					for h in w.resources.values():
						if h.kind=="humus" and h.get("host","")==id and h.stock<h.capacity: humus=h; break
					if not humus.is_empty():
						r.stock-=1; humus.stock+=1; log_flow(w,"litter","converted",1); log_flow(w,"humus","grown",1)
			"humus":
				if r.stock>0 and not s.is_empty() and s.moisture>=25 and s.fertility<=98:
					r.stock-=1; s.fertility+=2; log_flow(w,r.kind,"used",1)
			"bamboo","roots":
				if r.stock<r.capacity and r.stock>0 and not s.is_empty() and s.moisture>=30 and s.fertility>=20 and (r.kind!="roots" or host.get("environment",{}).get("health",0)>0):
					if w.Entities.PlantGrowth.nutrient_factor(float(s.fertility),20.0)>=0.8:
						r.stock+=1; s.fertility-=1; log_flow(w,r.kind,"grown",1)
				if r.kind=="roots" and not host.is_empty() and host.environment.health>0 and r.stock>0 and s.moisture>=30:
					var target:Dictionary=w.Entities.soil_at(w,w.pos(host.cell))
					if int(target.moisture)+4<int(s.moisture):
						s.moisture-=1; target.moisture+=1
					if r.has("root_cave") and r.stock>=2 and w.caves.has(r.root_cave):
						var tile:Dictionary=w.Caves.tile(w.caves[r.root_cave],w.pos(r.root_tile))
						if not tile.is_empty() and tile.stability<=97:
							r.stock-=1; log_flow(w,r.kind,"used",1); tile.stability+=3
							w.event("root_support","",{"resource":r.id,"cave":r.root_cave,"cell":r.root_tile.duplicate()})
			"floating":
				if r.stock<r.capacity and r.stock>0 and w.Entities.liquid_at(w,w.pos(r.cell)):
					r.stock+=1; log_flow(w,r.kind,"grown",1)
static func physical(w,a:Dictionary,r:Dictionary)->bool:
	return not a.has("underground") and a.attached=="" and w.Entities.reachable(w,a,r) and a.energy>=10 and r.stock>0 and r.environment.last_work!=w.minute and w.Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)<0.01
static func material_kind(r:Dictionary)->String:
	return "branch" if r.get("kind")=="bamboo" else ""
static func take_material(w,a:Dictionary,r:Dictionary,kind:String,n:int)->bool:
	if material_kind(r)!=kind or n<=0 or not physical(w,a,r) or r.stock<n: return false
	if w.animals.values().any(func(b):return b.get("rt_space",{}).get("host","")==r.id): return false
	r.stock-=n; log_flow(w,r.kind,"used",n); r.environment.last_work=w.minute
	if r.stock==0: r.environment.health=0.0; w._rebuild_geometry()
	w.event("habitat053_work",a.uid,{"resource":r.id,"action":"gather","amount":n})
	return true
static func work(w,a:Dictionary,r:Dictionary,action:String)->bool:
	if r.get("kind") not in KINDS or not physical(w,a,r): return false
	var profile:Dictionary=w.Profiles.get_profile(a)
	var s:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
	match action:
		"eat":
			if not ((r.kind in ["litter","bamboo"] and profile.diet=="tree") or (r.kind=="roots" and w.Profiles.rodent(a))): return false
			if r.kind=="bamboo" and w.animals.values().any(func(b):return b.get("rt_space",{}).get("host","")==r.id): return false
			r.stock-=1; log_flow(w,r.kind,"used",1)
			a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.satiation(a,1,4.0,profile))
			a.activity="eat_seed" if r.kind=="roots" else "eat_leaf"
			w.Experience.nutrition(w,a,"seed" if r.kind=="roots" else "leaf",1.0/w.Profiles.Size.demand(a,profile))
			if r.kind=="bamboo" and r.stock==0: r.environment.health=0.0; w._rebuild_geometry()
		"bath":
			if r.kind not in ["mud","sand"] or w.pos(a.cell)!=w.pos(r.cell) or a.hunger>=45 or a.thirst>=45: return false
			if r.kind=="mud":
				if int(s.moisture)<25: return false
				s.moisture-=1; w.totals.soil_evaporation=int(w.totals.get("soil_evaporation",0))+1
				a.cleanliness=maxf(0.0,float(a.cleanliness)-2.0)
			else:
				if int(s.moisture)>45: return false
				a.cleanliness=minf(100.0,float(a.cleanliness)+6.0)
			w.Entities.disturb(w,w.pos(r.cell),3)
			a.stress=maxf(0.0,float(a.stress)-2.0); a.entertainment=minf(100.0,float(a.entertainment)+2.0)
			a.energy=maxf(0.0,float(a.energy)-0.5); a.activity="groom"
		"rest":
			if r.kind!="litter" or w.pos(a.cell)!=w.pos(r.cell) or a.hunger>=45 or a.thirst>=45: return false
			a.activity="sleep" if a.sleep_pressure>35 else "rest"
			w.Vitals.restore_energy(a,1.0,a.activity=="sleep")
		"hollow":
			if r.kind!="hollow" or not w.caves.has(r.get("cave","")) or w.pos(a.cell)!=w.pos(r.cell): return false
			return w.Rodents.approach_home(w,a,r.cave) if w.Profiles.rodent(a) else w.Caves.enter(w,a,r.cave,0)
		_: return false
	r.environment.last_work=w.minute
	w.event("habitat053_work",a.uid,{"resource":r.id,"action":action})
	return true
static func step(w,a:Dictionary)->void:
	var r:Dictionary=w.resources.get(w.resource_at(w.pos(a.cell)),{})
	if r.get("kind") in ["litter","mud","sand"] and not a.has("underground"):
		r.environment.trampled=mini(100,int(r.environment.trampled)+8)
		w.Entities.Thermal.track(w,a,r)
static func speed_factor(w,a:Dictionary)->float:
	if not w.environment_enabled or a.has("underground") or w.Profiles.airborne(a) or a.attached!="": return 1.0
	var r:Dictionary=w.resources.get(w.resource_at(w.pos(a.cell)),{})
	if r.get("kind")=="mud":
		var s:Dictionary=w.soil.get(w.key(w.pos(a.cell)),{})
		return 0.65 if int(s.get("moisture",0))>=25 else 0.9
	if r.get("kind")=="sand": return 0.82
	return 1.0
static func opportunistic(w,a:Dictionary)->bool:
	if not w.totals.get("habitats053",false) or not w.Profiles.mobile(a) or w.Profiles.flies(a) or a.attached!="" or a.has("underground") or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.energy<10 or w.Defense.active(a) or w.duel_of(a.uid)!="" or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty() or w.Tribes.on_duty(w,a.uid) or a.has("material_carry") or a.has("material_job") or a.has("cave_food") or a.has("meat_carry"): return false
	var here:Vector2i=w.pos(a.cell); var diet:String=w.Profiles.get_profile(a).diet
	var desired:Array=[]
	if a.hunger>=45 and a.thirst<78: desired=["litter","bamboo"] if diet=="tree" else ["roots"] if w.Profiles.rodent(a) else []
	elif a.thirst<45 and a.hunger<38 and a.energy<35: desired=["hollow","litter"]
	elif a.hunger<35 and a.thirst<40 and a.energy>=55 and a.entertainment<60 and w.minute%60==0: desired=["mud","sand"]
	if desired.is_empty(): return false
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if w.spatial_motion_enabled: blocked.merge(w.SpatialMotion.ground_mask(w,a),true)
	var distances:=Reach.distances(w,here,6,blocked)
	var best:Dictionary={}; var cost:=7
	for r in w.resources.values():
		if r.kind not in desired or r.stock<=0 or r.environment.last_work==w.minute: continue
		var action:String="eat" if r.kind in ["bamboo","roots"] or (r.kind=="litter" and a.hunger>=45) else "rest" if r.kind=="litter" else "hollow" if r.kind=="hollow" else "bath"
		if r.kind=="hollow" and (not w.caves_enabled or not w.caves.has(r.get("cave","")) or w.Caves.required_width(a)>36): continue
		if r.kind in ["mud","sand"]:
			var soil:Dictionary=w.soil.get(w.key(w.pos(r.cell)),{})
			if (r.kind=="mud" and int(soil.get("moisture",0))<25) or (r.kind=="sand" and int(soil.get("moisture",100))>45): continue
		var sites:Array=[w.pos(r.cell)] if action in ["bath","rest","hollow"] else w.available_cells(r,false)
		for p in sites:
			if not distances.has(p) or not w.walkable(p) or int(distances[p])>=cost: continue
			best={"id":r.id,"goal":p,"action":action}; cost=int(distances[p])
	if best.is_empty(): return false
	if best.action=="eat":
		var primary:Dictionary=w.nearest(a,diet)
		if not primary.is_empty() and cost>=int(primary.distance): return false
	if w.approach(a,{"id":"","goal":best.goal},"crawl"):
		return work(w,a,w.resources[best.id],best.action)
	return a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)!=here
static func underground_roots(w,a:Dictionary,c:Dictionary)->bool:
	if not w.Profiles.rodent(a) or a.hunger<38 or a.thirst>=48 or a.energy<10 or a.underground.has("motion") or a.underground.has("local_point") or a.hp<=0: return false
	for r in w.resources.values():
		if r.kind!="roots" or r.get("root_cave","")!=c.id or r.stock<=0 or r.environment.last_work==w.minute: continue
		var goal:Vector2i=w.pos(r.root_tile)
		if w.pos(a.underground.cell)==goal:
			r.stock-=1; log_flow(w,r.kind,"used",1); r.environment.last_work=w.minute
			a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.satiation(a,1,4.0,w.Profiles.get_profile(a)))
			a.activity="eat_seed"
			w.Experience.nutrition(w,a,"seed",1.0/w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))
			w.event("habitat053_work",a.uid,{"resource":r.id,"action":"root_browse","cave":c.id,"cell":r.root_tile.duplicate()})
			return true
		var path:Array=w.Caves.path(c,w.pos(a.underground.cell),goal,w.Caves.required_width(a),w.Caves.blocked(w,c.id,a.uid))
		if path.size()>1:
			w.Caves.request_move(w,a,goal); return true
	return false
static func water_contact(w,a:Dictionary,p:Vector3)->bool:
	if not w.totals.get("habitats053",false) or not w.Profiles.rodent(a) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or a.get("rt_space",{}).get("action") not in ["swim","water_dive"] or p.z!=0 or w.Motor.point3(w,a).distance_to(p)>0.001: return false
	var cell:=Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
	if p.distance_to(Vector3(cell.x*32,cell.y*32,0))>8.0: return false
	var r:Dictionary=w.resources.get(w.resource_at(cell),{})
	if r.get("kind")!="floating" or r.stock<=0 or not w.Entities.liquid_at(w,cell) or r.environment.last_work==w.minute: return false
	if a.hunger>=30:
		r.stock-=1; log_flow(w,r.kind,"used",1)
		a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.satiation(a,1,4.0,w.Profiles.get_profile(a)))
		w.Experience.nutrition(w,a,"seed",1.0/w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))
		r.environment.last_work=w.minute
		w.event("habitat053_work",a.uid,{"resource":r.id,"action":"water_graze"})
		return true
	if a.energy<55 and a.thirst<45 and float_fits(w,a,r) and not a.rt_space.has("float_site") and not a.rt_space.has("float_done"):
		if w.animals.values().any(func(b):return b.uid!=a.uid and b.get("rt_space",{}).get("float_site","")==r.id): return false
		a.rt_space.float_site=r.id; a.rt_space.float_until=w.minute+10; a.rt_space.float_done=true
		r.environment.last_work=w.minute
		w.event("habitat053_work",a.uid,{"resource":r.id,"action":"float_rest"})
		return true
	return false
static func float_fits(w,a:Dictionary,r:Dictionary)->bool:
	return r.get("kind")=="floating" and r.stock>=4 and w.Caves.required_width(a)<=minf(28.0,12.0+float(r.stock)*1.5) and w.Profiles.Size.mass_kg(w,a)<=float(r.stock)*0.5
static func float_supported(w,a:Dictionary,j:Dictionary,rs:Dictionary,water:Dictionary,now:int)->bool:
	var r:Dictionary=rs.get(j.get("float_site",""),{})
	if not float_fits(w,a,r) or j.get("action")!="swim" and j.get("action")!="water_dive" or not w.Profiles.rodent(a) or not w.Combat.integral(j.get("float_until")) or int(j.float_until)<0 or int(j.float_until)>now+10: return false
	var p:Vector3=w.Motor.unpack3(j.point)
	var cell:Vector2i=w.pos(r.cell)
	return water.has(w.key(cell)) and p.distance_to(Vector3(cell.x*32,cell.y*32,0))<=8.001
static func hold_float(w,a:Dictionary)->bool:
	var j:Dictionary=a.get("rt_space",{})
	if not j.has("float_site"): return false
	if j.get("returning",false) or w.minute>=int(j.float_until) or a.thirst>=45 or a.hunger>=45 or not float_supported(w,a,j,w.resources,w.water_cells,w.minute) or not w.Entities.liquid_at(w,w.pos(w.resources[j.float_site].cell)):
		j.erase("float_site"); j.erase("float_until"); return false
	a.activity="rest"; j.velocity=0.0
	return true
static func float_tick(w,a:Dictionary)->bool:
	if not hold_float(w,a): return false
	w.Vitals.restore_energy(a,1.0)
	return true
static func valid(w,rs:Dictionary,water:Dictionary,totals:Dictionary,enabled:bool,soil:Dictionary,cs:Dictionary)->bool:
	var sums:Dictionary={}; var counts:Dictionary={}
	for kind in KINDS: sums[kind]=0; counts[kind]=0
	for r in rs.values():
		if r.kind not in KINDS: continue
		if not enabled or not totals.get("habitats053",false) or not r.has("environment") or not r.occupants.is_empty() or r.capacity!=CAP[r.kind] or r.id!=r.kind+":habitat053_%d_%d"%[r.cell[0],r.cell[1]]: return false
		if water.has(w.key(w.pos(r.cell)))!=(r.kind=="floating") or (r.kind!="floating" and not soil.has(w.key(w.pos(r.cell)))): return false
		counts[r.kind]+=1; sums[r.kind]+=int(r.stock)
		if counts[r.kind]>LIMITS[r.kind]: return false
		if r.kind=="bamboo" and (r.stock==0)!=(r.environment.health==0): return false
		if r.kind in ["litter","roots","bamboo","hollow","humus"]:
			var host:Dictionary=rs.get(r.get("host",""),{})
			var allowed:Array=["tree","shrub"] if r.kind=="roots" else ["litter"] if r.kind=="humus" else ["tree"]
			if host.get("kind") not in allowed or w.distance(w.pos(r.cell),w.pos(host.cell))>(1 if r.kind=="hollow" else 3): return false
		if r.kind=="roots" and (r.has("root_cave") or r.has("root_tile")):
			var root_c:Dictionary=cs.get(r.get("root_cave",""),{})
			if root_c.get("kind")!="hollow" or root_c.get("host")!=r.host or not w.Caves.coord(r.get("root_tile")) or w.pos(r.root_tile)!=Vector2i(2,1) or w.Caves.tile(root_c,w.pos(r.root_tile)).get("room")!="rest": return false
		if r.kind=="hollow":
			var c:Dictionary=cs.get(r.get("cave",""),{})
			if c.get("kind")!="hollow" or c.get("site")!=r.id or c.get("host")!=r.host: return false
	for kind in KINDS:
		var total:=0
		for flow in ["created","grown","used","converted"]:
			var v:Variant=totals.get("habitat053_"+kind+"_"+flow,0)
			if not w.Combat.integral(v) or v<0: return false
			total+=int(v)*(1 if flow in ["created","grown"] else -1)
		if total!=sums[kind]: return false
	return true
