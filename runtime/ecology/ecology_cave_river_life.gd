extends RefCounted
## One cave watershed, finite imported trophic stock and paid water-only
## transitions. The same owners are used by live and snapshot ecologies.
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const Rules=preload("res://runtime/ecology/ecology_kanto_rules.gd")
const Identity=preload("res://runtime/ecology/ecology_individual.gd")
const FOODS=["plant","algae","plankton","benthos"]
const EROSION_WORK:=480
const INFLOW_LIMIT:=24
const OUTFLOW_LIMIT:=8

static func freshwater(w,a:Dictionary)->bool:
	return w.Profiles.aquatic_resident(a) and "fresh" in w.Profiles.get_profile(a).get("water_tolerance",["fresh","marine"])

static func bed(c:Dictionary,k:String)->bool:
	return c.get("river",{}).get("cells",{}).has(k)

static func links(w,c:Dictionary)->void:
	var r:Dictionary=c.river
	var existing:Dictionary={}
	for e in c.portals:
		if e.get("aquatic",false):existing[e.basin]=int(existing.get(e.basin,0))+1
	var wanted:Dictionary={}
	for side in ["source","outlet"]:wanted[r[side]]=int(wanted.get(r[side],0))+1
	if c.portals.size()>=4 or wanted.keys().all(func(k):return int(existing.get(k,0))>=int(wanted[k])):
		r.links_checked=true;return
	# A missing link can be temporarily frozen. Retry at bounded daily
	# intervals, including old saves whose one-shot scan found no opening.
	if w.minute<int(r.get("links_scan_at",-1440))+1440:return
	r.links_scan_at=w.minute;r.links_checked=false
	var sorted:Array=r.cells.keys()
	sorted.sort_custom(func(x,y):return w.Caves.point(x).x<w.Caves.point(y).x if w.Caves.point(x).x!=w.Caves.point(y).x else w.Caves.point(x).y<w.Caves.point(y).y)
	var mouth:Vector2i=w.pos(c.portals[0].surface)
	# A local indexed query, not a scan of every cell in a potentially
	# continent-sized basin for every mouth. Preserve the original
	# nearest/lexicographic tie ordering and actual liquid constraints.
	var used:Dictionary={}
	for other in w.caves.values():
		for e in other.portals:used[w.key(w.pos(e.surface))]=true
	var requested:Dictionary={}
	for side in ["source","outlet"]:
		if c.portals.size()>=4:break
		var basin:String=r[side]
		requested[basin]=int(requested.get(basin,0))+1
		if int(existing.get(basin,0))>=int(requested[basin]):continue
		var candidates:Array=[]
		for radius in range(21):
			for dx in range(-radius,radius+1):
				var dy:=radius-absi(dx)
				for sign_y in ([-1,1] if dy>0 else [1]):
					var p:=mouth+Vector2i(dx,dy*sign_y)
					if used.has(w.key(p)) or not w.Entities.liquid_at(w,p) or w.Entities.Basins.id_at(w,p)!=r[side]:continue
					var count:=0
					for d in w.DIRS:
						if w.Entities.liquid_at(w,p+d):count+=1
					if count>=3:candidates.append(p)
			if not candidates.is_empty():break
		candidates.sort_custom(func(x,y):return w.key(x)<w.key(y))
		if candidates.is_empty():continue
		var end:Vector2i=w.Caves.point(sorted[0] if side=="source" else sorted.back())
		var local:Array=sorted.duplicate()
		local.sort_custom(func(x,y):return w.Caves.point(x).distance_squared_to(end)<w.Caves.point(y).distance_squared_to(end))
		for k in local:
			var p:Vector2i=w.Caves.point(k)
			if c.portals.any(func(e):return e.inside==w.xy(p)):continue
			c.portals.append({"surface":w.xy(candidates[0]),"inside":w.xy(p),"width":160,"open":true,"aquatic":true,"basin":r[side]})
			existing[basin]=int(existing.get(basin,0))+1
			used[w.key(candidates[0])]=true
			w.event("cave_waterway_opened","",{"cave":c.id,"side":side,"surface":w.xy(candidates[0]),"inside":w.xy(p)})
			break
	r.links_checked=c.portals.size()>=4 or wanted.keys().all(func(k):return int(existing.get(k,0))>=int(wanted[k]))

static func hourly(w,c:Dictionary)->void:
	if not c.has("river"):return
	var r:Dictionary=c.river
	if int(r.get("life_hour",-1))==w.minute:return
	r.life_hour=w.minute
	links(w,c)
	if not r.has("food"):r.food={};r.food_imported=0;r.food_eaten=0
	var inflow:int=r.get("last_in",0) if int(r.last)==w.minute else 0;var outflow:int=r.get("last_out",0) if int(r.last)==w.minute else 0
	if inflow>0 and r.stock>0:
		var total:=0
		for value in r.food.values():total+=int(value)
		var remaining:=mini(maxi(0,r.cells.size()*2-total),ceili(float(inflow)/6.0))
		var mouth:Vector2i=w.pos(c.portals[0].surface)
		for id in w.indexed_resource_ids("aquatic",mouth,24):
			if remaining<=0:break
			var source:Dictionary=w.resources[id]
			if int(source.stock)<=0 or w.Entities.Basins.id_at(w,w.pos(source.cell))!=r.source or not w.Entities.liquid_at(w,w.pos(source.cell)):continue
			var kind:String=w.Entities.More.water_food_kind(w,source)
			if kind not in FOODS:continue
			var n:=mini(remaining,mini(2,int(source.stock)))
			source.stock-=n;w.Entities.More.log_flow(w,"aquatic","converted",n)
			r.food[kind]=int(r.food.get(kind,0))+n;r.food_imported+=n;remaining-=n
			w.totals.cave_river_food_imported=int(w.totals.get("cave_river_food_imported",0))+n
			w.event("cave_river_food_in","",{"cave":c.id,"resource":id,"kind":kind,"amount":n})
	# Only actual through-flow erodes rock. Existing floor, minerals,
	# portal locations and body coordinates never get replaced.
	r.erosion_work=int(r.get("erosion_work",0))+mini(inflow,outflow)
	if r.erosion_work<EROSION_WORK:return
	var frontier:Dictionary={}
	for k in r.cells:
		var p:Vector2i=w.Caves.point(k)
		for d in w.DIRS:
			var q:Vector2i=p+d;var key:String=w.key(q)
			if bed(c,key) or c.dig.get("cell",[])==w.xy(q) or w.Caves.occupied(w,c.id,q) or c.portals.any(func(e):return e.inside==w.xy(q)):continue
			frontier[key]=true
	if frontier.is_empty():return
	var keys:Array=frontier.keys();keys.sort()
	var chosen:String=keys[posmod(hash(c.id+":"+str(r.get("eroded",0))),keys.size())]
	var at:Vector2i=w.Caves.point(chosen)
	if w.Caves.tile(c,at).is_empty():
		w.Caves.extend_geology(c,at);w.Caves.carve(c,at,"chamber",160)
	elif int(w.Caves.tile(c,at).get("mineral",0))>0:return
	r.cells[chosen]=1;r.banks.erase(chosen)
	for d in w.DIRS:
		var q:Vector2i=at+d;var k:String=w.key(q)
		if not bed(c,k) and not w.Caves.tile(c,q).is_empty() and k not in r.banks:r.banks.append(k)
	r.erosion_work-=EROSION_WORK;r.eroded=int(r.get("eroded",0))+1
	w.event("cave_river_eroded","",{"cave":c.id,"cell":w.xy(at),"work":EROSION_WORK})

static func food_amount(w,c:Dictionary,a:Dictionary)->int:
	var n:=0
	for kind in w.Entities.More.water_diet(w,a):n+=int(c.get("river",{}).get("food",{}).get(kind,0))
	return n

static func eat(w,c:Dictionary,a:Dictionary)->bool:
	if not w.Caves.local_body(w,a,c) or a.hunger<18 or not freshwater(w,a) or a.underground.has("motion") or a.underground.has("point_goal") or w.Caves.river_depth(c,w.pos(a.underground.cell))<=0:return false
	var r:Dictionary=c.river
	for kind in w.Entities.More.water_diet(w,a):
		var value:float=w.Entities.More.water_food_value(kind)
		var n:=mini(int(r.get("food",{}).get(kind,0)),w.Profiles.Size.food_meal(a,value,w.Profiles.get_profile(a)))
		if n<=0:continue
		r.food[kind]-=n;r.food_eaten+=n
		w.totals.cave_river_food_eaten=int(w.totals.get("cave_river_food_eaten",0))+n
		a.hunger=maxf(0.0,float(a.hunger)-w.Profiles.Size.food_satiation(a,n,value,w.Profiles.get_profile(a)))
		a.activity="eat_leaf"
		if w.individual!=null:w.Experience.nutrition(w,a,"leaf",float(n)/w.Profiles.Size.demand(a,w.Profiles.get_profile(a)))
		else:w.Waste.intake(w,a,"leaf",float(n))
		w.event("aquatic_grazed",a.uid,{"cave":c.id,"resource":c.id+":river","food_kind":kind,"amount":n})
		return true
	return false

static func valid(w,c:Dictionary,rs:Dictionary,now:int)->bool:
	var r:Dictionary=c.river
	for field in ["last_in","last_out","food_imported","food_eaten","erosion_work","eroded"]:
		if not w.Caves.integral(r.get(field,0)) or int(r.get(field,0))<0:return false
	if int(r.get("last_in",0))>INFLOW_LIMIT or int(r.get("last_out",0))>OUTFLOW_LIMIT:return false
	if r.has("links_scan_at") and (not w.Caves.integral(r.links_scan_at) or r.links_scan_at<0 or r.links_scan_at>now):return false
	if r.has("life_hour") and (not w.Caves.integral(r.life_hour) or r.life_hour>now):return false
	if r.has("links_checked") and not r.links_checked is bool:return false
	if not r.get("food",{}) is Dictionary:return false
	var stock:=0
	for kind in r.get("food",{}):
		if kind not in FOODS or not w.Caves.integral(r.food[kind]) or r.food[kind]<0:return false
		stock+=int(r.food[kind])
	if stock+int(r.get("food_eaten",0))!=int(r.get("food_imported",0)) or stock>r.cells.size()*2:return false
	for e in c.portals:
		if not e.get("aquatic",false):continue
		if not bed(c,w.key(w.pos(e.inside))) or e.get("basin","") not in [r.source,r.outlet]:return false
		var source:Dictionary=rs.get(e.basin,{})
		if not w.key(w.pos(e.surface)) in source.get("environment",{}).get("basin_cells",[]):return false
	return true

static func entry_ok(w,c:Dictionary,a:Dictionary,i:int)->bool:
	if not freshwater(w,a) or not a.alive or a.is_egg or a.hp<=0 or not c.has("river") or int(c.river.stock)<=0:return false
	var e:Dictionary=c.portals[i];var p:Vector2i=w.pos(e.inside);var surface:Vector2i=w.pos(e.surface)
	if not e.get("aquatic",false) or not e.open or not w.Entities.liquid_at(w,surface) or not w.Entities.Basins.supports(w,a,surface):return false
	if not w.Caves.floor_clear(c,a,Vector2(p)*32.0) or w.Caves.occupied(w,c.id,p,a.uid):return false
	for b in w.Caves.cave_records(w,c.id):
		if b.uid==a.uid or not b.alive or b.get("underground",{}).get("cave","")!=c.id:continue
		var ext:Vector3=w.Caves.Body.collision_volume(a)+w.Caves.Body.collision_volume(b)
		var delta:Vector2=(Vector2(p-w.pos(b.underground.cell))*32).abs()
		if delta.x<ext.x-0.002 and delta.y<ext.y-0.002:return false
	return true

static func group_links(w,basin:String)->Array:
	var result:Array=[]
	if basin=="":return result
	for c in w.caves.values():
		if not c.has("river") or int(c.river.stock)<=0:continue
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i]
			if e.get("basin","")!=basin or not e.get("aquatic",false) or not e.open:continue
			result.append({"cave":c.id,"index":i,"goal":w.pos(e.surface)})
	return result

static func choices(w,a:Dictionary,links:Variant=null)->Array:
	var rows:Array=[]
	if not freshwater(w,a) or a.is_egg or a.energy<25 or a.has("underground") or a.has("region_journey") or not a.get("courtship",{}).is_empty() or a.get("leisure_id","")!="" or a.get("play_partner","")!="" or a.has("bird_hunt") or w.Tribes.on_duty(w,a.uid):return rows
	var here:Vector2i=w.pos(a.cell)
	var candidates:Array=group_links(w,w.Entities.Basins.id_at(w,here)) if links==null else links
	for link in candidates:
		var distance:int=w.distance(here,link.goal)
		if distance>12:continue
		var c:Dictionary=w.caves[link.cave]
		if food_amount(w,c,a)<maxi(3,w.Profiles.Size.food_meal(a,4.0,w.Profiles.get_profile(a))/2) or not entry_ok(w,c,a,link.index):continue
		var row:Dictionary=link.duplicate(false);row.distance=distance;rows.append(row)
	rows.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.cave<y.cave)
	return rows

static func native_enter(w,a:Dictionary)->bool:
	if w.minute%30!=0 and not a.has("river_target"):return false
	if not freshwater(w,a) or a.hunger>75 or a.has("rt_walk") or a.has("rt_space"):return false
	for row in choices(w,a):
		if w.pos(a.cell)==row.goal:
			a.erase("river_target")
			if w.Caves.enter(w,a,row.cave,row.index):return true
		else:
			var here:Vector2i=w.pos(a.cell)
			w.approach(a,{"id":"","goal":row.goal},"swim")
			if a.has("rt_walk") or w.pos(a.cell)!=here:a.river_target=row.cave;return true
	a.erase("river_target")
	return false

static func coarse_enter(w,a:Dictionary,minutes:int,links:Array,landing:Callable)->bool:
	if minutes<5 or a.hunger>75 or links.is_empty():return false
	var here:Vector2i=w.pos(a.cell)
	var rows:=choices(w,a,links)
	if rows.is_empty():return false
	var prior:=Reach.water_routes(w,here,{},mini(12,int((minutes-5)/2)),a)
	for row in rows:
		if not prior.has(row.goal):continue
		if not landing.call(a,row.goal):continue
		var route:=Reach.path_from(prior,here,row.goal)
		var prev:=here;var clear:=true
		for q in route:
			if not w.SpatialMotion.solid_clear(w,a,Vector3(prev.x*32,prev.y*32,0),Vector3(q.x*32,q.y*32,0)):
				clear=false;break
			prev=q
		if not clear:continue
		var cost:float=float(route.size())*0.38*w.movement_energy_factor()
		if a.energy<cost+8:continue
		var c:Dictionary=w.caves[row.cave];var e:Dictionary=c.portals[row.index]
		w.Profiles.Size.pay_energy(a,float(a.energy)-cost)
		a.cell=e.surface.duplicate();a.underground={"cave":c.id,"cell":e.inside.duplicate(),"entry":row.index,"since":w.minute,"intent":"shelter"}
		a.activity="swim";a.target="";a.erase("river_target");c.last_used=w.minute
		w.totals.steps+=route.size();w.event("cave_entered",a.uid,{"cave":c.id,"portal":row.index,"aquatic":true,"remote_cohort":true})
		return true
	return false

static func exit_rows(w,c:Dictionary,a:Dictionary)->Array:
	var result:Array=[];var here:Vector2i=w.pos(a.underground.cell)
	for i in range(c.portals.size()):
		var e:Dictionary=c.portals[i]
		if not e.get("aquatic",false) or not e.open or not w.Entities.liquid_at(w,w.pos(e.surface)):continue
		var route:Array=w.Caves.actor_path(w,c,a,here,w.pos(e.inside))
		if not route.is_empty():result.append({"index":i,"route":route})
	result.sort_custom(func(x,y):return x.route.size()<y.route.size())
	return result

static func native_egg(w,c:Dictionary,a:Dictionary,b:Dictionary,child:String,site:Vector2i,catalog:Dictionary)->bool:
	var anchor:Vector2i=w.pos(c.portals[a.underground.entry].surface)
	var uid:String=w.spawn(child,anchor,Rules.egg_gender(catalog,child,w.rng.randi()),true,[a.uid,b.uid])
	if uid=="":return false
	var egg:Dictionary=w.animals[uid];var grown:=egg.duplicate(true);grown.is_egg=false
	if not egg_site(w,c,grown,site):
		w.animals.erase(uid);return false
	egg.underground={"cave":c.id,"cell":w.xy(site),"entry":a.underground.entry,"since":w.minute,"intent":"shelter"}
	w.Tribes.inherit(w,egg);w.totals.births+=1
	w.event("egg_laid",uid,{"cave":c.id,"cell":w.xy(site),"parents":egg.parents,"species":child})
	return true

static func egg_site(w,c:Dictionary,a:Dictionary,site:Vector2i)->bool:
	if not freshwater(w,a) or w.Caves.river_depth(c,site)<=0 or not w.Caves.floor_clear(c,a,Vector2(site)*32.0) or w.Caves.occupied(w,c.id,site,a.uid):return false
	for b in w.Caves.cave_records(w,c.id):
		if b.uid==a.uid or not b.alive or b.get("underground",{}).get("cave","")!=c.id:continue
		var span:Vector3=w.Caves.Body.collision_volume(a)+w.Caves.Body.collision_volume(b)
		var delta:Vector2=(Vector2(site-w.pos(b.underground.cell))*32).abs()
		if delta.x<span.x-0.002 and delta.y<span.y-0.002:return false
	return true

static func pair_ready(w,a:Dictionary)->bool:
	if not a.has("underground") or a.underground.has("motion") or a.underground.has("local_point") or not freshwater(w,a):return false
	var probe:=a.duplicate(false);probe.erase("underground")
	return w.Courtship.ready(w,probe) and int(a.courtship_retry)<=w.minute

static func pair_ok(w,c:Dictionary,a:Dictionary,b:Dictionary,catalog:Dictionary)->bool:
	return a.uid!=b.uid and pair_ready(w,a) and pair_ready(w,b) and b.get("underground",{}).get("cave","")==c.id and w.distance(w.pos(a.underground.cell),w.pos(b.underground.cell))<=3 and w.Caves.river_depth(c,w.pos(a.underground.cell))>0 and w.Caves.river_depth(c,w.pos(b.underground.cell))>0 and Rules.pair_supported(catalog,a,b) and w.Courtship.Traits.willing(a,b,"courtship") and w.Courtship.Traits.willing(b,a,"courtship") and food_amount(w,c,a)>0

static func clutch(w,c:Dictionary,a:Dictionary,b:Dictionary,catalog:Dictionary,spawn:Callable)->int:
	var child:=Rules.offspring_supported(catalog,a,b,w.rng.randi())
	if child=="" or not freshwater(w,{"species_id":child}):return 0
	var n:int=w.Reproduction.begin(w,a,b,child);var born:=0
	if n<=0:return 0
	var sites:Array=c.river.cells.keys();var here:Vector2i=w.pos(a.underground.cell)
	sites.sort_custom(func(x,y):return w.Caves.point(x).distance_squared_to(here)<w.Caves.point(y).distance_squared_to(here))
	for k in sites:
		if born>=n:break
		if w.Caves.occupied(w,c.id,w.Caves.point(k)):continue
		if spawn.call(child,w.Caves.point(k)):born+=1
	w.Reproduction.finish(w,a,b,born)
	if born>0:w.event("cave_river_clutch",a.uid,{"cave":c.id,"partner":b.uid,"count":born})
	return born

static func native_pair(w,c:Dictionary,a:Dictionary)->bool:
	if a.gender!="FEMALE" or not pair_ready(w,a):return false
	var catalog:Dictionary=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
	for b in w.animals.values():
		if not pair_ok(w,c,a,b,catalog):continue
		var pair:Dictionary=a.underground.get("river_pair",{})
		var count:=5+int(pair.get("minutes",0)) if pair.get("partner","")==b.uid and int(pair.get("last",-5))==w.minute-5 else 5
		a.underground.river_pair={"partner":b.uid,"minutes":count,"last":w.minute}
		for parent in [a,b]:
			w.Profiles.Size.pay_energy(parent,maxf(0.0,float(parent.energy)-0.8));parent.activity="courtship"
		w.Courtship.Relations.contact(a,b.uid,5,w.minute);w.Courtship.Relations.contact(b,a.uid,5,w.minute)
		if count>=20:
			a.underground.erase("river_pair")
			clutch(w,c,a,b,catalog,func(child,site):return native_egg(w,c,a,b,child,site,catalog))
		return true
	a.underground.erase("river_pair")
	return false
