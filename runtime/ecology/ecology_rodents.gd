extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const BURROW_GOALS=[Vector2i(3,11),Vector2i(3,10),Vector2i(4,10),Vector2i(4,9),Vector2i(5,9),Vector2i(5,8),Vector2i(6,8),Vector2i(7,8),Vector2i(8,8),Vector2i(9,8),Vector2i(10,8),Vector2i(11,8),Vector2i(11,7),Vector2i(12,7),Vector2i(12,8),Vector2i(8,7),Vector2i(8,6),Vector2i(8,5),Vector2i(8,4),Vector2i(7,4),Vector2i(7,3),Vector2i(8,3),Vector2i(9,3),Vector2i(9,4),Vector2i(13,7),Vector2i(14,7),Vector2i(15,7),Vector2i(15,6),Vector2i(15,5),Vector2i(15,4),Vector2i(15,3),Vector2i(15,2)]
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## Ground-mammal candidate. The burrow, inventory, identities and clock are
## owned by the existing ecology world; no secondary population simulation.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const NURSERY_MINUTES:=360
const SCENT_LIFETIME:=180
const SCENT_BIN:=16
static func _scent_key(p:Vector2i)->String:
	return "%d,%d" % [floori(float(p.x)/SCENT_BIN),floori(float(p.y)/SCENT_BIN)]
static func _scent_keys(trail:Array)->Dictionary:
	var keys:Dictionary={}
	for mark in trail.slice(-3):keys[_scent_key(C.pos(mark.cell))]=true
	return keys
static func _index_scent_actor(index:Dictionary,uid:String,trail:Array)->void:
	for key in index.by_uid.get(uid,{}):
		var bin:Dictionary=index.bins.get(key,{})
		bin.erase(uid)
		if bin.is_empty():index.bins.erase(key)
	var keys:Dictionary=_scent_keys(trail)
	index.by_uid[uid]=keys
	for key in keys:
		if not index.bins.has(key):index.bins[key]={}
		index.bins[key][uid]=true
static func _scent_index(w)->Dictionary:
	var index:Dictionary=w.get_meta("rodent_scent_index",{})
	if not index.is_empty() and is_same(index.get("owner"),w.animals) and int(index.get("count",-1))==w.animals.size():return index
	index={"owner":w.animals,"count":w.animals.size(),"bins":{},"by_uid":{},"ordinal":{}}
	var ordinal:=0
	for uid in w.animals:
		index.ordinal[uid]=ordinal;ordinal+=1
		var trail:Array=w.animals[uid].get("rodent_scent",[])
		if not trail.is_empty():_index_scent_actor(index,uid,trail)
	w.set_meta("rodent_scent_index",index)
	return index
static func scent_candidates(w,here:Vector2i,radius:int)->Array:
	if radius<0:return []
	var index:Dictionary=_scent_index(w)
	var found:Dictionary={}
	var low:=Vector2i(floori(float(here.x-radius)/SCENT_BIN),floori(float(here.y-radius)/SCENT_BIN))
	var high:=Vector2i(floori(float(here.x+radius)/SCENT_BIN),floori(float(here.y+radius)/SCENT_BIN))
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			for uid in index.bins.get("%d,%d" % [x,y],{}):found[uid]=true
	var ids:Array=found.keys()
	ids.sort_custom(func(a,b):return int(index.ordinal.get(a,2147483647))<int(index.ordinal.get(b,2147483647)))
	var result:Array=[]
	for uid in ids:
		if w.animals.has(uid):result.append(w.animals[uid])
	return result
static func mark_scent(w,a:Dictionary)->void:
	var trail:Array=a.get("rodent_scent",[])
	var changed:=false
	while not trail.is_empty() and w.minute-int(trail[0].minute)>SCENT_LIFETIME: trail.pop_front();changed=true
	if not a.has("underground") and a.alive and not a.is_egg and w.minute%15==0:
		if trail.is_empty() or C.pos(trail.back().cell)!=w.pos(a.cell) or w.minute-int(trail.back().minute)>=30:
			trail.append({"cell":a.cell.duplicate(),"minute":w.minute});changed=true
		while trail.size()>13: trail.pop_front();changed=true
	a.rodent_scent=trail
	if changed:
		var index:Dictionary=w.get_meta("rodent_scent_index",{})
		if not index.is_empty() and is_same(index.get("owner"),w.animals) and int(index.get("count",-1))==w.animals.size():_index_scent_actor(index,a.uid,trail)
static func scent_strength(w,a:Dictionary,b:Dictionary)->float:
	var here:Vector2i=w.pos(a.cell); var strength:=0.0
	var radius:int=ceili(w.Birds.Life.Perception.range_px(w,a,"scent")/32.0) if w.expanded_formal_kanto else 12
	if radius<=0:return 0.0
	for mark in b.get("rodent_scent",[]):
		var age:int=w.minute-int(mark.minute)
		var p:=C.pos(mark.cell)
		if age<0 or age>SCENT_LIFETIME or w.distance(here,p)>radius: continue
		# Diffusion uses the actual traversable floor; bodies don't stop
		# smell, solid terrain does. Older and farther traces decay.
		var route:Array=w.route(here,p,false)
		if p!=here and route.is_empty(): continue
		strength=maxf(strength,exp(-float(age)/90.0)*pow(0.78,float(route.size())*12.0/float(radius)))
	return strength
static func viable_nursery(w,a:Dictionary,b:Dictionary,id:String)->bool:
	if not w.caves.has(id): return false
	var c:Dictionary=w.caves[id]
	if c.kind not in ["burrow","hollow"] or c.portals.size()<2 or not compatible_home(w,a,c) or not compatible_home(w,b,c): return false
	var free:=0
	for k in c.tiles:
		var p:=C.point(k)
		if c.tiles[k].room=="nursery" and not C.occupied(w,id,p) and C.fits(c,p,maxf(C.required_width(a),C.required_width(b))): free+=1
	return free>=3
static func cancel_visit(w,a:Dictionary,reason:String)->void:
	var visit:Dictionary=a.get("rodent_visit",{})
	if visit.is_empty(): return
	a.erase("rodent_visit"); a.erase("burrow_pair"); a.rodent_visit_retry=w.minute+180
	var b:Dictionary=w.animals.get(visit.partner,{})
	if b.get("rodent_visit",{}).get("partner","")==a.uid:
		b.erase("rodent_visit"); b.erase("burrow_pair"); b.rodent_visit_retry=w.minute+180
	w.event("rodent_visit_ended",a.uid,{"partner":visit.partner,"cave":visit.cave,"reason":reason})
static func visit_valid(w,a:Dictionary)->bool:
	var v:Dictionary=a.get("rodent_visit",{})
	if v.is_empty(): return false
	var b:Dictionary=w.animals.get(v.partner,{})
	if b.is_empty() or not b.alive or b.get("rodent_visit",{}).get("partner","")!=a.uid or int(v.until)<=w.minute or a.hp<=0 or b.hp<=0 or w.Defense.active(a) or w.Defense.active(b):
		cancel_visit(w,a,"interrupted"); return false
	return true
static func invite_mate(w,a:Dictionary)->bool:
	if a.has("rodent_visit") or not breed_ready(w,a) or w.minute<int(a.get("rodent_visit_retry",0)) or w.minute%30!=0: return false
	var best:Dictionary={}; var best_strength:=0.035
	for b in w.animals.values():
		if b.uid==a.uid or b.gender==a.gender or b.has("rodent_visit") or not Profiles.same_family(a,b) or not breed_ready(w,b) or w.minute<int(b.get("rodent_visit_retry",0)): continue
		if not w.Courtship.Traits.willing(a,b,"courtship") or not w.Courtship.Traits.willing(b,a,"courtship"): continue
		var strength:=scent_strength(w,a,b)
		if not b.has("underground") and w.distance(w.pos(a.cell),w.pos(b.cell))<=4: strength=maxf(strength,0.5) if not w.route(w.pos(a.cell),w.pos(b.cell),false).is_empty() else strength
		if strength<=best_strength: continue
		var home:String=b.get("burrow_home","")
		if not viable_nursery(w,a,b,home): home=a.get("burrow_home","")
		if not viable_nursery(w,a,b,home): continue
		best={"partner":b.uid,"cave":home,"until":w.minute+240}; best_strength=strength
	if best.is_empty(): return false
	a.rodent_visit=best
	w.animals[best.partner].rodent_visit={"partner":a.uid,"cave":best.cave,"until":best.until}
	w.event("rodent_visit_accepted",a.uid,{"partner":best.partner,"cave":best.cave,"strength":best_strength})
	return true
static func dependent(a:Dictionary)->bool:
	return Profiles.rodent(a) and a.alive and not a.is_egg and a.get("rodent_nursery","")!="" and a.get("underground",{}).get("cave","")==a.rodent_nursery and a.stage_age<NURSERY_MINUTES and a.hunger<75 and a.thirst<75
static func child_for(w,a:Dictionary)->Dictionary:
	var best:Dictionary={}; var need:=0.0
	for b in w.animals.values():
		if a.uid not in b.parents or not dependent(b): continue
		var n:=maxf(float(b.hunger)-32.0,float(b.thirst)-34.0)
		if n>need: best=b; need=n
	return best
static func scent_home(w,a:Dictionary)->String:
	var here:Vector2i=w.pos(a.cell); var best:=""; var strength:=0.0
	for c in w.caves.values():
		if not compatible_home(w,a,c): continue
		for e in c.portals:
			if not e.open or not e.has("scent_at"): continue
			var distance:int=w.distance(here,C.pos(e.surface))
			if distance>8: continue
			var route:Array=w.route(here,C.pos(e.surface),false,w.ground_blockers(a.uid))
			if distance>0 and route.is_empty(): continue
			var strength_here:float=exp(-float(w.minute-int(e.scent_at))/180.0)*pow(0.72,route.size())
			if strength_here>maxf(strength,0.035): strength=strength_here; best=c.id
	if best!="":
		a.activity="rodent_sniff"
		w.event("burrow_scent_detected",a.uid,{"cave":best,"strength":strength})
	return best
static func deliver(w,a:Dictionary,b:Dictionary,c:Dictionary)->bool:
	var pack:Dictionary=a.get("cave_food",{})
	if pack.is_empty() or pack.get("child","")!=b.uid or not dependent(b) or a.uid not in b.parents or not a.has("underground") or b.underground.cave!=c.id or a.underground.cave!=c.id or a.underground.has("motion") or b.underground.has("motion") or int(pack.expires)<=w.minute: return false
	var here:=C.pos(a.underground.cell); var there:=C.pos(b.underground.cell)
	if here.distance_to(there)!=1.0:
		var best:=C.SURFACE_NONE; var length:=9999
		for d in C.DIRS:
			var p:Vector2i=there+d
			var route:=C.path(c,here,p,C.required_width(a),C.blocked(w,c.id,a.uid))
			if not route.is_empty() and route.size()<length: best=p; length=route.size()
		if best!=C.SURFACE_NONE: C.request_move(w,a,best); return true
		return false
	C.consume_supply(w,b,pack); b.rodent_feeds=int(b.get("rodent_feeds",0))+1
	a.erase("cave_food"); a.activity="feed_chick"; NutritionSize.pay_energy(a,maxf(0,float(a.energy)-0.8))
	w.event("feed_chick",a.uid,{"child":b.uid,"kind":pack.kind,"amount":pack.amount,"cave":c.id,"from":C.xy(here),"to":C.xy(there)})
	return true
static func install(w)->bool:
	if w.totals.get("rodent_family_installed",false): return true
	var sites:Array=[]
	for r in w.resources.values():
		if r.kind=="seed": sites.append(w.pos(r.cell))
	if sites.size()<4: return false
	for i in range(4):
		var uid:String=w.spawn("RATTATA" if i<2 else "RATICATE",sites[(i*7)%sites.size()],"FEMALE" if i%2==0 else "MALE",false,[],true)
		if uid=="": return false
		w.Birds.remember_tackle(w,w.animals[uid])
		w.event("rodent_founder",uid,{"species":w.animals[uid].species_id})
	w.totals.rodent_family_installed=true
	return true
static func room_goal(w,a:Dictionary,c:Dictionary,kind:String)->Vector2i:
	var u:Dictionary=a.underground; var here:=C.pos(u.cell)
	var best:=C.SURFACE_NONE; var n:=9999
	var blocked:=C.blocked(w,c.id,a.uid)
	for k in c.tiles:
		if c.tiles[k].room!=kind: continue
		var p:=C.point(k)
		var route:=C.path(c,here,p,C.required_width(a),blocked)
		if not route.is_empty() and route.size()<n: n=route.size(); best=p
	return best
static func go_room(w,a:Dictionary,c:Dictionary,kind:String)->bool:
	var p:=room_goal(w,a,c,kind)
	if p==C.SURFACE_NONE: return false
	if C.pos(a.underground.cell)!=p: C.request_move(w,a,p)
	return true
static func compatible_home(w,a:Dictionary,c:Dictionary)->bool:
	if c.kind not in ["burrow","hollow"]: return false
	var owner:Dictionary=w.animals.get(c.owner,{})
	if not owner.is_empty() and owner.alive and c.owner!=a.uid:
		if not Profiles.digs(owner): return false
		# Single-cell work sites are not communal dwellings. Permit sharing
		# only after a real room/second entrance has been constructed.
		if c.portals.size()<2 and c.tiles.size()<24: return false
	for e in c.portals:
		if e.open and float(e.width)>=C.required_width(a): return true
	return false
static func choose_home(w,a:Dictionary)->String:
	var scented:=scent_home(w,a) if Profiles.rodent(a) else ""
	if scented!="": return scented
	var best:=""; var cost:=9999
	for c in w.caves.values():
		if not compatible_home(w,a,c): continue
		for e in c.portals:
			if not e.open or float(e.width)<C.required_width(a): continue
			var d:int=w.distance(w.pos(a.cell),w.pos(e.surface))
			if d<=8 and d<cost and (d==0 or not w.route(w.pos(a.cell),C.pos(e.surface),false,w.ground_blockers(a.uid)).is_empty()): cost=d; best=c.id
	return best
static func approach_home(w,a:Dictionary,id:String)->bool:
	var c:Dictionary=w.caves.get(id,{})
	if c.is_empty(): return false
	if w.minute<int(a.get("burrow_retry",0)) and not w.Defense.active(a): return false
	if c.portals.size()==1 and C.outgoing_waits(w,c,a.uid): return false
	var best:Dictionary={}; var cost:=9999
	for i in range(c.portals.size()):
		var e:Dictionary=c.portals[i]
		if not e.open or float(e.width)<C.required_width(a) or C.occupied(w,id,C.pos(e.inside),a.uid): continue
		var p:=C.pos(e.surface); var here:Vector2i=w.pos(a.cell)
		var d:int=w.distance(here,p)
		if d>=cost or (here!=p and w.route(here,p,false,w.ground_blockers(a.uid)).is_empty()): continue
		best={"index":i,"goal":p}; cost=d
	if best.is_empty(): return false
	if w.pos(a.cell)==best.goal and C.enter(w,a,id,best.index):
		a.burrow_home=id
		if c.owner=="" or not w.animals.get(c.owner,{}).get("alive",false): c.owner=a.uid
		return true
	var before:=Motor.point3(w,a)
	w.approach(a,{"id":"","goal":best.goal},"crawl")
	return a.has("rt_walk") or a.has("rt_space") or Motor.point3(w,a).distance_to(before)>0.001
static func legal_dig_site(w,p:Vector2i)->bool:
	return w.walkable(p) and w.Entities.can_dig(w,p) and (w.resource_at(p)=="" or w.resources.get(w.resource_at(p),{}).get("kind")=="sand") and C.portal_at(w,p).is_empty() and C.clear_surface(w,p) and p!=w.player_obstacle
static func dig_surface(w,a:Dictionary)->bool:
	if not C.can_dig(a) or not C.surface_ready(w,a) or w.caves.size()>=C.capacity(w) or C.required_width(a)>156 or a.energy<24 or a.hunger>=35 or a.thirst>=45: return false
	var p:Vector2i=w.pos(a.cell)
	if not legal_dig_site(w,p):
		a.erase("surface_dig")
		# Reuse the bounded reachable-cell search. A legal site need not be
		# adjacent to the first unsuitable patch of dense vegetation.
		var blocked:Dictionary=w.ground_blockers(a.uid)
		if w.spatial_motion_enabled: blocked.merge(w.SpatialMotion.ground_mask(w,a,true,Rect2i(p-Vector2i(8,8),Vector2i(17,17))),true)
		var sites:Dictionary=Reach.distances(w,p,8,blocked)
		var context:Dictionary={}
		var share_context:bool=w.get_meta("shared_dig_context",true)
		var route_query:Dictionary={}
		var route_blocked:Dictionary={}
		for q in sites:
			if q==p or not legal_dig_site(w,q):continue
			if w.spatial_motion_enabled:
				if context.is_empty() and w.exact_landing_context_enabled:context=w.SpatialMotion.landing_context(w,a)
				if not w.SpatialMotion.landing_clear(w,a,q,context):continue
			var before:=Motor.point3(w,a)
			# Failed route attempts leave every body at its current position.
			# Share the same stationary collision rows with the ordered next
			# candidate; the motor still checks its real swept edge on admission.
			var query:Dictionary={"uid":a.uid,"admission":context} if share_context and not context.is_empty() else {}
			if not query.is_empty() and w.get_meta("exact_immediate_route_reuse",true) and w.get_meta("shared_dig_route_inputs",true):
				if route_query.is_empty():
					route_query=query
					route_blocked=context.blockers.duplicate() if context.has("blockers") else w.ground_blockers(a.uid)
					route_blocked.merge(w.SpatialMotion.ground_mask(w,a,true,Rect2i(),route_query),true)
				query.route_plan={"uid":a.uid,"minute":w.minute,"start":p,"goal":q,"id":"","path":w.route(p,q,false,route_blocked),"blocked":route_blocked}
			w.approach(a,{"id":"","goal":q},"crawl",query)
			if a.has("rt_walk") or a.has("rt_space") or Motor.point3(w,a).distance_to(before)>0.001: return true
			if not share_context:context={}
		return false
	var job:Dictionary=a.get("surface_dig",{})
	if not C.coord(job.get("cell")) or C.pos(job.cell)!=w.pos(a.cell): job={"cell":a.cell.duplicate(),"work":0,"last":-1}; a.surface_dig=job
	if int(job.last)==w.minute: return true
	job.work+=5; job.last=w.minute; w.Entities.disturb(w,p,5); NutritionSize.pay_energy(a,maxf(0,float(a.energy)-2.0)); a.activity="burrow_dig"
	if job.work<30: return true
	var id:String="burrow:%04d"%w.next_cave; w.next_cave+=1
	var width:=maxi(36,ceili(C.required_width(a)+4.0))
	var c:Dictionary={"id":id,"kind":"burrow","size":[17,13],"tiles":{},"portals":[{"surface":a.cell.duplicate(),"inside":[2,11],"width":width,"open":true}],"owner":a.uid,"cache":[],"excavated":1,"created":w.minute,"last_used":w.minute,"dig":{}}
	C.carve(c,Vector2i(2,11),"passage",width)
	w.caves[id]=c; a.erase("surface_dig"); a.burrow_home=id
	w.event("burrow_created",a.uid,{"cave":id,"surface":a.cell.duplicate(),"minutes":30})
	C.enter(w,a,id,0)
	return true
static func surface_tick(w,a:Dictionary)->bool:
	if not w.caves_enabled or not C.can_dig(a): return false
	# Share only the physical shelter/excavation jobs. Other diggers do
	# not inherit rodent food, scent, nursery, or mating behavior.
	if not Profiles.rodent(a):
		if not C.surface_ready(w,a) or a.hunger>=35 or a.thirst>=45 or a.energy<24 or w.minute<int(a.get("burrow_retry",0)): return false
		var shelter_kind:String=Profiles.get_profile(a).get("shelter","ground")
		if shelter_kind not in ["burrow","cave"]: return false
		var home:String=a.get("burrow_home","")
		if not w.caves.has(home) or not compatible_home(w,a,w.caves[home]):
			home=choose_home(w,a); a.erase("burrow_home")
			if home!="": a.burrow_home=home
		if home!="" and approach_home(w,a,home): return true
		return dig_surface(w,a)
	mark_scent(w,a)
	visit_valid(w,a)
	var p:Dictionary=Profiles.get_profile(a)
	if p.has("evolution") and a.level>=p.evolution_level and w.SpatialMotion.stage_clear(w,a,p.evolution,false):
		if w.evolve(a,p.evolution,int(a.level)): return true
	if a.energy<8 or (a.activity=="sleep" and a.energy<20):
		a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return true
	if a.thirst>=50 and (a.hunger<40 or (95.0-a.thirst)/0.22<=(95.0-a.hunger)/Profiles.Size.hunger_step(Profiles.get_profile(a))): w.drink(a); return true
	if a.has("meat_carry"):
		if a.hunger>=40: return w.Meat.release(w,a.meat_carry,a)
		if approach_home(w,a,a.get("burrow_home","")): return true
		w.Meat.release(w,a.meat_carry)
	var meat_checked:bool=a.hunger>=(25 if w.kanto_test_profile else 65)
	var forage_home:String=a.get("burrow_home","")
	if meat_checked and w.Meat.forage(w,a): return true
	if a.hunger>=40: w.eat(a,"seed"); return true
	if not a.leisure_id.is_empty() or a.play_partner!="" or not a.courtship.is_empty(): return false
	var home:String=a.get("burrow_home","")
	if not w.caves.has(home) or not compatible_home(w,a,w.caves[home]):
		home=choose_home(w,a); a.erase("burrow_home")
		if home!="": a.burrow_home=home
	# A failed forage has already searched the same live carcasses. A newly
	# selected home can change the nursery collection rule, so search again.
	if home!="" and (not meat_checked or home!=forage_home) and w.Meat.forage(w,a): return true
	if home!="" and (a.has("material_carry") or a.has("material_job")) and w.Materials.surface_tick(w,a,home): return true
	var daylight:bool=not Climate.active(w,a)
	var child:=child_for(w,a)
	if not child.is_empty() and not a.has("cave_food"):
		var kind:="water" if child.thirst>=34 and child.thirst>child.hunger else "seed"
		if C.collect_supply(w,a,w.nearest(a,kind),child.uid): return true
	if a.has("cave_food") and a.cave_food.has("child"):
		var b:Dictionary=w.animals.get(a.cave_food.child,{})
		if not b.is_empty() and dependent(b) and approach_home(w,a,b.rodent_nursery): return true
		elif b.is_empty() or not dependent(b):
			C.consume_supply(w,a,a.cave_food); a.erase("cave_food"); return true
	if not daylight and a.energy>=55 and not a.has("cave_food"):
		invite_mate(w,a)
	if a.has("rodent_visit") and a.energy>=40 and not a.has("cave_food"):
		if approach_home(w,a,a.rodent_visit.cave): return true
	if home=="" and dig_surface(w,a): return true
	if home!="" and (a.has("cave_food") or daylight or a.energy<45 or a.sleep_pressure>=65 or w.caves[home].tiles.size()<24):
		if approach_home(w,a,home): return true
	if home!="" and a.energy>50 and a.hunger<35 and not a.has("cave_food") and w.caves[home].cache.size()<10:
		var target:Dictionary=w.nearest(a,"seed")
		if not target.is_empty():
			if C.collect_supply(w,a,target): return true
	if home!="" and w.Materials.surface_tick(w,a,home): return true
	if a.energy<40 or a.sleep_pressure>=65:
		a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return true
	if w.Needs.groom(w,a): return true
	a.activity="rest"; Vitals.restore_energy(a,0.45); return true
static func build(w,a:Dictionary,c:Dictionary)->bool:
	if not C.can_dig(a) or c.owner!=a.uid or c.kind!="burrow" or a.energy<30 or a.hunger>=35 or a.thirst>=40 or (not w.expanded_formal_kanto and c.tiles.size()>=72): return false
	var here:=C.pos(a.underground.cell)
	var pending:Dictionary=c.dig
	if not pending.is_empty():
		var target:=C.pos(pending.cell)
		if here.distance_to(target)==1.0: return C.excavate(w,a,c.id,target)
		for d in C.DIRS:
			var p:Vector2i=target+d
			if not C.path(c,here,p,C.required_width(a),C.blocked(w,c.id,a.uid)).is_empty():
				C.request_move(w,a,p); return true
		c.dig={}
	# Ordered compact rooms, linked by the same excavated floor graph.
	var goals:Array=BURROW_GOALS
	for target in goals:
		if c.tiles.has(C.key(target)): continue
		for d in C.DIRS:
			var p:Vector2i=target+d
			if not C.fits(c,p,C.required_width(a)): continue
			if p==here: return C.excavate(w,a,c.id,target)
			if not C.path(c,here,p,C.required_width(a),C.blocked(w,c.id,a.uid)).is_empty():
				C.request_move(w,a,p); return true
		return false
	if c.portals.size()==1 and here==Vector2i(15,2):
		var surface:=C.free_surface(w,C.pos(c.portals[0].surface)+Vector2i(5,2))
		if surface!=C.SURFACE_NONE:
			var job:Dictionary=a.get("exit_dig",{"work":0,"last":-1})
			if job.last!=w.minute: job.work+=5; job.last=w.minute; NutritionSize.pay_energy(a,maxf(0,float(a.energy)-2.0))
			a.exit_dig=job; a.activity="crawl"
			if job.work>=30:
				c.portals.append({"surface":C.xy(surface),"inside":[15,2],"width":int(C.tile(c,here).width),"open":true})
				a.erase("exit_dig"); w.event("burrow_escape_opened",a.uid,{"cave":c.id,"cell":C.xy(surface)})
			return true
	elif c.portals.size()==1 and not C.path(c,here,Vector2i(15,2),C.required_width(a),C.blocked(w,c.id,a.uid)).is_empty():
		C.request_move(w,a,Vector2i(15,2)); return true
	if w.expanded_formal_kanto and a.energy>=65 and (not c.dig.is_empty() or w.optional_due(a,30)):
		return C.mountain_dig(w,a,c)
	return false
static func underground_tick(w,a:Dictionary,c:Dictionary)->bool:
	c.last_used=w.minute
	mark_scent(w,a)
	visit_valid(w,a)
	var here:=C.pos(a.underground.cell)
	if dependent(a):
		a.activity="chick_beg" if a.hunger>=32 or a.thirst>=34 else "rest"
		Vitals.restore_energy(a,0.7)
		return true
	if a.has("rodent_nursery"):
		a.erase("rodent_nursery")
		w.event("rodent_independent",a.uid,{"cave":c.id,"feeds":a.get("rodent_feeds",0)})
	if a.thirst>=48: return false
	if a.has("meat_carry"):
		if a.hunger>=38: return w.Meat.release(w,a.meat_carry,a)
		if w.Meat.deposit(w,a) or go_room(w,a,c,"storage"): return true
		w.Meat.release(w,a.meat_carry)
	if a.hunger>=38:
		if C.eat_cache(w,a): return true
		if not c.cache.is_empty() and go_room(w,a,c,"storage"): return true
		if w.Meat.forage_cave(w,a,c): return true
		return false
	if a.has("cave_food"):
		if a.cave_food.has("child"):
			var b:Dictionary=w.animals.get(a.cave_food.child,{})
			if not b.is_empty() and dependent(b):
				if deliver(w,a,b,c): return true
				return false
			C.consume_supply(w,a,a.cave_food); a.erase("cave_food"); return true
		if C.deposit(w,a): return true
		if c.cache.size()<20 and go_room(w,a,c,"storage"): return true
	if w.environment_enabled and w.Materials.underground_tick(w,a,c): return true
	var child:=child_for(w,a)
	if not child.is_empty():
		if child.hunger>=32 and child.hunger>=child.thirst and not c.cache.is_empty():
			if C.tile(c,here).room=="storage":
				var pack:Dictionary=c.cache.pop_front(); pack.child=child.uid; a.cave_food=pack
				return true
			if go_room(w,a,c,"storage"): return true
		return false
	if a.has("rodent_visit") and a.energy>=40:
		if a.rodent_visit.cave!=c.id: return false
		if mate_tick(w,a,c): return true
		if go_room(w,a,c,"nursery"): return true
	# Finish a recovery bout before starting another round of digging. The
	# previous 30/45 thresholds oscillated between work and one tick of sleep.
	if a.energy<40 or a.sleep_pressure>=65 or (a.activity=="sleep" and a.energy<72):
		if go_room(w,a,c,"rest") and C.tile(c,here).room!="rest": return true
		a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return true
	if c.tiles.size()<24 and build(w,a,c): return true
	if not Climate.active(w,a):
		if go_room(w,a,c,"rest") and C.tile(c,here).room!="rest": return true
		a.activity="sleep"; Vitals.restore_energy(a,1.5,true); return true
	if c.owner==a.uid and C.tile(c,here).stability<85 and a.energy>=35:
		C.tile(c,here).stability=mini(100,int(C.tile(c,here).stability)+5)
		NutritionSize.pay_energy(a,maxf(0,float(a.energy)-2.0)); a.activity="burrow_dig"
		w.event("burrow_repaired",a.uid,{"cave":c.id,"cell":C.xy(here)})
		return true
	if mate_tick(w,a,c): return true
	if build(w,a,c): return true
	return false

static func breed_ready(w,a:Dictionary)->bool:
	return Profiles.rodent(a) and w.Reproduction.ready(w,a)
static func meet(w,a:Dictionary,b:Dictionary,c:Dictionary)->bool:
	var here:=C.pos(a.underground.cell); var there:=C.pos(b.underground.cell)
	if here.distance_to(there)==1.0: return true
	var best:=C.SURFACE_NONE; var length:=9999
	for d in C.DIRS:
		var p:Vector2i=there+d
		if C.tile(c,p).get("room")!="nursery": continue
		var route:=C.path(c,here,p,C.required_width(a),C.blocked(w,c.id,a.uid))
		if not route.is_empty() and route.size()<length: best=p; length=route.size()
	if best!=C.SURFACE_NONE: C.request_move(w,a,best)
	return false
static func mate_tick(w,a:Dictionary,c:Dictionary)->bool:
	if not breed_ready(w,a) or c.kind not in ["burrow","hollow"]: return false
	if a.gender=="MALE":
		for b in w.animals.values():
			if b.gender=="FEMALE" and Profiles.same_family(a,b) and breed_ready(w,b) and b.get("underground",{}).get("cave","")==c.id:
				if C.tile(c,C.pos(b.underground.cell)).get("room")=="nursery": meet(w,a,b,c); return true
				return go_room(w,a,c,"nursery")
		return false
	if a.gender!="FEMALE": return false
	var here:=C.pos(a.underground.cell)
	if C.tile(c,here).room!="nursery": return go_room(w,a,c,"nursery")
	var mate:Dictionary={}
	for b in w.animals.values():
		if b.uid==a.uid or b.gender!="MALE" or not Profiles.same_family(a,b) or not breed_ready(w,b) or b.get("underground",{}).get("cave","")!=c.id or b.underground.has("motion"): continue
		if C.pos(b.underground.cell).distance_to(here)!=1.0 or C.tile(c,C.pos(b.underground.cell)).room!="nursery": continue
		if not w.Courtship.Traits.willing(a,b,"courtship") or not w.Courtship.Traits.willing(b,a,"courtship"): continue
		mate=b; break
	if mate.is_empty(): a.erase("burrow_pair"); return false
	var j:Dictionary=a.get("burrow_pair",{})
	if j.get("partner")!=mate.uid or int(j.get("last",-99))!=w.minute-5: j={"partner":mate.uid,"minutes":0,"last":w.minute-5}
	j.minutes+=5; j.last=w.minute; a.burrow_pair=j
	a.activity="courtship"; mate.activity="courtship"
	w.Relations.contact(a,mate.uid,5,w.minute,j.minutes==20)
	w.Relations.contact(mate,a.uid,5,w.minute,j.minutes==20)
	if j.minutes<20: return true
	a.erase("burrow_pair")
	var species:String=Profiles.offspring(a)
	var target:int=w.Reproduction.begin(w,a,mate,species) if w.kanto_test_profile else 1
	if target<=0:return false
	var born:=0
	for k in c.tiles:
		if born>=target:break
		var p:=C.point(k)
		if c.tiles[k].room!="nursery" or C.occupied(w,c.id,p):continue
		var uid:String=w.spawn(species,w.pos(a.cell),"FEMALE" if w.rng.randi_range(0,1)==0 else "MALE",true,[a.uid,mate.uid])
		if uid=="":continue
		var egg:Dictionary=w.animals[uid];var adult:=egg.duplicate(true);adult.is_egg=false
		if not C.fits(c,p,C.required_width(adult)) or C.path(c,p,C.pos(c.portals[0].inside),C.required_width(adult)).is_empty():w.animals.erase(uid);continue
		egg.underground={"cave":c.id,"cell":C.xy(p),"entry":a.underground.entry,"since":w.minute,"intent":"shelter"}
		egg.burrow_home=c.id;w.Tribes.inherit(w,egg)
		w.totals.births+=1;born+=1;w.event("egg_laid",uid,{"parents":[a.uid,mate.uid],"cave":c.id,"cell":C.xy(p)})
	w.Reproduction.finish(w,a,mate,born)
	if born>0:cancel_visit(w,a,"egg_laid")
	return born>0
