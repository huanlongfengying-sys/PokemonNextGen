extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
## Bird-specific decisions over the original actor, nest, resource, tribe and
## combat registries. Only physically completed actions generate receipts.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Perception=preload("res://runtime/ecology/ecology_perception.gd")
static func available_actor(w,a:Dictionary)->bool:
	return Profiles.bird(a) and Profiles.mobile(a) and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and w.duel_of(a.uid)=="" and not w.Defense.active(a) and not a.has("rt_air") and not a.has("rt_space") and not a.has("rt_walk") and not w.Tribes.on_duty(w,a.uid)
static func ready(w,a:Dictionary)->bool:
	return available_actor(w,a) and a.hunger<42 and a.thirst<55 and a.energy>=45 and a.sleep_pressure<75 and Vitals.percent(a)>=65
static func eye(w,a:Dictionary)->Vector3:
	var p:=Motor.point3(w,a)
	if not Profiles.aquatic_resident(a):p.z+=w.SpatialMotion.volume(a).z*1.4
	return p
static func hunt_radius(w,a:Dictionary)->float:
	if not w.expanded_formal_kanto:return 320.0 if w.Birds.formal_hunts(w) else 224.0
	return Perception.detection_range(w,a)
static func seen(w,a:Dictionary,b:Dictionary,radius:float=192.0)->bool:
	if w.expanded_formal_kanto:return Perception.direct(w,a,b,radius)
	var p:=Motor.point3(w,a);var q:=Motor.point3(w,b)
	if not b.alive or p.distance_to(q)>radius:return false
	if not w.expanded_formal_kanto:return w.Defense.detectable(w,w.pos(a.cell),b) and w.Habitat.sight_clear(w,p,q)
	if b.has("containment") or b.has("underground") or w.Defense.concealed(w,b):return false
	if Profiles.aquatic_resident(a):
		if not Profiles.aquatic_resident(b) or w.Entities.Basins.id_at(w,w.pos(a.cell))!=w.Entities.Basins.id_at(w,w.pos(b.cell)):return false
		# Underwater observers can see underwater bodies through water, but
		# not through an island or an ice barrier. The dry observer cannot.
		var samples:=maxi(1,ceili(p.distance_to(q)/16.0))
		for i in range(samples+1):
			var at:=p.lerp(q,float(i)/samples)
			if not w.Entities.liquid_at(w,Vector2i(roundi(at.x/32.0),roundi(at.y/32.0))):return false
		return true
	return w.Defense.detectable(w,w.pos(a.cell),b) and w.Habitat.sight_clear(w,eye(w,a),eye(w,b))
static func kin(a:Dictionary,b:Dictionary)->bool:
	if a.uid in b.parents or b.uid in a.parents: return true
	for id in a.parents:
		if id in b.parents: return true
	return false
static func coparent(w,a:Dictionary,b:Dictionary)->bool:
	for child in w.animals.values():
		if child.alive and a.uid in child.parents and b.uid in child.parents: return true
	return false
static func nursery(w,a:Dictionary)->Dictionary:
	var ids:Array=w.animals.keys(); ids.sort()
	for uid in ids:
		var child:Dictionary=w.animals[uid]
		if not child.alive or a.uid not in child.parents or child.attached=="" or not w.resources.has(child.attached): continue
		if child.is_egg or w.Birds.dependent(child): return {"child":uid,"tree":child.attached}
	return {}
static func guard_turn(w,a:Dictionary,n:Dictionary)->bool:
	if n.is_empty() or not ready(w,a) or a.has("bird_carry") or a.has("bird_hunt"): return false
	var child:Dictionary=w.animals[n.child]
	var parents:Array=child.parents.duplicate(); parents.sort()
	if parents.size()!=2: return false
	var other:String=parents[1] if parents[0]==a.uid else parents[0]
	if not w.animals.has(other) or not Profiles.mobile(w.animals[other]):
		return child.is_egg or (child.hunger<35 and child.thirst<40)
	var mate:Dictionary=w.animals[other]
	if not child.is_egg and (child.hunger>=40 or child.thirst>=45) and (mate.hunger>=65 or mate.thirst>=70 or mate.energy<25 or w.Defense.active(mate)): return false
	return parents[posmod(floori(float(w.minute)/60.0),2)]==a.uid
static func approach_tree(w,a:Dictionary,r:Dictionary)->bool:
	if a.attached==r.id and not a.has("rt_space"): return true
	var sites:Array=w.available_cells(r,false)
	sites.sort_custom(func(x,y):return w.distance(w.pos(a.cell),x)<w.distance(w.pos(a.cell),y))
	for p in sites:
		if p==w.player_obstacle or not w.SpatialMotion.landing_clear(w,a,p): continue
		if w.approach(a,{"id":r.id,"goal":p},"fly"): return w.attach(a,r.id)
		if a.has("rt_space") or a.has("rt_walk"): return false
	return false
static func conflict_authorized(w,a:Dictionary,b:Dictionary,kind:String)->bool:
	if not ready(w,a) or not available_actor(w,b) or not Profiles.bird(b) or w.Birds.dependent(b) or kin(a,b) or coparent(w,a,b) or not seen(w,a,b) or a.energy<55 or Vitals.percent(a)<75: return false
	var warning:Dictionary=a.get("bird_warn",{})
	if warning.get("target")!=b.uid or warning.get("kind")!=kind or w.minute-int(warning.get("minute",w.minute))<5 or w.minute-int(warning.get("minute",0))>45: return false
	var group:String=w.Tribes.group_of(w,a.uid)
	if group!="" and group==w.Tribes.group_of(w,b.uid): return false
	if kind=="nursery":
		var n:=nursery(w,a)
		return not n.is_empty() and w.distance(w.pos(b.cell),w.pos(w.resources[n.tree].cell))<=2 and w.distance(w.pos(a.cell),w.pos(w.resources[n.tree].cell))<=3
	if kind=="territory" and group!="" and w.tribes[group].leader==a.uid:
		if w.Tribes.Strategy.region_goal(w,a) in ["avoid","recover"]:return false
		var center:Vector2i=w.Tribes.territory(w,w.tribes[group])
		return w.distance(w.pos(b.cell),center)<=3 and w.distance(w.pos(a.cell),center)<=5
	return false
static func warn(w,a:Dictionary,b:Dictionary,kind:String)->bool:
	var warning:Dictionary=a.get("bird_warn",{})
	if warning.get("target")!=b.uid or warning.get("kind")!=kind or w.minute-int(warning.get("minute",0))>45:
		a.bird_warn={"target":b.uid,"kind":kind,"minute":w.minute}
		a.activity="alarm_call"
		w.event("bird_warning",a.uid,{"target":b.uid,"kind":kind})
		if available_actor(w,b) and (float(Traits.traits(b).courage)<0.55 or float(b.level)<float(a.level)*0.75):
			b.bird_avoid={"source":a.uid,"until":w.minute+45,"cell":a.cell.duplicate(),"kind":kind}
		return true
	if conflict_authorized(w,a,b,kind):
		if w.Combat.start_air(w,a,b,kind): return true
		# Actual launch before an aerial confrontation. The warning is not
		# a damage receipt and does not compel either side to be hit.
		if a.attached!="" or not w.SpatialMotion.airborne(a):
			w.approach(a,{"id":"","goal":w.pos(a.cell),"keep_air":true},"fly")
			return true
	return false
static func intruder(w,a:Dictionary,center:Vector2i,radius:int)->Dictionary:
	var ids:Array=w.animals.keys(); ids.sort()
	var group:String=w.Tribes.group_of(w,a.uid)
	for uid in ids:
		var b:Dictionary=w.animals[uid]
		if uid==a.uid or not Profiles.bird(b) or not Profiles.mobile(b) or w.Birds.dependent(b) or kin(a,b) or coparent(w,a,b): continue
		if group!="" and group==w.Tribes.group_of(w,uid): continue
		if w.distance(center,w.pos(b.cell))<=radius and seen(w,a,b): return b
	return {}
static func nursery_tick(w,a:Dictionary,n:Dictionary)->bool:
	if not guard_turn(w,a,n): return false
	var r:Dictionary=w.resources[n.tree]
	if w.distance(w.pos(a.cell),w.pos(r.cell))<=3:
		var threat:=intruder(w,a,w.pos(r.cell),2)
		if not threat.is_empty() and warn(w,a,threat,"nursery"): return true
	if not approach_tree(w,a,r):
		if a.has("rt_space") or a.has("rt_walk"): return true
		if w.Defense.grounded(a) and w.distance(w.pos(a.cell),w.pos(r.cell))<=1:
			a.activity="nest_guard"; a.target=r.id
			if w.minute%30==0: w.event("bird_nursery_watch",a.uid,{"child":n.child,"tree":r.id,"branch":-1})
			return true
		return false
	if a.uid not in r.occupants: return false
	var child:Dictionary=w.animals[n.child]
	var required:int=w.Nests.required(child) if child.is_egg and w.size_variation_enabled else w.Nests.CAPACITY
	var nest:Dictionary=w.Nests.for_child(w,r,child)
	if nest.is_empty(): return false
	if int(nest.materials)<required and int(r.stock)>0:
		r.stock-=1; nest.materials+=1; nest.last_work=w.minute
		if int(nest.materials)>=required: nest.legacy=false
		w.totals.nest_leaf_used=int(w.totals.get("nest_leaf_used",0))+1
		NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.7)); a.activity="nest_build"; a.target=r.id
		w.event("nest_material",a.uid,{"tree":r.id,"nest":nest.id,"amount":1,"maintenance":true})
	else:
		a.activity="nest_guard"; a.target=r.id
		if w.minute%30==0: w.event("bird_nursery_watch",a.uid,{"child":child.uid,"tree":r.id,"branch":w.branch_slot(a)})
	return true
static func finish_fledge(w,a:Dictionary,reason:String)->void:
	var home:String=a.get("bird_home","")
	a.erase("bird_home"); a.erase("bird_fledge")
	w.event("chick_independent",a.uid,{"tree":home,"feeds":a.get("bird_feeds",0),"reason":reason})
static func fledge(w,a:Dictionary)->bool:
	if not a.has("bird_home") or w.Birds.dependent(a): return false
	if not w.continuous_space_enabled:
		finish_fledge(w,a,"legacy"); return false
	if a.hunger>=55 or a.thirst>=65 or a.energy<25:
		finish_fledge(w,a,"self_care"); return false
	var f:Dictionary=a.get("bird_fledge",{})
	if f.is_empty():
		var here:Vector2i=w.pos(a.cell); var goal:=Vector2i(-1,-1)
		for d in w.DIRS:
			var p:Vector2i=here+d*2
			if w.SpatialMotion.landing_clear(w,a,p): goal=p; break
		if goal.x<0: finish_fledge(w,a,"no_safe_route"); return false
		a.bird_fledge={"phase":"flight","goal":w.xy(goal),"started":w.minute,"parent":""}
		f=a.bird_fledge
	if w.minute-int(f.started)>180: finish_fledge(w,a,"training_timeout"); return false
	if f.phase=="flight":
		if w.approach(a,{"id":"","goal":w.pos(f.goal),"keep_air":true},"fly") and w.SpatialMotion.airborne(a):
			f.phase="land"
			w.event("chick_flight_reached",a.uid,{"cell":a.cell.duplicate(),"height":Motor.point3(w,a).z})
		return true
	if f.phase=="land":
		if not w.approach(a,{"id":"","goal":w.pos(f.goal)},"fly") or not w.Defense.grounded(a): return true
		w.event("chick_first_flight",a.uid,{"cell":a.cell.duplicate(),"tree":a.bird_home})
		for uid in a.parents:
			if w.animals.has(uid) and Profiles.mobile(w.animals[uid]) and seen(w,a,w.animals[uid],160.0):
				f.parent=uid; f.phase="follow"; break
		if f.parent=="": f.phase="forage"
		return true
	if f.phase=="follow":
		if not w.animals.has(f.parent) or not Profiles.mobile(w.animals[f.parent]) or not seen(w,a,w.animals[f.parent],192.0):
			f.phase="forage"; return true
		var parent:Dictionary=w.animals[f.parent]
		if w.distance(w.pos(a.cell),w.pos(parent.cell))<=2:
			w.event("chick_followed_parent",a.uid,{"parent":parent.uid,"cell":a.cell.duplicate()})
			f.phase="forage"; return true
		for d in w.DIRS:
			var p:Vector2i=w.pos(parent.cell)+d*2
			if w.SpatialMotion.landing_clear(w,a,p):
				w.approach(a,{"id":"","goal":p},"fly"); return true
		f.phase="forage"; return true
	var before:int=a.get("seed_eaten",0)
	w.eat(a,"seed")
	if int(a.get("seed_eaten",0))>before:
		w.event("chick_self_fed",a.uid,{"amount":int(a.seed_eaten)-before,"resource":a.target})
		finish_fledge(w,a,"learned_forage")
	return true
static func relay_alarm(w,a:Dictionary)->void:
	if not available_actor(w,a) or w.Birds.dependent(a) or a.has("bird_avoid") or a.has("bird_hunt") or a.hunger>=45 or a.thirst>=60: return
	var group:String=w.Tribes.group_of(w,a.uid)
	for b in w.animals.values():
		if b.uid==a.uid or not Profiles.bird(b) or not Profiles.mobile(b) or not seen(w,a,b,128.0): continue
		if not kin(a,b) and (group=="" or group!=w.Tribes.group_of(w,b.uid)): continue
		var d:Dictionary=b.get("defense",{})
		if d.is_empty() or d.get("source")==a.uid or w.minute-int(d.last_seen)>10: continue
		if d.source=="player" and (not w.player_perception_enabled or not w.inside(w.player_obstacle)): continue
		if d.source!="player" and (not w.animals.has(d.source) or not w.animals[d.source].alive): continue
		# A warning is evidence, not an automatic group-wide flight command.
		# Each receiver has its own reaction delay and verifies actual danger.
		var delay:int=Profiles.get_profile(a).get("warn_delay",15)
		# last_seen is refreshed while danger remains visible; the reaction
		# delay starts with the original warning, not the latest sight sample.
		var noticed:int=int(d.last_seen)
		for i in range(w.events.size()-1,-1,-1):
			var ev:Dictionary=w.events[i]
			if ev.uid==b.uid and ev.kind=="danger_ended": break
			if ev.uid==b.uid and ev.kind=="danger_detected" and ev.data.get("source")==d.source:
				noticed=int(ev.minute); break
		if w.minute-noticed<delay: continue
		if d.source!="player" and not seen(w,a,w.animals[d.source],128.0): continue
		a.bird_avoid={"source":d.source,"until":w.minute+30,"cell":d.cell.duplicate(),"kind":"alarm"}
		a.activity="alarm_call"; w.event("bird_alarm_relay",a.uid,{"caller":b.uid,"source":d.source}); return
static func avoid(w,a:Dictionary)->bool:
	var d:Dictionary=a.get("bird_avoid",{})
	if d.is_empty(): return false
	if d.source=="player" and not w.player_perception_enabled:
		a.erase("bird_avoid"); return false
	if w.minute>=int(d.until) or a.hunger>=60 or a.thirst>=70 or a.energy<15:
		a.erase("bird_avoid"); return false
	var threat:Vector2i=w.pos(d.cell)
	if d.source=="player":
		if w.inside(w.player_obstacle): threat=w.player_obstacle
	elif w.animals.has(d.source) and w.animals[d.source].alive:
		var b:Dictionary=w.animals[d.source]
		if seen(w,a,b,160.0): threat=w.pos(b.cell)
	d.cell=w.xy(threat)
	var here:Vector2i=w.pos(a.cell)
	if w.distance(here,threat)>=5:
		if d.kind=="territory" and w.animals.has(d.source):
			w.Tribes.Strategy.record(w,w.animals[d.source],a,{"kind":"territory","center":w.xy(threat)})
		a.erase("bird_avoid"); w.event("bird_withdrew",a.uid,{"source":d.source,"kind":d.kind}); return false
	var goal:=here; var distance:int=w.distance(here,threat)
	for step in w.DIRS:
		var p:=here+Vector2i(step)
		if w.walkable(p,true) and w.distance(p,threat)>distance: goal=p; distance=w.distance(p,threat)
	if goal!=here: w.approach(a,{"id":"","goal":goal,"keep_air":true},"fly")
	else: a.activity="alarm_call"
	return true
static func rank(w,a:Dictionary)->String:
	if w.Tribes.Strategy.influence(w,a).active:return "霸主"
	var group:String=w.Tribes.group_of(w,a.uid)
	if group=="" or w.tribes[group].leader!=a.uid: return ""
	return "首领"
static func territory_tick(w,a:Dictionary)->bool:
	if not ready(w,a) or int(a.get("spar_retry",0))>w.minute or w.Tribes.Strategy.region_goal(w,a) in ["avoid","recover"]: return false
	var group:String=w.Tribes.group_of(w,a.uid)
	if group=="" or w.tribes[group].leader!=a.uid: return false
	var center:Vector2i=w.Tribes.territory(w,w.tribes[group])
	if w.distance(w.pos(a.cell),center)>5: return false
	var b:=intruder(w,a,center,3)
	return not b.is_empty() and warn(w,a,b,"territory")
static func aerial_play(w,a:Dictionary)->bool:
	if not ready(w,a) or not w.SpatialMotion.airborne(a) or a.energy<75 or a.entertainment>=70 or int(a.get("spar_retry",0))>w.minute: return false
	for b in w.animals.values():
		if b.uid==a.uid or not ready(w,b) or not w.SpatialMotion.airborne(b) or b.energy<75 or b.entertainment>=75 or w.Birds.dependent(b) or not seen(w,a,b): continue
		if w.Combat.start_air(w,a,b,"spar"): return true
	return false
static func detail_tick(w,a:Dictionary)->bool:
	if not ready(w,a) or not Climate.active(w,a): return false
	if (a.cleanliness<55 or int(a.get("groom_minutes",0))>0) and not w.SpatialMotion.airborne(a):
		if w.Needs.groom(w,a):
			a.activity="preen"; return true
	var task:Dictionary=a.get("bird_detail",{})
	if task.is_empty():
		if w.minute%60!=0: return false
		var mode:="dust_bath" if a.cleanliness<76 else "beak_rub" if a.entertainment<60 else ""
		if mode=="": return false
		var target:Dictionary=w.nearest(a,"dust" if mode=="dust_bath" else "tree",false)
		if target.is_empty() or w.distance(w.pos(a.cell),target.goal)>5: return false
		a.bird_detail={"mode":mode,"resource":target.id,"goal":w.xy(target.goal),"minutes":0,"started":w.minute}
		task=a.bird_detail
	if w.minute-int(task.started)>75 or not w.resources.has(task.resource):
		a.erase("bird_detail"); return false
	var r:Dictionary=w.resources[task.resource]
	if task.mode=="dust_bath":
		if not w.approach(a,{"id":r.id,"goal":w.pos(task.goal)},"fly") or not w.Defense.grounded(a) or a.cell!=r.cell: return true
		a.cleanliness=minf(100.0,float(a.cleanliness)+5.0)
	else:
		if not approach_tree(w,a,r): return true
	a.activity=task.mode; a.target=r.id; NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-0.4))
	task.minutes+=5
	if task.minutes>=15:
		r.interactions=int(r.get("interactions",0))+1; r.last_interaction=w.minute
		a.entertainment=minf(100.0,float(a.entertainment)+4.0)
		w.event("bird_detail_completed",a.uid,{"mode":task.mode,"resource":r.id,"minutes":task.minutes})
		a.erase("bird_detail")
	return true
static func survey_start(w,a:Dictionary,center:Vector2i,kind:String)->bool:
	var route:Array=[]
	for d in [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]:
		var p:Vector2i=center+d
		if w.walkable(p,true): route.append(w.xy(p))
	if route.is_empty(): return false
	a.bird_survey={"kind":kind,"center":w.xy(center),"route":route,"index":0,"until":w.minute+(360 if kind=="raid" else 60)}
	return true
static func survey(w,a:Dictionary)->bool:
	var s:Dictionary=a.get("bird_survey",{})
	if s.is_empty(): return false
	var urgent:bool=w.Birds.urgent_hunt(w,a)
	if w.minute>=int(s.until) or a.energy<35 or (not urgent and (a.thirst>=60 or a.hunger>=(95 if s.kind=="raid" else 70))) or int(s.index)>=s.route.size():
		a.erase("bird_survey"); return false
	var goal:Vector2i=w.pos(s.route[int(s.index)])
	if w.approach(a,{"id":"","goal":goal,"keep_air":true},"fly") and w.SpatialMotion.airborne(a):
		s.index+=1; w.event("bird_survey_waypoint",a.uid,{"cell":a.cell.duplicate(),"height":Motor.point3(w,a).z,"kind":s.kind})
	return true
static func valid(w,a:Dictionary,actors:Dictionary,rs:Dictionary,now:int)->bool:
	for key in ["bird_fledge","bird_warn","bird_avoid","bird_detail","bird_survey","bird_territory_wins","bird_last_patrol"]:
		if a.has(key) and not Profiles.bird(a): return false
	for key in ["bird_territory_wins","bird_last_patrol"]:
		if a.has(key) and (not w.Combat.integral(a[key]) or a[key]<0 or (key=="bird_last_patrol" and now>=0 and a[key]>now)): return false
	if a.has("bird_fledge"):
		var f:Variant=a.bird_fledge
		if not a.has("bird_home") or not f is Dictionary or f.get("phase") not in ["flight","land","follow","forage"] or not cell(w,f.get("goal")) or not stamp(w,f.get("started"),now) or not f.get("parent") is String or (f.parent!="" and f.parent not in a.parents): return false
	if a.has("bird_warn"):
		var d:Variant=a.bird_warn
		if not d is Dictionary or not actors.has(d.get("target")) or d.target==a.uid or not Profiles.bird(actors[d.target]) or d.get("kind") not in ["nursery","territory"] or not stamp(w,d.get("minute"),now): return false
	if a.has("bird_avoid"):
		var d:Variant=a.bird_avoid
		if not d is Dictionary or (d.get("source")!="player" and not actors.has(d.get("source"))) or d.get("source")==a.uid or d.get("kind") not in ["alarm","nursery","territory"] or not cell(w,d.get("cell")) or not stamp(w,d.get("until"),now+180 if now>=0 else -1): return false
	if a.has("bird_detail"):
		var d:Variant=a.bird_detail
		if not d is Dictionary or d.get("mode") not in ["dust_bath","beak_rub"] or not rs.has(d.get("resource")) or not cell(w,d.get("goal")) or not stamp(w,d.get("started"),now) or not w.Combat.integral(d.get("minutes")) or int(d.minutes) not in [0,5,10]: return false
		if rs[d.resource].kind!=("dust" if d.mode=="dust_bath" else "tree"): return false
	if a.has("bird_survey"):
		var d:Variant=a.bird_survey
		if not d is Dictionary or d.get("kind") not in ["survey","search","raid"] or not cell(w,d.get("center")) or not d.get("route") is Array or d.route.is_empty() or d.route.size()>4 or not w.Combat.integral(d.get("index")) or d.index<0 or d.index>d.route.size() or not stamp(w,d.get("until"),now+(360 if d.kind=="raid" else 60) if now>=0 else -1): return false
		for p in d.route:
			if not cell(w,p) or w.distance(w.pos(p),w.pos(d.center))!=2: return false
	return true
static func cell(w,v:Variant)->bool:
	return v is Array and v.size()==2 and w.Combat.integral(v[0]) and w.Combat.integral(v[1]) and w.inside(w.pos(v))
static func stamp(w,v:Variant,limit:int)->bool:
	return w.Combat.integral(v) and v>=0 and (limit<0 or v<=limit)
