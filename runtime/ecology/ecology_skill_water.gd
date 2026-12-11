extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Medium adapter only. Uses the existing 3D carrier, native receipt,
## metabolism and GAS payload paths; no parallel HP or skill database.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const LIMIT:=90
static func submerged(a:Dictionary)->bool:
	var j:Dictionary=a.get("rt_space",{})
	return Profiles.dive_depth(a)>0 and j.get("action")=="water_dive" and Motor.valid_triple(j.get("point"),Coordinates.MAX_COORD) and j.point[2]< -0.001 and float(j.point[2])>=-Profiles.dive_depth(a)
static func ready(a:Dictionary)->bool:
	if not submerged(a) or not Profiles.mobile(a) or Vitals.percent(a)<50.0: return false
	var j:Dictionary=a.rt_space
	var breath:Dictionary=Profiles.get_profile(a).respiration
	return not j.returning and (breath.medium!="air" or int(j.get("breath_used",0))<int(breath.reserve_ticks)/2)
static func segment(w,f:Vector3,t:Vector3)->bool:
	if not w.environment_enabled or f.z>=0 or t.z>=0: return false
	var n:=maxi(1,ceili(f.distance_to(t)/4.0))
	for i in range(n+1):
		var v:=f.lerp(t,float(i)/n); var p:=Vector2i(roundi(v.x/32),roundi(v.y/32))
		var depth:int=w.Entities.water_depth(w,p)
		if depth<2 or not w.Entities.liquid_at(w,p) or v.z< -float(w.Entities.water_column(w,p)): return false
	return true
# Validate the actual medium on each side of a surface crossing. A
# projectile cannot enter dry underground rock or frozen water.
static func open_segment(w,f:Vector3,t:Vector3)->bool:
	if not f.is_finite() or not t.is_finite(): return false
	if f.z>=0 and t.z>=0: return w.Habitat.sight_clear(w,f,t)
	if f.z<0 and t.z<0: return segment(w,f,t)
	var wet:=f if f.z<0 else t
	var dry:=t if f.z<0 else f
	var surface:=wet.lerp(dry,-wet.z/(dry.z-wet.z))
	var below:=Vector3(surface.x,surface.y,-0.001)
	return segment(w,wet,below) and w.Habitat.sight_clear(w,surface,dry)
static func start(w,a:Dictionary,b:Dictionary)->bool:
	if not w.realtime_combat_enabled or not w.continuous_space_enabled or not w.environment_enabled or a.uid==b.uid or not w.animals.has(a.uid) or not w.animals.has(b.uid) or not is_same(w.animals[a.uid],a) or not is_same(w.animals[b.uid],b): return false
	if a.species_id!=b.species_id or w.duel_of(a.uid)!="" or w.duel_of(b.uid)!="" or not w.Combat.load_types(): return false
	for p in [a,b]:
		if not ready(p) or not w.Combat.can_continue(p,false,true) or not w.Realtime.supported(p) or int(p.get("spar_retry",0))>w.minute or p.leisure_id!="" or p.play_partner!="" or not p.courtship.is_empty(): return false
	if not w.Combat.Traits.willing(a,b,"social") or not w.Combat.Traits.willing(b,a,"social"): return false
	var f:=Motor.point3(w,a); var t:=Motor.point3(w,b)
	if f.distance_to(t)>128 or f.distance_to(t)<1 or not segment(w,f,t): return false
	if w.Combat.CohortConflict.resolve(w,a,b,{},"water"):return true
	for p in [a,b]:
		if not w.Realtime.Program.prepare_innate_trial(w,p,{"water_combat":true}): return false
	if not w.admit_combat([a.uid,b.uid]):return false
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var s:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.cell.duplicate(),b.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"airborne_combat":true,"water_combat":true,"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	w.duels[id]=s; w.duel_members_valid=false; w.Realtime.begin(w,s)
	w.event("water_battle_started",a.uid,{"session":id,"partner":b.uid,"source":Motor.pack3(f),"target":Motor.pack3(t)})
	return true
static func route_step(w,a:Dictionary,d:Vector3,distance:float)->Vector3:
	# Keep the authoritative dive route, its leg and respiration intact.
	var j:Dictionary=a.get("rt_space",{})
	if not submerged(a) or j.is_empty() or j.returning: return Vector3.ZERO
	var leg:int=j.leg
	if leg<1 or leg>=j.route.size(): return Vector3.ZERO
	var at:=Motor.point3(w,a); var lo:=Motor.unpack3(j.route[leg-1]); var hi:=Motor.unpack3(j.route[leg]); var axis:Vector3=(hi-lo).normalized()
	if axis.length()<0.1: return Vector3.ZERO
	var along:=axis.dot(d)
	if absf(along)<0.001: return Vector3.ZERO
	var end:=hi if along>0 else lo
	var dest:=at.move_toward(end,distance)
	if dest.z>=-0.05: dest=at.move_toward(end,maxf(0.0,at.distance_to(end)-0.05))
	if dest.distance_to(at)<0.0001 or not segment(w,at,dest) or not Motor.clear3(w,a,at,dest): return Vector3.ZERO
	return dest-at
static func evade_direction(w,a:Dictionary,b:Dictionary,up:bool)->Vector3:
	var at:=Motor.point3(w,a); var source:=Motor.point3(w,b)
	var best:=Vector3.ZERO; var score:=-INF
	for d in [Vector3.BACK,Vector3.FORWARD]:
		if up and d.z<=0: continue
		var delta:=route_step(w,a,d,8.0)
		if delta.length()<0.1: continue
		var n:=at+delta
		var val:=n.distance_to(source)+absf(delta.z)*0.5
		if val>score: score=val; best=delta.normalized()
	return best
static func swim_step(w,a:Dictionary,b:Dictionary,m:Dictionary,d:Vector3)->bool:
	var at:=Motor.point3(w,a); var step:=route_step(w,a,d,minf(Motor.COMBAT_MAX_PX,Motor.actor_speed(w,a,2.0))*Motor.DT)
	if step==Vector3.ZERO: return false
	a.rt_space.point=Motor.pack3(at+step)
	NutritionSize.pay_energy(a,snappedf(maxf(0.0,float(a.energy)-step.length()/32.0*0.16*w.movement_energy_factor()),0.000001))
	m.air_velocity=Motor.pack3(step/Motor.DT); a.activity="swim"
	w.Realtime.Cognition.travelled(m,step.length(),Motor.point3(w,a))
	return true
static func rise(w,a:Dictionary)->bool:
	# Advance along the existing validated dive column to its actual surface.
	if not ready(a) or not Profiles.aquatic_resident(a): return false
	var j:Dictionary=a.rt_space; var at:=Motor.point3(w,a); var cell:Vector2i=w.pos(a.cell)
	if not w.Entities.liquid_at(w,cell) or Vector2(at.x,at.y).distance_to(Vector2(cell)*32.0)>0.001: return false
	var dest:=at.move_toward(Vector3(at.x,at.y,0),maxf(0.01,Motor.actor_speed(w,a,2.0)*Motor.DT))
	if not open_segment(w,at,dest) or not Motor.clear3(w,a,at,dest): return false
	j.point=Motor.pack3(dest)
	NutritionSize.pay_energy(a,snappedf(maxf(0.0,float(a.energy)-at.distance_to(dest)/32.0*0.25*w.movement_energy_factor()),0.000001))
	if dest.z<0: return false
	a.erase("rt_space"); a.activity="swim"
	w.event("combat_surfaced",a.uid,{"point":Motor.pack3(dest)})
	return true
static func step(w,s:Dictionary,a:Dictionary,b:Dictionary)->void:
	var m:Dictionary=s.rt.motors[a.uid]
	m.age=int(m.age)+1
	# Existing dive route is paused, not replaced; respiration remains live.
	m.air_velocity=[0.0,0.0,0.0]; m.velocity=[0.0,0.0]
	var mixed:bool=s.get("spatial_bout",false)
	if m.stun>0:
		if not m.attack.is_empty(): w.Realtime.resolve(w,s,a,b,m,"interrupted")
		m.stun=int(m.stun)-1; return
	if s.rt.ending!="" or not ready(a) or (not mixed and (not ready(b) or (not w.Realtime.open_fight(s) and int(s.rt.ticks)>LIMIT))):
		if s.rt.ending=="": s.rt.ending="knockout" if a.hp==0 or b.hp==0 else "interrupted"
		return
	if w.Realtime.StatusSkill.immobile(a) or w.Realtime.Secondary.flinching(s,m):
		if not m.attack.is_empty(): w.Realtime.resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		return
	if w.Realtime.Command.before(w,s,a,b,m): return
	if m.phase in ["ready","evade"]:
		var decision:String=w.Realtime.Command.decision(w,s,a,b,m,w.Realtime.Cognition.choose(w,s,a,b,m))
		if decision=="hold": return
		if decision in ["evade","withdraw"]:
			var direction:Vector3=evade_direction(w,a,b,true) if decision=="withdraw" else w.Realtime.Cognition.direction(w,s,a,b,m)
			var moved:=swim_step(w,a,b,m,direction)
			if decision=="withdraw" and not moved and w.Motor.point3(w,a).z>=-0.15:
				var o:Dictionary=m.get("trainer_order",{})
				if o.get("kind")=="retreat":
					m.erase("trainer_order"); w.event("trainer_order_executed",a.uid,{"session":s.id,"kind":"retreat","tick":s.rt.ticks})
				s.rt.ending="interrupted"
			return
	var p:Dictionary=w.Realtime.Program.selected(w,s,a)
	if m.phase=="ready":
		if p.is_empty() or not w.Realtime.Program.venue_permits(s,p.base) or not w.Realtime.Stamina.available(a,p.base) or not w.Realtime.launch_allowed(s): return
		var delta:=Motor.point3(w,b)-Motor.point3(w,a)
		if mixed and not w.Realtime.Program.ranged(p.base) and Motor.point3(w,b).z>=0.0:
			var surface:=Vector3(Motor.point3(w,a).x,Motor.point3(w,a).y,0.0)
			if Profiles.aquatic_resident(a) and surface.distance_to(Motor.point3(w,b))<=Motor.Jump.height(w,a)+w.SpatialMotion.volume(a).length()+w.SpatialMotion.volume(b).length()+24.0:
				rise(w,a)
			return
		if delta.length()<0.001 or not (open_segment(w,Motor.point3(w,a),Motor.point3(w,b)) if mixed else segment(w,Motor.point3(w,a),Motor.point3(w,b))): return
		if w.Realtime.Program.melee(p.base) and not w.Realtime.AirSkill.can_reach(w,a,b,p.base,p): return
		if mixed and not w.Realtime.Program.melee(p.base) and not w.Realtime.Program.ranged(p.base): return
		var h:=delta.normalized(); var flat:=Vector2(h.x,h.y)
		m.air_heading=Motor.pack3(h); m.heading=Motor.pack(flat.normalized() if flat.length()>0.001 else Vector2.RIGHT)
		w.Realtime.face(a,flat); m.phase="windup"; m.age=0; m.intent_tick=int(s.rt.ticks); m.intent_program=w.Realtime.Program.recipe_key(p)
		a.activity="game_ready"
	elif m.phase=="windup":
		if p.is_empty() or not w.Realtime.Program.venue_permits(s,p.base):
			m.phase="recovery"; m.age=0; return
		if m.age>=w.Realtime.SKILLS.get(p.base,w.Realtime.SKILLS.TACKLE).windup: w.Realtime.launch(w,s,a,m)
	elif m.phase=="dash":
		if w.Realtime.Program.melee(m.attack.program.base):
			a.activity="slash"
			var contact:Dictionary=w.Realtime.AirSkill.sweep(w,a,b,m)
			if contact.reason!="": w.Realtime.resolve(w,s,a,b,m,contact.reason,contact.proof)
		else:
			a.activity="gust"
			w.Realtime.EntityRuntime.step(w,s,a,b,m,true)
	elif m.phase=="recovery" and m.age>=w.Realtime.SKILLS.TACKLE.recovery:
		m.phase="ready"; m.age=0
static func history(w,snapshot:Dictionary)->bool:
	var sessions:Dictionary={}
	for e in snapshot.events:
		var d:Dictionary=e.data
		if e.kind=="water_battle_started":
			if not d.get("session") is String or sessions.has(d.session) or not snapshot.animals.has(e.uid) or not snapshot.animals.has(d.get("partner")) or d.partner==e.uid: return false
			for k in ["source","target"]:
				if not Motor.valid_triple(d.get(k),Coordinates.MAX_COORD) or d[k][2]>=0: return false
			sessions[d.session]=[e.uid,d.partner]
		if e.kind not in ["hit","battle_action"] or not d.get("rt",{}).has("water_combat"): continue
		var proof:Dictionary=d.rt
		if proof.water_combat!=true or not proof.has("source_z") or not proof.has("target_z") or not d.get("session") is String: return false
		var pair:Array=[d.attacker,e.uid] if e.kind=="hit" else [e.uid,d.target]
		if sessions.has(d.session) and not pair.all(func(uid):return uid in sessions[d.session]): return false
		if not sessions.has(d.session) and snapshot.events.size()<500: return false
		for xy in [proof.source,proof.target]:
			var cell:=Vector2i(roundi(float(xy[0])/32),roundi(float(xy[1])/32))
			if not snapshot.water_cells.has(w.key(cell)): return false
		if proof.has("air_contact"):
			var c:Dictionary=proof.air_contact
			if c.has("native"):
				if not c.native is Dictionary: return false
				c=c.native
			for k in ["origin","from","to"]:
				if not Motor.valid_triple(c.get(k),Coordinates.MAX_COORD) or c[k][2]>=0: return false
				var at:=Motor.unpack3(c[k]); var cell:=Vector2i(roundi(at.x/32),roundi(at.y/32))
				if not snapshot.water_cells.has(w.key(cell)): return false
	for s in snapshot.get("duels",{}).values():
		if not s.get("water_combat",false): continue
		if sessions.has(s.id) and sessions[s.id]!=s.ids: return false
		if not sessions.has(s.id) and snapshot.events.size()<500: return false
	return true
