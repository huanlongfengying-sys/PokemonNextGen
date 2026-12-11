extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## Multi-participant physical games. No progress or benefit while merely
## travelling to the venue. Game state belongs to the existing leisure session.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Dynamics=preload("res://runtime/ecology/ecology_body_dynamics.gd")
const MODES=["hide_seek","race","chase"]

static func chase_peer(w,a:Dictionary,b:Dictionary)->bool:
	if a.uid==b.uid or not Profiles.mobile(b) or Profiles.flies(a)!=Profiles.flies(b): return false
	if w.distance(w.pos(a.cell),w.pos(b.cell))>4: return false
	if b.hunger>=30 or b.thirst>=40 or b.energy<65 or b.leisure_id!="" or b.activity!="rest" or w.duel_of(b.uid)!="": return false
	return Traits.willing(a,b,"social") and Traits.willing(b,a,"social")

static func chase_field(w,center:Vector2i)->bool:
	var count:=0
	for y in range(-2,3):
		for x in range(-2,3):
			if w.walkable(center+Vector2i(x,y)): count+=1
	return count>=16

static func grass_sites(w,center:Vector2i)->Array:
	var sites:Array=[]
	var ids:Array=w.indexed_resource_ids("grass",center,10) if w.expanded_formal_kanto and w.get_meta("exact_local_leisure",true) else w.resources.keys()
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind=="grass" and r.stock>0 and w.distance(center,w.pos(r.cell))<=10: sites.append(r.id)
	sites.sort_custom(func(x,y):return w.distance(center,w.pos(w.resources[x].cell))<w.distance(center,w.pos(w.resources[y].cell)) if w.distance(center,w.pos(w.resources[x].cell))!=w.distance(center,w.pos(w.resources[y].cell)) else x<y)
	return sites

static func free_lane(w,start:Vector2i,d:Vector2i,occupied:Dictionary)->Array:
	var lane:Array=[]
	for i in range(6):
		var p:=start+d*i
		if not w.walkable(p) or occupied.has(w.key(p)): return []
		lane.append(w.xy(p))
	return lane
static func motion_credit(a:Dictionary,state:Dictionary,key:String,credit:float,pace:float,direction:Vector2)->float:
	# Existing five-minute compatibility clock: pace is cells/tick, not the
	# yet-to-be-calibrated global real-time speed. Inertia limits the actual
	# cell credit, so it affects arrival time and is not cosmetic animation.
	var velocity:=Dynamics.unpack(state.get(key,[0.0,0.0]))
	var desired:=direction.normalized()*pace
	velocity=Dynamics.advance(a,velocity,desired,0.5,Profiles.get_profile(a))
	state[key]=Dynamics.pack(velocity)
	return snappedf(minf(1.999,credit+maxf(0.0,velocity.dot(direction.normalized()))),0.001)

static func race_venue_available(w,a:Dictionary)->bool:
	var center:Vector2i=w.pos(a.cell)
	for d in w.DIRS:
		var side:=Vector2i(-d.y,d.x)
		var gap:int=(maxi(2 if side.x==0 else 3,ceili((w.SpatialMotion.volume(a).y if side.x==0 else w.SpatialMotion.volume(a).x)*2.0/32.0)) if w.spatial_motion_enabled else 3) if Profiles.flies(a) else 1
		if w.size_variation_enabled:
			var v:Vector3=w.SpatialMotion.volume(a); gap=maxi(gap,ceili((v.y if side.x==0 else v.x)*2.0/32.0))
		if free_lane(w,center,d,{}).is_empty(): continue
		for sign_value in [-1,1]:
			if not free_lane(w,center+side*gap*sign_value,d,{}).is_empty(): return true
	return false

static func configure(w,s:Dictionary)->bool:
	var ids:Array=s.members.keys(); ids.sort()
	if ids.size()<2: return false
	var center:Vector2i=w.pos(s.center)
	if s.mode=="chase":
		if not chase_field(w,center): return false
		for uid in ids:
			if Profiles.flies(w.animals[uid])!=Profiles.flies(w.animals[ids[0]]): return false
		s.game={"phase":"assemble","order":ids,"runner":0,"round_steps":0,"round_ticks":0,"rounds":[],"started":-1,"credit":{}}
		for uid in ids: s.game.credit[uid]=0.0
		return true
	if s.mode=="hide_seek":
		var sites:=grass_sites(w,center)
		# A public, bounded playing field. Searching an entire forest makes
		# short-lived larvae abandon the game before a feasible round ends.
		sites=sites.filter(func(id):return w.pos(w.resources[id].cell)!=center)
		sites=sites.slice(0,maxi(3,ids.size()+1))
		if sites.size()<ids.size(): return false
		# The seekers inspect sites in travel order, not based on actual occupancy.
		# Hiders choose from the same public set, according to their own preferences.
		var seeker:String=ids[0]; var used:Dictionary={}; used[w.key(center)]=true
		var hiders:Dictionary={}
		for uid in ids.slice(1):
			var a:Dictionary=w.animals[uid]; var options:Array=[]
			for id in sites:
				var p:Vector2i=w.pos(w.resources[id].cell)
				if w.Defense.claimed(w,id,uid): continue
				if w.size_variation_enabled and not w.Habitat.fits_cover(a,w.resources[id]): continue
				if used.has(w.key(p)) or (p!=w.pos(a.cell) and w.route(w.pos(a.cell),p,false).is_empty()): continue
				options.append({"id":id,"score":Traits.fraction(a,"hiding:"+id)*6.0-float(w.distance(center,p))*0.2})
			options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.id<y.id)
			if options.is_empty(): return false
			var site:String=options[0].id; var p:Vector2i=w.pos(w.resources[site].cell)
			hiders[uid]=site; used[w.key(p)]=true
		s.members[seeker].slot=w.xy(center)
		for uid in hiders: s.members[uid].slot=w.resources[hiders[uid]].cell.duplicate()
		s.game={"phase":"assemble","seeker":seeker,"hiders":hiders,"sites":sites,"index":0,"found":[],"inspections":0}
		return true
	# Race: choose actual parallel six-cell lanes, reserve every course cell.
	# Use the actual directional footprint: two cells vertically or three
	# horizontally for the existing winged model, never smaller collision bodies.
	var winged:bool=Profiles.flies(w.animals[ids[0]])
	for uid in ids:
		if Profiles.flies(w.animals[uid])!=winged: return false
	var best_lanes:Dictionary={}; var best_cost:=INF
	for d in w.DIRS:
		var side:=Vector2i(-d.y,d.x); var lanes:Dictionary={}; var occupied:Dictionary={}
		var gap:int=(2 if side.x==0 and w.spatial_motion_enabled else 3) if winged else 1
		if w.spatial_motion_enabled and (winged or w.size_variation_enabled):
			for uid in ids:
				var volume:Vector3=w.SpatialMotion.volume(w.animals[uid])
				gap=maxi(gap,ceili((volume.y if side.x==0 else volume.x)*2.0/32.0))
		var cost:=0.0
		for uid in ids:
			var found:Array=[]
			var best_path_cost:=INF
			for offset in [0,1,-1,2,-2,3,-3,4,-4]:
				var p:Vector2i=center+side*int(offset)*gap
				if w.distance(center,p)>8: continue
				var lane:=free_lane(w,p,d,occupied)
				if lane.is_empty(): continue
				var a:Dictionary=w.animals[uid]; var start:Vector2i=w.pos(a.cell)
				var route:Array=w.route(start,p,winged,w.ground_blockers(uid) if w.spatial_motion_enabled and not winged else {})
				if start!=p and route.is_empty(): continue
				if not w.spatial_motion_enabled: found=lane; best_path_cost=float(route.size()); break
				var lane_cost:float=float(route.size())+absf(float(offset))*0.15
				if winged and a.attached!="": lane_cost+=2.0
				if lane_cost<best_path_cost: found=lane; best_path_cost=lane_cost
			if found.is_empty(): break
			cost+=best_path_cost
			lanes[uid]={"path":found,"step":0,"credit":0.0,"finished":-1}
			for p in found: occupied[w.key(w.pos(p))]=true
		if lanes.size()!=ids.size(): continue
		if cost<best_cost: best_cost=cost; best_lanes=lanes
		if not w.spatial_motion_enabled: break
	if best_lanes.is_empty(): return false
	for uid in ids: s.members[uid].slot=best_lanes[uid].path[0].duplicate()
	s.game={"phase":"assemble","lanes":best_lanes,"winged":winged,"started":-1}
	return true

static func move_to(w,a:Dictionary,goal:Vector2i,action:String,target:String)->bool:
	if w.pos(a.cell)==goal: return w.SpatialMotion.arrive(w,a,goal,action in ["race_fly","chase"] and Profiles.flies(a)) if w.spatial_motion_enabled else true
	w.approach(a,{"id":target,"goal":goal},action)
	return false

static func reward(w,s:Dictionary,uid:String,others:Array)->void:
	var a:Dictionary=w.animals[uid]; var m:Dictionary=s.members[uid]
	var cat:String="exploration" if s.mode=="hide_seek" else "exercise"
	var joy:float=6.5*float(Traits.interest(a,cat))*maxf(0.12,1.0-float(a.activity_saturation[cat])/100.0)
	a.entertainment=minf(100,float(a.entertainment)+joy)
	a.activity_saturation[cat]=minf(100,float(a.activity_saturation[cat])+3.2)
	NutritionSize.pay_energy(a,maxf(0,float(a.energy)-(1.0 if s.mode=="hide_seek" else 1.6))); a.hunger=minf(100,float(a.hunger)+0.15)
	Traits.practice(a,s.mode,5)
	m.minutes=int(m.minutes)+5
	w.totals.leisure_modes[s.mode]=int(w.totals.leisure_modes.get(s.mode,0))+5
	var nearby:=false
	for other in others:
		if other==uid or not w.animals.has(other) or w.distance(w.pos(a.cell),w.pos(w.animals[other].cell))>3: continue
		nearby=true; Relations.contact(a,other,5,w.minute)
		m.contacts[other]=int(m.contacts.get(other,0))+5
	if nearby: a.social=minf(100,float(a.social)+4.0)

static func inspect_goal(w,s:Dictionary,site:String)->Array:
	var r:Dictionary=w.resources[site]; var p:Vector2i=w.pos(r.cell)
	var a:Dictionary=w.animals[s.game.seeker]; var start:Vector2i=w.pos(a.cell)
	var occupied:Dictionary={}
	for uid in s.members:
		if uid!=a.uid: occupied[w.key(w.pos(w.animals[uid].cell))]=true
	var best:=Vector2i(-1,-1); var length:=999
	var blockers:Dictionary=w.ground_blockers(a.uid) if w.spatial_motion_enabled else {}
	for d in w.DIRS:
		var candidate:Vector2i=p+d
		if not w.walkable(candidate) or occupied.has(w.key(candidate)) or blockers.has(w.key(candidate)): continue
		var path:Array=w.route(start,candidate,false,blockers)
		if candidate!=start and path.is_empty(): continue
		if path.size()<length: length=path.size(); best=candidate
	return w.xy(best) if best.x>=0 else []

# Continuous race timing belongs to the real motor, not the five-minute
# decision tick. The logical lane cursor commits only on physical arrival.
static func race_clock(w)->int:
	return int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
static func race_arrived(w,a:Dictionary)->bool:
	var session:Dictionary=w.activities.get(a.leisure_id,{})
	if session.get("mode","")!="race" or session.get("game",{}).get("phase","")!="race": return false
	var g:Dictionary=session.game
	if not g.lanes.has(a.uid): return false
	var lane:Dictionary=g.lanes[a.uid]
	if lane.finished>=0: return true
	if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): return true
	if not g.has("start_tick"): g.start_tick=race_clock(w)
	var next_step:int=int(lane.step)+1
	if next_step>=lane.path.size(): return true
	var goal:Vector2i=w.pos(lane.path[next_step])
	if w.pos(a.cell)==goal and not a.has("rt_position") and (not g.winged or w.SpatialMotion.airborne(a)):
		lane.step=next_step; lane.stalled=0; session.members[a.uid].slot=a.cell.duplicate()
		if next_step==lane.path.size()-1:
			lane.finished=w.minute; lane.finish_tick=race_clock(w)
			w.event("race_finished",a.uid,{"session":session.id,"elapsed":w.minute-int(g.started),"physics_ticks":int(lane.finish_tick)-int(g.start_tick)})
			return true
		goal=w.pos(lane.path[next_step+1])
	w.approach(a,{"id":session.id,"goal":goal,"strict_route":true,"keep_air":g.winged},"race_fly" if g.winged else "race_run")
	return true

## Returns "continue", "complete", or "cancel". Caller owns registry removal.
static func tick(w,s:Dictionary)->String:
	if s.members.size()<2: return "cancel"
	if not s.has("game") and not configure(w,s): return "cancel"
	var g:Dictionary=s.game; var ids:Array=s.members.keys(); ids.sort()
	# If an actual need interrupts anyone, safely cancel the round. Do not
	# replace departing participants with phantom actors or complete it.
	if s.mode=="hide_seek":
		if not s.members.has(g.seeker) or g.hiders.size()!=ids.size()-1: return "cancel"
		for uid in g.hiders:
			if not s.members.has(uid): return "cancel"
			var r:Dictionary=w.resources.get(g.hiders[uid],{})
			if r.is_empty() or r.stock<=0 or not w.Habitat.fits_cover(w.animals[uid],r): return "cancel"
	elif s.mode=="race":
		if g.lanes.size()!=ids.size(): return "cancel"
		for uid in ids:
			if not g.lanes.has(uid): return "cancel"
	if g.phase=="assemble":
		var arrived:=true
		for uid in ids:
			var a:Dictionary=w.animals[uid]; var goal:Vector2i=w.pos(s.members[uid].slot)
			if not move_to(w,a,goal,"race_fly" if Profiles.flies(a) and s.mode in ["race","chase"] else "fly" if Profiles.flies(a) else "seek_play",s.id): arrived=false; continue
			w.detach(a)
			if s.mode=="hide_seek" and uid!=g.seeker: a.activity="hide"; a.target=g.hiders[uid]
			else: a.activity="game_ready"; a.target=s.id
		if arrived:
			g.phase="search" if s.mode=="hide_seek" else "chase" if s.mode=="chase" else "race"
			g.started=w.minute
			if w.continuous_space_enabled and s.mode=="race":
				g.start_tick=race_clock(w)
				for uid in ids: race_arrived(w,w.animals[uid])
			if not w.totals.has("games_started"): w.totals.games_started={}
			w.totals.games_started[s.mode]=int(w.totals.games_started.get(s.mode,0))+1
			w.event("game_started",ids[0],{"session":s.id,"mode":s.mode,"participants":ids.duplicate()})
		return "continue"
	if s.mode=="chase": return chase_tick(w,s,ids)
	if s.mode=="hide_seek":
		var seeker:Dictionary=w.animals[g.seeker]
		for uid in g.hiders:
			var a:Dictionary=w.animals[uid]
			if w.pos(a.cell)!=w.pos(w.resources[g.hiders[uid]].cell): return "cancel"
			a.activity="hide" if uid not in g.found else "game_found"; a.target=g.hiders[uid]
		if int(g.index)>=g.sites.size(): return "complete" if g.found.size()==g.hiders.size() else "cancel"
		var site:String=g.sites[int(g.index)]
		var goal:=inspect_goal(w,s,site)
		if goal.is_empty(): g.index=int(g.index)+1; return "continue"
		s.members[seeker.uid].slot=goal.duplicate()
		if not move_to(w,seeker,w.pos(goal),"game_search",site): return "continue"
		seeker.activity="game_search"; seeker.target=site
		var r:Dictionary=w.resources[site]; r.interactions=int(r.get("interactions",0))+1; r.last_interaction=w.minute
		g.inspections=int(g.inspections)+1; g.index=int(g.index)+1
		var found:Array=[]
		for uid in g.hiders:
			if g.hiders[uid]==site and uid not in g.found and w.pos(w.animals[uid].cell)==w.pos(r.cell):
				g.found.append(uid); found.append(uid); w.animals[uid].activity="game_found"
		reward(w,s,seeker.uid,found)
		for uid in found: reward(w,s,uid,[seeker.uid])
		w.event("hide_inspected",seeker.uid,{"session":s.id,"site":site,"found":found.duplicate()})
		if g.found.size()==g.hiders.size(): return "complete"
		return "continue"
	var finished:=0; var moved:Array=[]
	for uid in ids:
		var a:Dictionary=w.animals[uid]; var lane:Dictionary=g.lanes[uid]
		if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): continue
		if w.continuous_space_enabled:
			if int(lane.step)>int(lane.get("settled_step",0)):
				moved.append(uid); lane.settled_step=int(lane.step)
			if lane.finished>=0: finished+=1; a.activity="game_found"; continue
			race_arrived(w,a)
			if not a.has("rt_walk") and not a.has("rt_space"):
				lane.stalled=int(lane.get("stalled",0))+1
				if lane.stalled>=8: return "cancel"
			continue
		if lane.finished>=0: finished+=1; a.activity="game_found"; continue
		var stats:Dictionary=w.individual.stats(a)
		var pace:float=clampf(0.48+float(stats.SPEED)/180.0+Traits.skill(a,"race")*0.15+float(a.energy)/500.0,0.55,1.0)
		if w.size_variation_enabled:
			var direction:=Vector2(w.pos(lane.path[1])-w.pos(lane.path[0]))
			lane.credit=motion_credit(a,lane,"motor",float(lane.credit),pace,direction)
		else: lane.credit=snappedf(minf(1.999,float(lane.credit)+pace),0.001)
		if float(lane.credit)<1.0: a.activity="game_ready"; continue
		a.activity="race_fly" if g.winged else "race_run"
		var next:int=int(lane.step)+1
		if next>=lane.path.size(): return "cancel"
		var old:Vector2i=w.pos(a.cell)
		if old!=w.pos(lane.path[int(lane.step)]) or not w.walkable(w.pos(lane.path[next])): return "cancel"
		w.approach(a,{"id":s.id,"goal":w.pos(lane.path[next]),"strict_route":true},a.activity)
		if w.pos(a.cell)==old and w.spatial_motion_enabled and g.winged:
			if w.size_variation_enabled: lane.motor=[0.0,0.0]
			lane.stalled=int(lane.get("stalled",0))+1
			if lane.stalled>=8: return "cancel"
			continue
		if w.pos(a.cell)!=w.pos(lane.path[next]) or w.distance(old,w.pos(a.cell))!=1: return "cancel"
		lane.stalled=0
		lane.step=next; lane.credit=snappedf(float(lane.credit)-1.0,0.001)
		s.members[uid].slot=a.cell.duplicate(); moved.append(uid)
		if next==lane.path.size()-1:
			lane.finished=w.minute; finished+=1
			w.event("race_finished",uid,{"session":s.id,"elapsed":w.minute-int(g.started)})
	for uid in moved: reward(w,s,uid,moved)
	if finished==ids.size(): return "complete"
	return "continue"

static func body_location(w,a:Dictionary)->Vector3:
	return w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
static func tag_reachable(w,a:Dictionary,b:Dictionary)->bool:
	if w.size_variation_enabled:
		if Profiles.flies(a) and (not w.SpatialMotion.airborne(a) or not w.SpatialMotion.airborne(b)): return false
		var separation:Vector3=(body_location(w,a)-body_location(w,b)).abs()
		var reach:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
		return not w.SpatialMotion.overlaps(a,body_location(w,a),b,body_location(w,b)) and separation.z<=reach.z*0.5 and (separation-reach).max(Vector3.ZERO).length()<=24.0
	if not w.spatial_motion_enabled or not Profiles.flies(a): return w.distance(w.pos(a.cell),w.pos(b.cell))==1
	if not w.SpatialMotion.airborne(a) or not w.SpatialMotion.airborne(b): return false
	var d:Vector3=(body_location(w,a)-body_location(w,b)).abs()
	var extent:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	# Near-tag: actual neighbouring wing/body reach, at comparable altitude.
	# Different flight bands cannot tag just because the grid cells touch.
	var gap:Vector3=(d-extent).max(Vector3.ZERO)
	return d.z<=extent.z*0.5 and gap.length()<=32.0 and d.length()<=100.0
static func pursuit_near(w,a:Dictionary,b:Dictionary)->bool:
	if w.size_variation_enabled:
		var separation:Vector3=(body_location(w,a)-body_location(w,b)).abs()
		var span:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
		return separation.z<=w.SpatialMotion.HEIGHT_PX and (separation-span).max(Vector3.ZERO).length()<=80.0
	if not w.spatial_motion_enabled or not Profiles.flies(a): return w.distance(w.pos(a.cell),w.pos(b.cell))<=3
	var d:Vector3=body_location(w,a)-body_location(w,b)
	return absf(d.z)<=w.SpatialMotion.HEIGHT_PX and d.length()<=112.0
static func physical_chase_options(w,s:Dictionary,a:Dictionary,runner:String,ids:Array)->Array:
	var here:Vector2i=w.pos(a.cell); var old_band:int=a.flight_level
	var from:=body_location(w,a); var context:Array=w.SpatialMotion.sweep_context(w,a)
	var options:Array=[]
	var cells:Array=[]
	for d in w.DIRS: cells.append(here+d)
	cells.append(here)
	for p in cells:
		if not w.walkable(p,true) or p==w.player_obstacle or w.distance(p,w.pos(s.center))>5: continue
		for band in [old_band,old_band-1,old_band+1]:
			if band<0 or band>=w.SpatialMotion.BANDS or (p==here and band==old_band): continue
			var dest:Vector3=w.SpatialMotion.location(w,a,p,band,true)
			if not w.SpatialMotion.permits(w,a,from,dest,context): continue
			var score:float=-dest.distance_to(body_location(w,w.animals[runner]))/32.0
			if a.uid==runner:
				score=99.0
				for uid in ids:
					if uid!=a.uid: score=minf(score,dest.distance_to(body_location(w,w.animals[uid]))/32.0)
				score-=float(w.distance(p,w.pos(s.center)))*0.35
				# The runner stays in the playing field, not permanently high above it.
				score-=absf(float(band-old_band))*1.5
			else: score-=absf(float(band-old_band))*0.15
			if p==here: score-=0.9
			options.append({"p":p,"band":band,"score":score})
	options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.band<y.band if x.band!=y.band else w.key(x.p)<w.key(y.p))
	return options
static func chase_tick(w,s:Dictionary,ids:Array)->String:
	var g:Dictionary=s.game
	if ids!=g.order: return "cancel"
	var runner:String=ids[int(g.runner)]
	var order:Array=[runner]+ids.filter(func(id):return id!=runner)
	var moved:Array=[]; var pursued:=false
	for uid in order:
		var a:Dictionary=w.animals[uid]; var here:Vector2i=w.pos(a.cell)
		if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): continue
		if here!=w.pos(s.members[uid].slot):
			if not w.continuous_space_enabled or w.distance(here,w.pos(s.members[uid].slot))!=1 or a.has("rt_position"): return "cancel"
			s.members[uid].slot=a.cell.duplicate(); moved.append(uid)
			if uid!=runner and pursuit_near(w,a,w.animals[runner]): pursued=true
			reward(w,s,uid,ids)
			continue
		var pace:float=clampf(0.65+float(w.individual.stats(a).SPEED)/180.0+Traits.skill(a,"chase")*0.1,0.65,1.0)
		if not w.size_variation_enabled: g.credit[uid]=snappedf(minf(1.99,float(g.credit[uid])+pace),0.001)
		elif not g.has("motors"): g.motors={}
		a.activity="game_ready"; a.target=runner if uid!=runner else ids[(int(g.runner)+1)%ids.size()]
		if not w.size_variation_enabled and float(g.credit[uid])<1.0: continue
		if w.spatial_motion_enabled and Profiles.flies(a) and w.SpatialMotion.airborne(a) and a.attached=="":
			var physical_options:=physical_chase_options(w,s,a,runner,ids)
			if physical_options.is_empty():
				if w.size_variation_enabled: g.credit[uid]=motion_credit(a,g.motors,uid,float(g.credit[uid]),pace,Vector2.ZERO)
				continue
			var option:Dictionary=physical_options[0]
			if option.p==here:
				if w.size_variation_enabled: g.credit[uid]=motion_credit(a,g.motors,uid,float(g.credit[uid]),pace,Vector2.ZERO)
				w.SpatialMotion.step(w,a,here,here,"chase",true,option.band)
				continue
			if w.size_variation_enabled:
				g.credit[uid]=motion_credit(a,g.motors,uid,float(g.credit[uid]),pace,Vector2(option.p-here))
				if not w.continuous_space_enabled and float(g.credit[uid])<1.0: continue
			w.approach(a,{"id":s.id,"goal":option.p,"strict_route":true,"requested_band":option.band},"chase")
			if w.pos(a.cell)==here: continue
			g.credit[uid]=snappedf(float(g.credit[uid])-1.0,0.001)
			s.members[uid].slot=a.cell.duplicate(); moved.append(uid)
			if uid!=runner and pursuit_near(w,a,w.animals[runner]): pursued=true
			reward(w,s,uid,ids)
			continue
		var options:Array=[]
		var blocked:Dictionary=w.ground_blockers(uid)
		for d in w.DIRS:
			var p:Vector2i=here+d
			if not w.walkable(p) or blocked.has(w.key(p)) or p==w.player_obstacle or w.distance(p,w.pos(s.center))>5: continue
			if ids.any(func(id):return id!=uid and w.pos(w.animals[id].cell)==p): continue
			var score:float=-float(w.distance(p,w.pos(w.animals[runner].cell)))
			if uid==runner:
				score=99.0
				for other in ids:
					if other!=uid: score=minf(score,float(w.distance(p,w.pos(w.animals[other].cell))))
				score-=float(w.distance(p,w.pos(s.center)))*0.15
			options.append({"p":p,"score":score})
		options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else w.key(x.p)<w.key(y.p))
		if options.is_empty():
			if w.size_variation_enabled: g.credit[uid]=motion_credit(a,g.motors,uid,float(g.credit[uid]),pace,Vector2.ZERO)
			continue
		if w.size_variation_enabled:
			g.credit[uid]=motion_credit(a,g.motors,uid,float(g.credit[uid]),pace,Vector2(options[0].p-here))
			if not w.continuous_space_enabled and float(g.credit[uid])<1.0: continue
		w.approach(a,{"id":s.id,"goal":options[0].p},"chase")
		if w.pos(a.cell)==here: continue
		g.credit[uid]=snappedf(float(g.credit[uid])-1.0,0.001)
		s.members[uid].slot=a.cell.duplicate(); moved.append(uid)
		if uid!=runner and pursuit_near(w,a,w.animals[runner]): pursued=true
		reward(w,s,uid,ids)
	g.round_ticks=int(g.round_ticks)+1
	if w.spatial_motion_enabled:
		# Real steps by both roles, matched even when speed/credit schedules
		# differ by a tick. No idle, vertical-only or distant movement counts.
		var runner_near:bool=ids.any(func(uid):return uid!=runner and pursuit_near(w,w.animals[runner],w.animals[uid]))
		g.runner_steps=mini(4,int(g.get("runner_steps",g.round_steps))+int(runner in moved and runner_near))
		g.pursuer_steps=mini(4,int(g.get("pursuer_steps",g.round_steps))+int(pursued))
		g.round_steps=mini(int(g.runner_steps),int(g.pursuer_steps))
	elif runner in moved and pursued: g.round_steps=int(g.round_steps)+1
	var caught:=false
	for uid in moved:
		if uid!=runner and tag_reachable(w,w.animals[uid],w.animals[runner]): caught=true
	if int(g.round_steps)>=2 and (caught or int(g.round_steps)>=4) and not (w.continuous_space_enabled and ids.any(func(uid):return w.animals[uid].has("rt_walk") or w.animals[uid].has("rt_space"))):
		g.rounds.append({"runner":runner,"result":"tagged" if caught else "escaped","steps":g.round_steps})
		w.event("chase_round",runner,{"session":s.id,"result":g.rounds.back().result,"steps":g.round_steps})
		g.runner=int(g.runner)+1; g.round_steps=0; g.round_ticks=0
		g.erase("runner_steps"); g.erase("pursuer_steps")
		if int(g.runner)>=ids.size(): return "complete"
	elif int(g.round_ticks)>=12: return "cancel"
	return "continue"

static func valid(w,s:Dictionary,actors:Dictionary,resources:Dictionary)->bool:
	if not s.has("game"): return true
	var g:Variant=s.game
	if not g is Dictionary or g.get("phase") not in ["assemble","search","race","chase"]: return false
	if s.mode=="chase":
		var ids:Array=s.members.keys(); ids.sort()
		if g.phase not in ["assemble","chase"] or g.get("order")!=ids or not g.get("rounds") is Array or not g.get("credit") is Dictionary: return false
		if int(g.get("runner",-1))<0 or int(g.runner)>=ids.size() or g.rounds.size()!=int(g.runner): return false
		if int(g.get("round_steps",-1)) not in range(0,5) or int(g.get("round_ticks",-1)) not in range(0,12): return false
		if g.has("runner_steps") or g.has("pursuer_steps"):
			for key in ["runner_steps","pursuer_steps"]:
				var n:Variant=g.get(key)
				if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)) or int(n) not in range(0,5): return false
			if mini(int(g.runner_steps),int(g.pursuer_steps))!=int(g.round_steps): return false
		for uid in ids:
			if not g.credit.has(uid) or not (g.credit[uid] is float or g.credit[uid] is int) or not is_finite(float(g.credit[uid])) or float(g.credit[uid])<0 or float(g.credit[uid])>=2: return false
			if Profiles.flies(actors[uid])!=Profiles.flies(actors[ids[0]]): return false
		if g.has("motors"):
			if not g.motors is Dictionary: return false
			for uid in g.motors:
				if uid not in ids or not Dynamics.valid_velocity(g.motors[uid]): return false
		for i in range(g.rounds.size()):
			var r:Variant=g.rounds[i]
			if not r is Dictionary or r.get("runner")!=ids[i] or r.get("result") not in ["tagged","escaped"] or int(r.get("steps",0)) not in range(2,5): return false
		return true
	if s.mode=="hide_seek":
		if not s.members.has(g.get("seeker")) or not g.get("hiders") is Dictionary or not g.get("sites") is Array or not g.get("found") is Array: return false
		if int(g.get("index",-1))<0 or int(g.index)>g.sites.size() or g.hiders.size()!=s.members.size()-1: return false
		var seen:Dictionary={}
		for site in g.sites:
			if seen.has(site) or not resources.has(site) or resources[site].kind!="grass": return false
			seen[site]=true
		var used:Dictionary={}
		for uid in g.hiders:
			if not s.members.has(uid) or uid==g.seeker or not seen.has(g.hiders[uid]) or used.has(g.hiders[uid]): return false
			used[g.hiders[uid]]=true
			if s.members[uid].slot!=resources[g.hiders[uid]].cell: return false
		for uid in g.found:
			if not g.hiders.has(uid): return false
		return true
	if s.mode!="race" or not g.get("lanes") is Dictionary or not g.get("winged") is bool or g.lanes.size()!=s.members.size(): return false
	var occupied:Dictionary={}
	for uid in g.lanes:
		if not s.members.has(uid) or not actors.has(uid) or Profiles.flies(actors[uid])!=g.winged: return false
		var lane:Dictionary=g.lanes[uid]
		if lane.has("motor") and not Dynamics.valid_velocity(lane.motor): return false
		if not lane.get("path") is Array or lane.path.size()!=6 or int(lane.get("step",-1))<0 or int(lane.step)>=6 or float(lane.get("credit",-1))<0 or float(lane.credit)>=2.0 or int(lane.get("stalled",0)) not in range(8): return false
		for i in range(lane.path.size()):
			var p:Variant=lane.path[i]
			if not p is Array or p.size()!=2 or not w.inside(w.pos(p)) or occupied.has(w.key(w.pos(p))): return false
			if i>0 and w.distance(w.pos(p),w.pos(lane.path[i-1]))!=1: return false
			occupied[w.key(w.pos(p))]=true
		if s.members[uid].slot!=lane.path[int(lane.step)]: return false
	return true
