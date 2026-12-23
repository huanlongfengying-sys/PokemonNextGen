extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## A threat is evidence of a real contact or an approaching visible player,
## not a random hostile flag. Refuge ownership derives from the same UID.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Habitat=preload("res://runtime/ecology/ecology_environment.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const SAFE_MINUTES:=15
const SIGHT_CELLS:=4
## Species relationship is independent of the predator's current hunger,
## chosen target or population-protection gate.
static func natural_enemy(a:Dictionary,b:Dictionary)->bool:
	# The same legal predator relation also drives actual hunt admission.
	# General diet/size-derived prey are real threats, not just tagged prey.
	return not b.get("is_egg",false) and Profiles.prey_for(b,a,true,true)
static func senses_enemy(w,a:Dictionary,b:Dictionary,known:Array=[],enemy_checked:bool=false)->bool:
	if not b.alive or b.hp<=0 or b.get("is_egg",false) or (not enemy_checked and not natural_enemy(a,b)) or w.Birds.dependent(b): return false
	if w.expanded_formal_kanto:return w.Birds.Life.Perception.direct(w,a,b,-1.0,known)
	var p:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
	var q:Vector3=w.SpatialMotion.location(w,b,w.pos(b.cell),int(b.get("flight_level",0)),w.SpatialMotion.airborne(b))
	if p.distance_to(q)>128.0: return false
	return detectable(w,w.pos(a.cell),b) and Habitat.sight_clear(w,p,q)
static func response_radius(w,a:Dictionary)->float:
	return clampf(w.Birds.Life.Perception.detection_range(w,a)*0.65*Traits.danger_readiness(a),128.0,512.0) if w.expanded_formal_kanto else 128.0
const RISK_MEMORY_MINUTES:=720
static func remember_enemy(w,a:Dictionary,b:Dictionary)->void:
	var region:String=w.get_meta("region_id","")
	for m in a.get("memories",[]):
		if m.kind=="predator_sighted" and m.data.get("other")==b.uid and m.data.get("region")==region and w.minute-int(m.minute)<15:return
	var data:Dictionary={"other":b.uid,"region":region,"cell":w.xy(w.pos(b.cell))}
	w.event("predator_sighted",a.uid,data)
	Relations.remember(a,{"kind":"predator_sighted","minute":w.minute,"uid":a.uid,"data":data})
# One bounded memory ledger for physically experienced environmental danger.
static func remember_hazard(w,a:Dictionary,p:Vector2i,kind:String)->void:
	var region:String=w.get_meta("region_id","")
	for m in a.get("memories",[]):
		if m.kind=="hazard_sighted" and m.data.get("region")==region and m.data.get("hazard")==kind and w.distance(w.pos(m.data.cell),p)<=2 and w.minute-int(m.minute)<15:return
	var data:Dictionary={"region":region,"cell":w.xy(p),"hazard":kind}
	Relations.remember(a,{"kind":"hazard_sighted","minute":w.minute,"uid":a.uid,"data":data})
	w.event("hazard_sighted",a.uid,data)
static func hazard_memory(w,a:Dictionary,p:Vector2i)->bool:
	for m in a.get("memories",[]):
		if m.kind=="hazard_sighted" and m.data.get("region")==w.get_meta("region_id","") and w.minute-int(m.minute)<RISK_MEMORY_MINUTES and w.distance(w.pos(m.data.cell),p)<=4:return true
	return false
static func remember_relocation(w,a:Dictionary,j:Dictionary)->void:
	var reason:="hazard_relocation_started" if hazard_memory(w,a,w.pos(a.cell)) else "predator_relocation_started"
	w.event(reason,a.uid,j)
	Relations.remember(a,{"kind":reason,"minute":w.minute,"uid":a.uid,"data":j})
static func risk_cost(w,a:Dictionary,p:Vector2i)->float:
	var risk:=0.0
	for m in a.get("memories",[]):
		if m.kind not in ["predator_sighted","hazard_sighted"] or m.data.get("region")!=w.get_meta("region_id","") or w.minute-int(m.minute)>=RISK_MEMORY_MINUTES:continue
		var age:=float(w.minute-int(m.minute))
		var d:float=w.distance(p,w.pos(m.data.cell))
		risk=maxf(risk,maxf(0.0,16.0-d)*3.0*(1.0-age/RISK_MEMORY_MINUTES))
	return risk
static func departure_risk(w,a:Dictionary,here:Vector2i,d:Vector2i)->float:
	# Sample the initial approach, not only the far end beyond a threat.
	# A short path past a predator must not beat a safe adjacent exit.
	var risk:=0.0
	for n in [2,4,8,12]:
		risk+=risk_cost(w,a,here+d*n)
	return risk
static func relocation_due(w,a:Dictionary)->bool:
	var count:=0
	for m in a.get("memories",[]):
		if m.kind in ["predator_relocation_started","hazard_relocation_started"] and a.has("region_journey") and m.data==a.region_journey:return true
		if m.kind in ["predator_sighted","hazard_sighted"] and m.data.get("region")==w.get_meta("region_id","") and w.minute-int(m.minute)<RISK_MEMORY_MINUTES:count+=1
	return count>=2 and risk_cost(w,a,w.pos(a.cell))>0.0
static func observe_enemies(w,a:Dictionary)->void:
	if not Profiles.mobile(a) or w.duel_of(a.uid)!="": return
	if a.get("defense",{}).get("kind")=="hit": return
	var hidden:=concealed(w,a)
	var nearest:Dictionary={}; var score:=INF
	var human:Dictionary={};var human_distance:=999
	var origin:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
	# Perception does not equal immediate panic. Preserve feeding and
	# ordinary life unless a predator is close enough to be a real threat.
	var response_range:float=response_radius(w,a)
	var consider_humans:bool=a.get("custody","")=="wild" and a.species_id!="HUMAN" and not hidden
	var query_range:float=maxf(response_range,float(HUMAN_SIGHT*32+32)) if consider_humans else response_range
	var sense=w.Birds.Life.Perception
	var candidates:Array=sense.candidates(w,a,query_range) if w.expanded_formal_kanto else w.animals.values()
	var prey_profile:=Profiles.get_profile(a)
	var sample:Array=[]
	var eye:Vector3=Motor.point3(w,a)
	for b in candidates:
		if b.uid==a.uid or not b.alive or b.hp<=0 or b.get("is_egg",false):continue
		if consider_humans and b.species_id=="HUMAN":
			var hd:int=w.distance(w.pos(a.cell),w.pos(b.cell))
			if hd<human_distance and hd<=HUMAN_SIGHT and not human_reaction(w,a,b).is_empty():human=b;human_distance=hd
		# Stationary bodies have the exact logical-cell XY, even in flight.
		# Transiting and attached bodies fall through to the full geometry.
		if b.attached=="" and not b.has("rt_position") and not b.has("rt_air") and not b.has("rt_space"):
			var cell:Vector2i=w.pos(b.cell)
			if absf(origin.x-cell.x*32.0)>response_range or absf(origin.y-cell.y*32.0)>response_range: continue
		# Reject a non-predator before the expensive 3D sensory sample.
		# Preserve exact diet, mass, concealment and line-of-sight gates.
		if not Profiles.prey_for(b,a,true,true,{},prey_profile):continue
		var known:Array=[]
		if w.expanded_formal_kanto:
			var point:Vector3=Motor.point3(w,b)
			if origin.distance_to(point)>response_range:continue
			if sample.is_empty():sample=sense.direct_sample(w,a,eye)
			known=[eye,point,sample]
		if not senses_enemy(w,a,b,known,true): continue
		var d:float=Vector2(w.pos(a.cell)-w.pos(b.cell)).length()
		remember_enemy(w,a,b)
		if a.has("region_journey") and d>4.0:continue
		if (a.hunger>=85 or a.thirst>=85 or a.energy<8) and d>1.0: continue
		# A bird hunting another larva is more urgent than a feeding bird.
		var priority:float=d-(1.0 if b.has("bird_hunt") else 0.0)
		if priority<score: score=priority; nearest=b
	if not nearest.is_empty():
		if hidden:
			# Stay concealed when another nearby enemy replaces the original.
			# Never leave a refuge merely because the first bird flew away.
			a.defense.source=nearest.uid; a.defense.kind="enemy"; a.defense.last_seen=w.minute; a.defense.cell=w.xy(w.pos(nearest.cell))
			return
		alert(w,a,nearest.uid,w.pos(nearest.cell),"enemy")
	elif not human.is_empty() and not hidden:
		var old:Dictionary=a.get("defense",{})
		if old.get("kind")!="intruder" or old.get("source")!=human.uid:alert(w,a,human.uid,w.pos(human.cell),"intruder")
# Derive a reaction from existing species, personality, relationships
# and the actual locally claimed range. No new temperament meter.
const HUMAN_SIGHT:=6
# Parent and duty are evidence, not a species-wide protection flag.
static func guards_nursery(w,a:Dictionary,where:Vector2i)->bool:
	if not Profiles.stage(a,"adult"):return false
	var p:Vector2i=w.pos(a.cell)
	# The existing duty owns its exact site and slot.
	var group:String=w.Tribes.group_of(w,a.uid)
	if group!="":
		var m:Dictionary=w.tribes[group].get("mission",{})
		if m.get("kind")=="nursery_watch" and m.get("slots",{}).has(a.uid) and w.resources.has(m.resource):
			var site:Vector2i=w.pos(w.resources[m.resource].cell)
			if w.distance(p,site)<=5 and w.distance(where,site)<=4:return true
	# Local indexed tree sites include non-bird eggs. A different parent's
	# chick does not make every bird the guardian of the same tree.
	for id in w.indexed_resource_ids("tree",p,5):
		var tree:Dictionary=w.resources.get(id,{})
		if tree.get("kind")!="tree":continue
		var site:Vector2i=w.pos(tree.cell)
		if w.distance(p,site)>5 or w.distance(where,site)>4:continue
		for n in w.Nests.entries(tree):
			var egg:Dictionary=w.SpatialMotion.resident(w,n.egg) if n.egg!="" else {}
			if not egg.is_empty() and egg.alive and a.uid in egg.parents:return true
		for uid in tree.occupants:
			var child:Dictionary=w.SpatialMotion.resident(w,uid)
			if not child.is_empty() and child.alive and a.uid in child.parents and w.Birds.dependent(child):return true
	return false
# Reuse the bounded lived-experience ledger. A grievance is evidence of
# an actual hostile contact, not an automatic faction-wide vendetta.
static func vengeance(w,a:Dictionary,who:String)->bool:
	var record:=Relations.interaction_record(a,who,w.minute)
	if record.is_empty() or int(record.data.weight)>-2 or record.data.reason not in ["hostile_injury","kin_killed"]:return false
	return Profiles.mobile(a) and a.get("custody","")=="wild" and not a.has("underground") and a.energy>=40 and a.hunger<80 and a.thirst<75 and Vitals.percent(a)>=65.0 and float(Traits.traits(a).courage)>=0.60 and int(a.get("spar_retry",0))<=w.minute
static func remember_hostile_injury(w,a:Dictionary,b:Dictionary,damage:int)->void:
	if a.get("custody","")!="wild" or a.species_id=="HUMAN" or not a.alive or damage<=0 or b.is_empty():return
	var who:String=w.HumanNPC.owner(b) if b.species_id=="HUMAN" else b.get("trainer_id","")
	if who=="" or not w.trainers.has(who):return
	if damage*5<w.Vitals.maximum(a) and a.hp>0:return
	var record:=Relations.interaction_record(a,who,w.minute)
	if not record.is_empty() and record.data.reason=="hostile_injury" and w.minute-int(record.minute)<60:return
	Relations.interaction(a,who,"hostile_injury",-2,w.minute)
	w.event("wild_grievance",a.uid,{"trainer":who,"source":b.uid,"reason":"hostile_injury"})
# Only nearby parents/offspring/siblings who see the actual attacker
# acquire a grievance. Remote family members do not gain telepathy.
static func remember_kin_loss(w,victim:Dictionary,killer:Dictionary)->void:
	if killer.is_empty() or victim.get("custody","")!="wild" or victim.has("underground"):return
	var who:String=w.HumanNPC.owner(killer) if killer.species_id=="HUMAN" else killer.get("trainer_id","")
	if who=="" or not w.trainers.has(who):return
	for a in w.Birds.Life.Perception.candidates(w,victim,float(HUMAN_SIGHT*32+32)):
		if a.uid==victim.uid or not Profiles.mobile(a) or a.get("custody","")!="wild" or a.species_id=="HUMAN" or a.has("underground"):continue
		var kin:bool=a.uid in victim.parents or victim.uid in a.parents or victim.parents.any(func(id):return id in a.parents)
		if not kin or w.distance(w.pos(a.cell),w.pos(victim.cell))>HUMAN_SIGHT or not human_visible(w,a,killer):continue
		if not Habitat.sight_clear(w,Motor.point3(w,a)+Vector3(0,0,8),Motor.point3(w,victim)+Vector3(0,0,8)):continue
		Relations.interaction(a,who,"kin_killed",-4,w.minute)
		w.event("wild_grievance",a.uid,{"trainer":who,"source":killer.uid,"reason":"kin_killed","victim":victim.uid})
static func human_policy(w,a:Dictionary,who:String,where:Vector2i)->Dictionary:
	if a.get("custody","")!="wild" or a.species_id=="HUMAN" or not Profiles.mobile(a) or w.Birds.dependent(a):return {}
	var p:Vector2i=w.pos(a.cell);var distance:int=w.distance(p,where)
	if distance>HUMAN_SIGHT or w.region_id(p)!=w.region_id(where):return {}
	var r:Dictionary=w.Trainer.relation(a,who);var record:=Relations.interaction_record(a,who,w.minute)
	var memory:int=0 if record.is_empty() else signi(int(record.data.weight))
	var familiar:bool=memory>0 and int(r.trust)>=(6 if record.get("data",{}).get("reason")=="offering" else 2)
	var traits:=Traits.traits(a);var territorial:=Profiles.territoriality(a)
	var claim:=false
	if territorial>=0.50:
		var home:Variant=w.Competition.center(w,a)
		var limit:int=clampi(int(Profiles.get_profile(a).get("range_radius",5)),3,w.HomeRanges.RADIUS)
		claim=home!=null and w.distance(p,home)<=limit and w.distance(where,home)<=limit
	var guarding:=guards_nursery(w,a,where)
	var revenge:bool=memory<0 and vengeance(w,a,who)
	if revenge:return {"radius":HUMAN_SIGHT,"guard":true,"close":2,"revenge":true}
	if (familiar or int(r.trust)>=12) and not guarding and (not claim or int(r.trust)>=35):return {}
	var social:float=float(traits.social)*0.5+float(traits.cooperation)*0.5
	var friendly:bool=social>=0.61 and not Profiles.solitary(a) and territorial<0.50 and memory>=0 and a.stress<45.0
	if friendly and not claim and not guarding and not natural_human_enemy(a):return {}
	var radius:int=6 if guarding else 5 if claim else 4 if memory<0 or social<0.40 or Profiles.solitary(a) else 3
	if distance>radius:return {}
	return {"radius":radius,"guard":guarding or claim,"close":2 if guarding or claim else 1}
static func natural_human_enemy(a:Dictionary)->bool:
	return Profiles.prey_for(a,{"species_id":"HUMAN","is_egg":false,"size_value":0.0},true)
static func human_visible(w,a:Dictionary,b:Dictionary)->bool:
	if not b.alive or b.hp<=0 or b.has("containment") or b.has("underground") or concealed(w,a):return false
	if w.distance(w.pos(a.cell),w.pos(b.cell))>HUMAN_SIGHT:return false
	return w.Birds.Life.Perception.direct(w,a,b,float(HUMAN_SIGHT*32+32)) if w.expanded_formal_kanto else w.Habitat.sight_clear(w,Motor.point3(w,a)+Vector3(0,0,8),Motor.point3(w,b)+Vector3(0,0,8))
static func human_reaction(w,a:Dictionary,b:Dictionary)->Dictionary:
	if b.is_empty() or b.species_id!="HUMAN" or a.uid==b.uid or not b.alive or b.hp<=0 or b.has("containment") or b.has("underground"):return {}
	var policy:=human_policy(w,a,w.HumanNPC.owner(b),w.pos(b.cell))
	return policy if not policy.is_empty() and human_visible(w,a,b) else {}
static func human_contact_allowed(w,a:Dictionary,who:String,at:Vector2i)->bool:
	# Physical observation and social permission are different predicates.
	# An unfamiliar territorial animal may be seen, never handled freely.
	if a.get("custody","")!="wild" or a.species_id=="HUMAN" or not Profiles.mobile(a):return true
	if active(a):return false
	var r:Dictionary=w.Trainer.relation(a,who)
	var t:=Traits.traits(a)
	var record:=Relations.interaction_record(a,who,w.minute)
	var trust:bool=int(r.trust)>=12 or not record.is_empty() and int(record.data.weight)>0 and int(r.trust)>=(6 if record.data.reason=="offering" else 2)
	var calm:bool=(float(t.social)+float(t.cooperation))*0.5>=0.61 and a.stress<45.0 and not Profiles.solitary(a) and Profiles.territoriality(a)<0.50 and not natural_human_enemy(a)
	if not human_policy(w,a,who,at).is_empty():return false
	return trust or calm
static func human_notice(w,a:Dictionary,b:Dictionary)->void:
	if a.get("custody","")!="wild" or not Profiles.mobile(a) or w.duel_of(a.uid)!="":return
	var old:Dictionary=a.get("defense",{})
	if old.get("kind") in ["hit","predator","enemy","competition"]:return
	if old.get("kind")=="intruder" and old.get("source")==b.uid and old.get("cell")==b.cell and old.get("last_seen")==w.minute:return
	if not human_reaction(w,a,b).is_empty():alert(w,a,b.uid,w.pos(b.cell),"intruder")
static func can_confront_human(w,a:Dictionary,b:Dictionary)->bool:
	if a.energy<35 or Vitals.percent(a)<65.0 or float(Traits.traits(a).courage)<0.48:return false
	var own:Dictionary=w.individual.stats(a);var foe:Dictionary=w.individual.stats(b)
	return (float(a.hp)+float(own.ATTACK)+float(own.DEFENSE))/maxf(1.0,float(b.hp)+float(foe.ATTACK)+float(foe.DEFENSE))>=0.7
static func defend_human(w,a:Dictionary,b:Dictionary,policy:Dictionary)->bool:
	if not policy.guard or not can_confront_human(w,a,b):return false
	if w.distance(w.pos(a.cell),w.pos(b.cell))>int(policy.close):
		if policy.get("revenge",false) and grounded(a):
			# Chase only the physically perceived target; never read a hidden
			# or remote location. Use the normal motor and collision rules.
			var here:Vector2i=w.pos(a.cell);var there:Vector2i=w.pos(b.cell)
			var goals:Array=[]
			for d in w.DIRS:
				var q:Vector2i=here+d
				if w.walkable(q) and w.distance(q,there)<w.distance(here,there):goals.append(q)
			goals.sort_custom(func(x,y):return w.distance(x,there)<w.distance(y,there))
			for q in goals:
				if Motor.queue_ground(w,a,q,"crawl"):
					w.event("wild_pursuit_step",a.uid,{"target":b.uid,"cell":w.xy(q)})
					return true
			# If an immediate edge is blocked, try a legal contact stand
			# using the ordinary path owner. At most two route admissions.
			var stands:Array=[]
			for d in w.DIRS:
				var q:Vector2i=there+d*w.Combat.spacing(a,b,d)
				if w.inside(q) and q!=here and w.walkable(q) and w.SpatialMotion.landing_clear(w,a,q):stands.append(q)
			stands.sort_custom(func(x,y):return w.distance(x,here)<w.distance(y,here))
			for q in stands.slice(0,2):
				w.approach(a,{"id":"","goal":q},"crawl")
				if a.has("rt_walk") or a.has("rt_space"):
					w.event("wild_pursuit_step",a.uid,{"target":b.uid,"cell":w.xy(q)})
					return true
		# Hold the claimed area and visibly warn, rather than charge at a
		# distant observer or abandon children.
		a.activity="startle";return true
	var group=w.Realtime.Group
	if w.duel_of(a.uid)!="" or not group.live_member(w,a) or not w.Realtime.connected_pair(w,a,b):
		a.activity="startle";return true
	# A real moving intruder can be stopped by entering combat. Never
	# teleport or drop an airborne/swimming body to force admission.
	if b.has("rt_walk") and not b.has("rt_space") and not b.has("rt_air") and b.attached=="":
		Motor.cancel_walk(b)
	if not group.live_member(w,b):
		a.activity="startle";return true
	var edge={"source":a.uid,"target":b.uid,"self_intent":true}
	if w.duel_of(b.uid)!="" and not group.bridge_possible(w,a,b):
		a.activity="startle";return true
	w.event("actor_engagement_intent",a.uid,{"edge":edge,"reason":"territory_intrusion"})
	var started:bool=group.request(w,a,b,edge) if w.duel_of(b.uid)!="" else group.start(w,[a.uid,b.uid],true,[edge])
	if not started:a.activity="startle"
	return true
static func willing_to_drive(w,a:Dictionary,b:Dictionary)->bool:
	if not senses_enemy(w,a,b) or not grounded(a) or not grounded(b) or concealed(w,a): return false
	if float(Traits.traits(a).courage)-Traits.fear(a,b.uid,w.minute)<0.60 or a.energy<65 or Vitals.percent(a)<85 or a.stress>=60: return false
	var own:Dictionary=w.individual.stats(a); var foe:Dictionary=w.individual.stats(b)
	# Bold, sufficiently strong larvae may drive a nearby enemy away;
	# do not encourage a tiny larva to charge a healthy giant bird.
	var ratio:float=(float(a.hp)+float(own.ATTACK)+float(own.DEFENSE))/maxf(1.0,float(b.hp)+float(foe.ATTACK)+float(foe.DEFENSE))
	return ratio>=0.85
static func active(a:Dictionary)->bool:
	return not a.get("defense",{}).is_empty()
static func grounded(a:Dictionary)->bool:
	return a.attached=="" and not a.get("space_airborne",false) and not a.has("rt_air") and not a.has("rt_space") and not a.has("rt_walk")
static func at_refuge(w,a:Dictionary,id:String)->bool:
	if not w.resources.has(id): return false
	var r:Dictionary=w.resources[id]
	if r.kind=="tree":
		return a.attached==id and a.uid in r.occupants and not a.has("rt_space") and not a.has("rt_walk") and Habitat.fits_canopy(a,r,int(a.get("branch_slot",-1)))
	if r.kind not in ["grass","shrub","reed","moss","litter"] or r.stock<=0 or not grounded(a) or not Habitat.fits_cover(a,r): return false
	return Motor.point(a).distance_to(Vector2(w.pos(w.resources[id].cell))*32.0)<0.01
static func concealed(w,a:Dictionary)->bool:
	var d:Dictionary=a.get("defense",{})
	return a.alive and a.hp>0 and d.get("phase")=="hidden" and at_refuge(w,a,d.get("refuge",""))
static func occupant(w,id:String)->String:
	for a in w.animals.values():
		if a.get("defense",{}).get("refuge","")==id and concealed(w,a): return a.uid
	return ""
static func detectable(w,observer_cell:Vector2i,a:Dictionary)->bool:
	# Vegetation blocks distant direct discovery, not an adjacent search.
	# It never removes the animal from physics, the world or its save.
	return not a.has("containment") and not a.has("underground") and not w.Entities.Thermal.submerged(w,a) and (not concealed(w,a) or w.distance(observer_cell,w.pos(a.cell))<=1)
static func claimed(w,id:String,uid:String)->bool:
	for other in w.animals.values():
		if other.uid!=uid and other.alive and other.get("defense",{}).get("refuge","")==id: return true
		if other.uid!=uid and other.alive and other.activity=="hide" and w.pos(other.cell)==w.pos(w.resources[id].cell): return true
	for activity in w.activities.values():
		for other in activity.get("game",{}).get("hiders",{}):
			if other!=uid and activity.game.hiders[other]==id: return true
	return false
static func canopy_choice(w,a:Dictionary,threat:Vector2i)->Dictionary:
	if not w.spatial_motion_enabled or (not Profiles.get_profile(a).get("climb",false) and not Profiles.flies(a)): return {}
	var best:Dictionary={}; var cost:=999
	var context:Dictionary={};var blockers:Dictionary={};var blockers_ready:=false
	# The canonical tree-kind index preserves insertion order. Exclude
	# every non-tree resource without scanning the full world dictionary.
	var ids:Array=w.resource_kind_index.get("tree",[]) if w.kanto_test_profile else w.resources.keys()
	for id in ids:
		var r:Dictionary=w.resources.get(id,{})
		if r.get("kind")!="tree": continue
		if a.attached!=r.id and (a.attached!="" or w.distance(w.pos(a.cell),w.pos(r.cell))>7 or w.distance(threat,w.pos(r.cell))<2): continue
		if claimed(w,r.id,a.uid) or w.Courtship.tree_reserved(w,r.id,a.uid): continue
		if a.attached==r.id and at_refuge(w,a,r.id): return {"id":r.id,"goal":a.cell.duplicate(),"slot":w.branch_slot(a)}
		if a.attached!="" or w.distance(w.pos(a.cell),w.pos(r.cell))>7 or w.distance(threat,w.pos(r.cell))<2: continue
		for p in w.available_cells(r,Profiles.flies(a)):
			if p==w.player_obstacle or w.distance(p,threat)<2: continue
			var origin:=Vector3(p.x*32,p.y*32,0)
			if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
			if not w.SpatialMotion.landing_clear(w,a,p,context): continue
			if not blockers_ready:
				blockers={} if Profiles.flies(a) else w.ground_blockers(a.uid);blockers_ready=true
			var path:Array=w.route(w.pos(a.cell),p,Profiles.flies(a),blockers)
			if p!=w.pos(a.cell) and path.is_empty(): continue
			if path.any(func(step):return w.distance(step,threat)<2): continue
			for slot in range(w.Entities.tree_slots(r)):
				if not Habitat.fits_canopy(a,r,slot) or not w.SpatialMotion.branch_load_clear(w,a,r,slot): continue
				if r.occupants.any(func(uid):return uid!=a.uid and w.branch_slot(w.animals[uid])==slot): continue
				var target:Vector3=w.SpatialMotion.branch_position(w,r,slot)
				if not w.SpatialMotion.branch_corridor(w,a,r,origin,target): continue
				if path.size()<cost:
					cost=path.size(); best={"id":r.id,"goal":w.xy(p),"slot":slot}
	return best
static func canopy_tick(w,a:Dictionary,threat:Vector2i)->bool:
	var d:Dictionary=a.defense
	var tree:Dictionary=w.resources.get(d.refuge,{})
	if tree.get("kind")!="tree":
		var choice:=canopy_choice(w,a,threat)
		if choice.is_empty(): return false
		d.refuge=choice.id; d.canopy_goal=choice.goal; d.canopy_slot=choice.slot
		tree=w.resources[d.refuge]
	if at_refuge(w,a,tree.id):
		if d.phase!="hidden":
			d.phase="hidden"
			tree.interactions=int(tree.get("interactions",0))+1; tree.last_interaction=w.minute
			w.event("refuge_entered",a.uid,{"resource":tree.id,"source":d.source,"canopy":true,"slot":w.branch_slot(a)})
		a.activity="hide"; a.target=tree.id
		return true
	if not d.has("canopy_goal") or claimed(w,tree.id,a.uid) or w.Courtship.tree_reserved(w,tree.id,a.uid):
		d.refuge=""; d.erase("canopy_goal"); d.erase("canopy_slot"); return false
	d.phase="flee"
	if w.approach(a,{"id":tree.id,"goal":w.pos(d.canopy_goal)},"fly" if Profiles.flies(a) else "crawl"):
		if not w.attach(a,tree.id,int(d.canopy_slot)) and not a.has("rt_space"):
			d.refuge=""; d.erase("canopy_goal"); d.erase("canopy_slot"); return false
	return true
static func alert(w,a:Dictionary,source:String,where:Vector2i,kind:String)->void:
	if w.has_method("wake_cohort_actor"):w.wake_cohort_actor(a.uid)
	if kind=="player" and not w.player_perception_enabled: return
	if not Profiles.mobile(a) or w.Birds.dependent(a) or not w.inside(where): return
	if kind=="hit" and (source==a.uid or not w.animals.has(source)): return
	if kind=="predator" and (not w.animals.has(source) or w.animals[source].get("bird_hunt",{}).get("prey","")!=a.uid): return
	if kind=="enemy" and (not w.animals.has(source) or not senses_enemy(w,a,w.animals[source])): return
	if kind=="competition" and (not w.animals.has(source) or source==a.uid or w.Competition.recent(a,"competition_yielded",source,w.minute,180).is_empty()): return
	if kind=="player" and source!="player": return
	if kind=="intruder" and (not w.animals.has(source) or w.animals[source].species_id!="HUMAN" or source==a.uid):return
	var old:Dictionary=a.get("defense",{})
	if old.get("kind") in ["hit","predator","enemy","competition"] and kind in ["player","intruder"]: return
	if old.get("kind")=="predator" and kind=="enemy" and old.get("source")==source: return
	if old.get("kind")=="hit" and kind=="enemy": return
	if old.get("source")==source and old.get("kind")==kind:
		old.last_seen=w.minute; old.cell=w.xy(where)
		if kind=="hit":
			old.phase="flee"; old.refuge=""
		return
	if w.duel_of(a.uid)!="": return
	w.Social.cancel(w,a); w.Leisure.remove(w,a,"danger"); w.Courtship.cancel(w,a)
	Motor.cancel_walk(a)
	a.defense={"source":source,"kind":kind,"cell":w.xy(where),"origin":a.cell.duplicate(),"last_seen":w.minute,"phase":"flee","refuge":"","countered":false}
	a.activity="startle"
	w.event("danger_detected",a.uid,{"source":source,"kind":kind,"cell":w.xy(where)})
static func clear(w,a:Dictionary,reason:String)->void:
	if not active(a): return
	var ended:Dictionary=a.defense.duplicate(true)
	w.event("danger_ended",a.uid,{"source":a.defense.source,"reason":reason})
	a.erase("defense")
	if reason=="safe": w.Experience.escape(w,a,ended)
	if a.activity in ["hide","startle"]: a.activity="rest"
static func player_approach(w,a:Dictionary,from:Vector2i,to:Vector2i)->void:
	if a.get("trainer_id","")==w.Trainer.PLAYER or a.get("player_avatar",false):return
	if not Profiles.mobile(a) or w.Birds.dependent(a) or w.duel_of(a.uid)!="" or not a.alive or a.hp<=0:return
	if not w.inside(from) or not w.inside(to):return
	var native:Dictionary=w.animals.get(w.get_meta("native_player_uid",""),{})
	if not native.is_empty():
		human_notice(w,a,native);return
	if not w.player_perception_enabled:return
	var p:Vector2i=w.pos(a.cell);var d:int=w.distance(p,to)
	if d>4 or d>=w.distance(p,from) or concealed(w,a):return
	var attitude:=Relations.interaction_attitude(a,w.Trainer.PLAYER,w.minute)
	if attitude>0 and w.Trainer.relation(a,w.Trainer.PLAYER).trust>=2:return
	if d>(4 if attitude<0 else 2) or not detectable(w,to,a):return
	alert(w,a,"player",to,"player")
static func observe_player(w,a:Dictionary)->void:
	player_approach(w,a,w.player_previous,w.player_obstacle)
static func find_refuge(w,a:Dictionary,threat:Vector2i)->String:
	var here:Vector2i=w.pos(a.cell); var best:=""; var cost:=999
	var context:Dictionary={};var blockers:Dictionary={};var blockers_ready:=false
	var ids:Array=[]
	# ThingGrid-style local queries, retaining the original sorted UID
	# tie-break and exact Manhattan distance/stock/fit predicates.
	if w.expanded_formal_kanto and w.regional_resource_enabled and w.get_meta("exact_landing_search_context",true):
		for kind in ["grass","shrub","reed","moss","litter"]:
			ids.append_array(w.indexed_resource_ids(kind,here,8))
	else:ids=w.resources.keys()
	ids.sort()
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind not in ["grass","shrub","reed","moss","litter"] or r.stock<=0: continue
		var p:Vector2i=w.pos(r.cell)
		if w.distance(here,p)>8 or w.distance(threat,p)<2 or p==w.player_obstacle: continue
		if w.distance(threat,p)<w.distance(threat,here): continue
		if not Habitat.fits_cover(a,r) or claimed(w,id,a.uid): continue
		if w.spatial_motion_enabled:
			if context.is_empty():context=w.SpatialMotion.landing_search_context(w,a)
			if not w.SpatialMotion.landing_clear(w,a,p,context): continue
		if not blockers_ready:blockers=w.ground_blockers(a.uid);blockers_ready=true
		var path:Array=w.route(here,p,false,blockers)
		if here!=p and path.is_empty(): continue
		var unsafe:=false
		for step in path:
			if w.distance(step,threat)<2: unsafe=true; break
		if unsafe: continue
		if path.size()<cost: best=id; cost=path.size()
	return best
static func escape_goal(w,a:Dictionary,threat:Vector2i)->Vector2i:
	var here:Vector2i=w.pos(a.cell); var best:=here; var distance:int=w.distance(here,threat)
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if w.expanded_formal_kanto and grounded(a):
		var options:=retreat_candidates(w,a,threat,blocked,5)
		for row in options.slice(0,8):
			if w.SpatialMotion.landing_clear(w,a,row.goal):return row.goal
	for d in w.DIRS:
		var p:Vector2i=here+d
		if not w.Entities.surface_passable(w,a,p) or p==w.player_obstacle or blocked.has(w.key(p)): continue
		if w.spatial_motion_enabled and not w.SpatialMotion.landing_clear(w,a,p): continue
		var value:int=w.distance(p,threat)
		if value>distance: distance=value; best=p
	return best
static func retreat_candidates(w,a:Dictionary,threat:Vector2i,blocked:Dictionary,steps:int)->Array:
	var here:Vector2i=w.pos(a.cell)
	var wet:=Profiles.aquatic_resident(a)
	var routes:Dictionary=Reach.water_routes(w,here,blocked,steps,a) if wet else Reach.distances(w,here,steps,blocked)
	var out:Array=[]
	for q in routes:
		if q==here or w.distance(q,threat)<=w.distance(here,threat):continue
		var path:Array=Reach.path_from(routes,here,q) if wet else []
		var length:int=path.size() if wet else int(routes[q])
		if length<=0:continue
		out.append({"goal":q,"score":float(w.distance(q,threat)-w.distance(here,threat))*3.0-float(length)*0.5-risk_cost(w,a,q)*0.2,"routes":routes})
	out.sort_custom(func(a,b):return a.score>b.score)
	return out
static func tick(w,a:Dictionary)->bool:
	if not w.player_perception_enabled and a.get("defense",{}).get("kind")=="player":
		clear(w,a,"observer_disabled")
	# The legacy coordinate-only observer is only for the old lab.
	if not w.animals.has(w.get_meta("native_player_uid","")):observe_player(w,a)
	observe_enemies(w,a)
	if not active(a):
		if not Profiles.mobile(a) or w.duel_of(a.uid)!="" or a.hunger>=85 or a.thirst>=85 or a.energy<8:return false
		var sense=w.Birds.Life.Perception
		var cue:Dictionary=sense.phantom(w,a,"vision")
		if cue.is_empty():cue=sense.phantom(w,a,"hearing")
		if cue.is_empty() or cue.point.distance_to(Motor.point3(w,a))>response_radius(w,a):return false
		if cue.get("species_id","")!="" and not natural_enemy(a,{"species_id":cue.species_id,"is_egg":false,"size_value":0.0}):return false
		var here:Vector2i=w.pos(a.cell)
		var threat:=Vector2i(roundi(cue.point.x/32.0),roundi(cue.point.y/32.0))
		if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):return true
		var goal:=escape_goal(w,a,threat)
		if goal!=here:w.approach(a,{"id":"","goal":goal},"crawl")
		else:a.activity="startle"
		return true
	if not Profiles.mobile(a):
		clear(w,a,"unavailable"); return false
	var d:Dictionary=a.defense
	if d.kind=="competition" and w.Competition.recent(a,"competition_yielded",d.source,w.minute,180).is_empty():
		clear(w,a,"competition_expired"); return false
	var here:Vector2i=w.pos(a.cell)
	var threat:Vector2i=w.pos(d.cell)
	var seen:=false
	if d.kind=="intruder":
		var intruder:Dictionary=w.animals.get(d.source,{})
		if intruder.is_empty() or not intruder.alive or intruder.hp<=0 or intruder.has("underground") or intruder.has("containment"):
			clear(w,a,"intruder_gone");return false
		var policy:=human_reaction(w,a,intruder)
		if not policy.is_empty():
			threat=w.pos(intruder.cell);seen=true
			d.last_seen=w.minute;d.cell=w.xy(threat)
			if defend_human(w,a,intruder,policy):return true
		elif human_policy(w,a,w.HumanNPC.owner(intruder),w.pos(intruder.cell)).is_empty():
			clear(w,a,"intruder_left");return false
	elif d.kind=="player" and w.inside(w.player_obstacle):
		threat=w.player_obstacle; seen=w.distance(here,threat)<=SIGHT_CELLS
	elif d.kind in ["hit","predator","enemy","competition"] and w.animals.has(d.source):
		var other:Dictionary=w.animals[d.source]
		if other.alive and other.hp>0:
			threat=w.pos(other.cell); seen=senses_enemy(w,a,other) and Motor.point3(w,a).distance_to(Motor.point3(w,other))<=response_radius(w,a) if d.kind in ["enemy","predator"] else w.distance(here,threat)<=SIGHT_CELLS
	if seen:
		d.last_seen=w.minute; d.cell=w.xy(threat)
	if not seen and w.minute-int(d.last_seen)>=SAFE_MINUTES:
		clear(w,a,"safe"); return false
	if w.environment_enabled and d.refuge!="":
		var r:Dictionary=w.resources.get(d.refuge,{})
		var suitable:bool=not r.is_empty() and (Habitat.fits_canopy(a,r,int(d.get("canopy_slot",-1))) if r.get("kind")=="tree" else r.get("kind") in ["grass","shrub","reed","moss","litter"] and r.stock>0 and Habitat.fits_cover(a,r))
		if not suitable:
			var old:String=d.refuge
			d.refuge=""; d.erase("canopy_goal"); d.erase("canopy_slot"); d.phase="flee"
			if a.target==old:
				Motor.cancel_navigation(a); a.target=""
			w.event("refuge_invalidated",a.uid,{"resource":old,"reason":"cover_lost"})
	# Critical needs take precedence over remaining hidden once the threat
	# is no longer immediately beside the animal.
	if (a.hunger>=85 or a.thirst>=85 or a.energy<8) and w.distance(here,threat)>1:
		clear(w,a,"urgent_need"); return false
	if a.has("rt_walk") or a.has("rt_space"): return true
	if d.kind=="enemy" and relocation_due(w,a) and grounded(a) and a.custody=="wild" and Profiles.stage(a,"adult") and a.energy>=25 and w.distance(here,threat)>6 and w.get_meta("regional_migration_enabled",false) and w.optional_due(a,60):
		clear(w,a,"relocate");return false
	if seen and d.kind=="hit" and not d.countered and w.Realtime.Group.try_conflict(w,a): return true
	if d.kind in ["enemy","predator"] and seen and not d.countered and d.phase!="hidden" and willing_to_drive(w,a,w.animals[d.source]) and w.Combat.start_defense(w,a.uid,d.source): return true
	if w.resources.get(d.refuge,{}).get("kind")=="tree" or a.attached!="" or Profiles.flies(a):
		if canopy_tick(w,a,threat): return true
	if Profiles.flies(a):
		d.phase="flee"; d.refuge=""
		var best:=here; var far:int=w.distance(here,threat)
		for step in w.DIRS:
			var next:Vector2i=here+step
			if w.walkable(next,true) and w.distance(next,threat)>far:
				best=next; far=w.distance(next,threat)
		if best!=here: w.approach(a,{"id":"","goal":best,"keep_air":true},"fly")
		else: a.activity="startle"
		return true
	if d.refuge!="" and at_refuge(w,a,d.refuge) and not claimed(w,d.refuge,a.uid) and (not seen or w.distance(here,threat)>1):
		if d.phase!="hidden":
			d.phase="hidden"; var r:Dictionary=w.resources[d.refuge]
			r.interactions=int(r.get("interactions",0))+1; r.last_interaction=w.minute
			w.event("refuge_entered",a.uid,{"resource":d.refuge,"source":d.source})
		a.activity="hide"; a.target=d.refuge
		return true
	d.phase="flee"
	if d.refuge!="" and (claimed(w,d.refuge,a.uid) or w.distance(threat,w.pos(w.resources[d.refuge].cell))<2): d.refuge=""
	if d.refuge=="" and w.Caves.try_refuge(w,a,threat): return true
	if d.refuge=="": d.refuge=find_refuge(w,a,threat)
	if d.refuge!="":
		w.approach(a,{"id":d.refuge,"goal":w.pos(w.resources[d.refuge].cell)},"crawl")
		return true
	if canopy_tick(w,a,threat): return true
	var goal:=escape_goal(w,a,threat)
	if goal!=here:
		w.approach(a,{"id":"","goal":goal},"swim" if Profiles.aquatic_resident(a) else "crawl")
		return true
	# No synthetic hit: the counter uses the authoritative existing realtime
	# Tackle session, only if a real attacker remains in reach.
	if d.kind in ["hit","enemy","predator"] and not d.countered and seen and w.Combat.start_defense(w,a.uid,d.source):
		return true
	a.activity="startle"
	return true
static func valid(w,a:Dictionary,actors:Dictionary,resources:Dictionary,now:int)->bool:
	if not a.has("defense"): return true
	if not Profiles.mobile(a): return false
	var d:Variant=a.defense
	if not d is Dictionary or d.get("kind") not in ["player","hit","predator","enemy","competition","intruder"] or d.get("phase") not in ["flee","hidden","counter"] or not d.get("source") is String or not d.get("refuge") is String or not d.get("countered") is bool: return false
	if not w.Combat.integral(d.get("last_seen")) or d.last_seen<0 or d.last_seen>now or not d.get("cell") is Array or d.cell.size()!=2 or not w.Combat.integral(d.cell[0]) or not w.Combat.integral(d.cell[1]) or not w.inside(w.pos(d.cell)): return false
	if d.has("origin") and (not d.origin is Array or d.origin.size()!=2 or not w.Combat.integral(d.origin[0]) or not w.Combat.integral(d.origin[1]) or not w.inside(w.pos(d.origin))): return false
	if d.kind=="player" and d.source!="player": return false
	if d.kind=="intruder" and (d.source==a.uid or not actors.has(d.source) or not actors[d.source] is Dictionary or actors[d.source].get("species_id")!="HUMAN"):return false
	if d.kind in ["hit","predator","enemy","competition"] and (d.source==a.uid or not actors.has(d.source)): return false
	if d.kind=="competition" and w.Competition.recent(a,"competition_yielded",d.source,now,180).is_empty(): return false
	if d.kind in ["predator","enemy"] and not natural_enemy(a,actors[d.source]): return false
	if d.refuge!="":
		if not resources.has(d.refuge): return false
		var r:Dictionary=resources[d.refuge]
		if r.kind=="tree":
			if not w.Combat.integral(d.get("canopy_slot")) or not Habitat.fits_canopy(a,r,int(d.canopy_slot)) or not d.get("canopy_goal") is Array or d.canopy_goal.size()!=2 or not w.Combat.integral(d.canopy_goal[0]) or not w.Combat.integral(d.canopy_goal[1]) or not w.inside(w.pos(d.canopy_goal)) or w.distance(w.pos(d.canopy_goal),w.pos(r.cell))!=1: return false
			if d.phase=="hidden" and (a.attached!=r.id or a.uid not in r.occupants or int(a.get("branch_slot",-1))!=int(d.canopy_slot) or a.has("rt_space") or a.has("rt_walk") or a.activity!="hide"): return false
		elif r.kind not in ["grass","shrub","reed","moss","litter"] or not Habitat.fits_cover(a,r): return false
		elif d.phase=="hidden" and (a.cell!=r.cell or not grounded(a) or a.activity!="hide" or Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.01): return false
	elif d.phase=="hidden": return false
	if d.phase=="counter" and (d.kind not in ["hit","enemy","predator"] or not d.countered): return false
	return true
