extends RefCounted
## Ballistic ground takeoff using the same physical rt_air point as flight.
## This file owns vertical momentum, not an additional position or damage model.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const GRAVITY=320.0
const MAX_HEIGHT=48.0
const MAX_V=176.0
const MAGNET_HEIGHT=24.0
static func capable(a:Dictionary)->bool:
	return a.get("rt_jump",{}).has("magnet") or natural_capable(a)
static func natural_capable(a:Dictionary)->bool:
	var p:=Profiles.get_profile(a)
	# Shared anatomical classes; profiles may explicitly override this capability.
	return bool(p.get("jump",p.get("body","") in ["bird","biped","quadruped"] or Profiles.aquatic_resident(a))) and bool(p.get("mobile",false)) and not Profiles.hovers(a)
static func height(w,a:Dictionary)->float:
	var volume:=Body.collision_volume(a)
	var strength:float=float(w.individual.stats(a).ATTACK)
	var velocity:float=w.individual.speed_stat(a)
	var condition:=clampf(Vitals.percent(a)/100.0,0.0,1.0)*lerpf(0.5,1.0,clampf(float(a.energy)/100.0,0.0,1.0))
	var drive:=clampf(sqrt(maxf(0.0,strength+velocity)/100.0),0.25,1.6)
	return clampf((volume.z*1.2+12.0)*drive*condition/maxf(0.6,sqrt(Profiles.Size.inertia(a,Profiles.get_profile(a)))),4.0,MAX_HEIGHT)
static func possible(w,s:Dictionary,a:Dictionary)->bool:
	if w.Realtime.Program.EnvironmentSkill.forced_ground(s,a.uid):return false
	if not w.continuous_space_enabled or not w.spatial_motion_enabled or s.has("cave") or (s.get("airborne_combat",false) and not s.get("spatial_bout",false)) or not Profiles.mobile(a) or not natural_capable(a) or a.has("rt_air") or a.has("rt_space") or a.has("rt_walk") or a.attached!="" or a.energy<8 or a.get("status") in ["SLEEP","FROZEN"]: return false
	var at:Vector3=w.Motor.point3(w,a)
	return absf(at.z)<0.001 and support(w,a,w.pos(a.cell)) and w.Motor.clear3(w,a,at,at+Vector3(0,0,height(w,a))) and w.Motor.clear3(w,a,at,at)
static func support(w,a:Dictionary,p:Vector2i)->bool:
	return w.Entities.liquid_at(w,p) if Profiles.aquatic_resident(a) else w.walkable(p)
static func active(a:Dictionary)->bool:
	return a.has("rt_jump") and a.has("rt_air")
static func z(a:Dictionary)->float:
	return float(a.rt_air[2]) if active(a) else 0.0
static func begin(w,s:Dictionary,a:Dictionary)->bool:
	if not possible(w,s,a): return false
	var h:=height(w,a)
	a.rt_jump={"vz":snappedf(sqrt(2.0*GRAVITY*h),0.000001),"age":0}
	if not step(w,a) or not active(a):
		a.erase("rt_jump"); return false
	w.event("ground_jump_started",a.uid,{"session":s.id,"height_limit":h,"point":a.rt_air.duplicate(),"medium":"water" if Profiles.aquatic_resident(a) else "ground"})
	return true
static func magnetic_possible(w,s:Dictionary,a:Dictionary)->bool:
	if not s.get("spatial_bout",false) or not w.continuous_space_enabled or not w.spatial_motion_enabled or not Profiles.mobile(a) or a.has("rt_air") or a.has("rt_space") or a.has("rt_walk") or a.attached!="" or a.energy<8 or w.Realtime.Program.EnvironmentSkill.forced_ground(s,a.uid):return false
	var at:Vector3=w.Motor.point3(w,a)
	return absf(at.z)<0.001 and support(w,a,w.pos(a.cell)) and w.Motor.clear3(w,a,at,at+Vector3(0,0,MAGNET_HEIGHT))
static func begin_magnetic(w,s:Dictionary,a:Dictionary,p:Dictionary)->bool:
	if not magnetic_possible(w,s,a):return false
	a.rt_jump={"vz":48.0,"age":0,"magnet":p.duplicate(true),"session":s.id}
	if not step(w,a) or not active(a):
		a.erase("rt_jump");return false
	return true
static func magnetic_live(w,a:Dictionary)->bool:
	var j:Dictionary=a.get("rt_jump",{})
	if not j.has("magnet") or a.hp<=0:return false
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var p:Dictionary=w.Realtime.Program.EnvironmentSkill.magnetic(s,a.uid)
	return s.get("id","")==j.session and not p.is_empty() and p.attack==j.magnet.attack
static func step(w,a:Dictionary,horizontal:Vector2=Vector2.ZERO,contact_body:Dictionary={})->bool:
	if not a.has("rt_jump"): return false
	if not a.alive: a.erase("rt_jump"); return false
	var j:Dictionary=a.rt_jump
	var at:Vector3=w.Motor.point3(w,a)
	var dt:float=w.Motor.DT
	var forced:bool=w.Realtime.Program.EnvironmentSkill.forced_ground(w.duels.get(w.duel_of(a.uid),{}),a.uid)
	if forced:j.vz=minf(float(j.vz),0.0)
	var vz:=clampf(float(j.vz)-GRAVITY*dt*(2.0 if forced else 1.0),-MAX_V,MAX_V)
	var lift:=magnetic_live(w,a)
	if lift:
		vz=clampf((MAGNET_HEIGHT-at.z)/dt,-48.0,48.0)
		j.vz=vz
	var shift:=horizontal.limit_length(w.Motor.actor_speed(w,a,2.0)*dt)
	# Aquatic residents must land in liquid, not strand on dry ground.
	if Profiles.aquatic_resident(a) and not support(w,a,Vector2i(roundi((at.x+shift.x)/32.0),roundi((at.y+shift.y)/32.0))): shift=Vector2.ZERO
	var next:=Vector3(at.x+shift.x,at.y+shift.y,clampf(at.z+(float(j.vz)+vz)*0.5*dt,0.0,MAGNET_HEIGHT if lift else MAX_HEIGHT))
	if not contact_body.is_empty():
		var fraction:float=w.Motor.contact3(a,contact_body,at,next,w.Motor.point3(w,contact_body))
		if fraction>=0.0: next=at.lerp(next,fraction)
	# Native move_air is extended only to accept a finite ballistic impulse.
	# All actual sweeps and movement energy are still checked there.
	if not w.Motor.move_air(w,a,next,a.hp<=0):
		if next.z>at.z:
			j.vz=0.0
			return active(a)
		# A body has entered the landing footprint. Slide a real bounded step
		# toward a free landing column, without teleport or free horizontal speed.
		var moved:=false
		# The footprint can require several legal steps to clear. Checking
		# only a single tick's adjacent ground column traps a descending
		# body above an occupied footprint. Search a bounded landing ring,
		# then travel toward it through the same authoritative motor.
		var speed:float=w.Motor.actor_speed(w,a,1.5)
		# Unconscious bodies can slide off a support under gravity, not fly.
		if a.hp<=0:speed=minf(40.0,absf(vz)*0.25)
		var step_length:=minf(2.0,speed*dt)
		if step_length>0.01:
			var chosen:=at
			for radius in [4.0,8.0,16.0,24.0,32.0,48.0,64.0]:
				for index in range(8):
					var d:=Vector2.from_angle(TAU*float(index)/8.0)
					var q:Vector3=at+Vector3(d.x,d.y,0)*float(radius)
					var ground:=Vector3(q.x,q.y,0)
					var cell:=Vector2i(roundi(q.x/32.0),roundi(q.y/32.0))
					if not support(w,a,cell) or not w.Motor.clear3(w,a,at,q) or not w.Motor.clear3(w,a,q,ground):continue
					chosen=q;break
				if chosen!=at:break
			if chosen!=at:moved=w.Motor.move_air(w,a,at.move_toward(chosen,step_length),a.hp<=0)
		j.vz=snappedf(vz,0.000001); j.age=mini(3600,int(j.age)+1)
		return active(a) and (moved or at.z>0)
	j.vz=snappedf(vz,0.000001); j.age=mini(3600,int(j.age)+1)
	if not a.has("rt_air"):
		a.erase("rt_jump")
		a.activity="land" if a.hp>0 else "knockdown"
		w.event("ground_jump_landed",a.uid,{"point":w.Motor.pack3(w.Motor.point3(w,a)),"medium":"water" if Profiles.aquatic_resident(a) else "ground"})
	else:
		a.activity="hop" if a.hp>0 else "knockdown"
	return true
static func valid(a:Dictionary)->bool:
	var j:Variant=a.get("rt_jump")
	if not j is Dictionary or j.size()!=(4 if j.has("magnet") else 2) or not capable(a) or not a.has("rt_air") or a.get("space_airborne",false) or a.get("flight_level",0)!=0: return false
	if j.has("magnet"):
		var p:Variant=j.magnet
		if not p is Dictionary or p.get("move")!="MAGNETRISE" or p.get("source")!=a.get("uid") or not j.get("session") is String or not a.get("moves",[]).any(func(m):return m.id=="MAGNETRISE"):return false
	if not a.rt_air is Array or a.rt_air.size()!=3 or not a.rt_air.all(func(n):return (n is int or n is float) and is_finite(float(n))): return false
	if not (j.get("vz") is int or j.get("vz") is float) or not is_finite(float(j.vz)) or absf(float(j.vz))>MAX_V: return false
	return (j.get("age") is int or j.get("age") is float) and is_finite(float(j.age)) and j.age==floor(float(j.age)) and j.age>=1 and j.age<=3600 and z(a)>0 and z(a)<=MAX_HEIGHT
