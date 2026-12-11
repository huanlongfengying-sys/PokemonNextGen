extends RefCounted
## Spatial actuation adapter: the same attack, recipe and stamina owner
## remains Realtime. This supplies a finite ballistic movement per tick.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
static func attack_jump(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	if not Motor.Jump.possible(w,s,a) or Profiles.flies(a) or not w.Realtime.Cognition.visible(w,a,b): return false
	var p:Dictionary=w.Realtime.Program.selected(w,s,a)
	if p.is_empty() or (p.carrier!="body_contact" and p.carrier!="part_contact"): return false
	var at:=Motor.point3(w,a); var target:Vector3=w.Realtime.Cognition.perceived_point(w,a,b)
	var ext:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
	var height:=Motor.Jump.height(w,a)
	var reach:float=ext.z+height+(6.0*Profiles.Size.geometry_scale(a) if p.carrier=="part_contact" else 0.0)
	var flat:=Vector2(target.x-at.x,target.y-at.y)
	if target.z<=at.z+0.5 or target.z-at.z>reach or flat.length()>maxf(ext.x,ext.y)+Motor.actor_speed(w,a,2.0)*sqrt(2.0*height/Motor.Jump.GRAVITY)+12.0: return false
	if not Motor.Jump.begin(w,s,a): return false
	m.air_velocity=[0.0,0.0,0.0]
	w.event("combat_attack_takeoff",a.uid,{"session":s.id,"move":p.base,"target":b.uid,"height_limit":height})
	return true
static func aim(w,a:Dictionary,b:Dictionary,m:Dictionary)->void:
	var delta:Vector3=w.Realtime.Cognition.perceived_point(w,a,b)-Motor.point3(w,a)
	if delta.length_squared()<0.000001: return
	var h:=delta.normalized()
	m.air_heading=Motor.pack3(h)
	var flat:=Vector2(h.x,h.y)
	m.heading=Motor.pack(flat.normalized() if flat.length()>0.001 else Vector2.RIGHT)
	w.Realtime.face(a,flat)
static func step_jump(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->void:
	var rt=w.Realtime
	var old:=Motor.point3(w,a)
	var active:bool=s.rt.ending=="" and rt.active_actor(w,s,a) and m.stun<=0 and not rt.StatusSkill.immobile(a) and not rt.Secondary.flinching(s,m)
	var magnet:bool=a.get("rt_jump",{}).has("magnet")
	if magnet and (not Motor.Jump.magnetic_live(w,a) or absf(old.z-Motor.Jump.MAGNET_HEIGHT)>0.001):active=false
	var p:Dictionary=m.attack.get("program",{}) if m.phase=="dash" else rt.Program.selected(w,s,a)
	var lunge:bool=active and m.phase=="dash" and p.get("carrier")=="body_contact"
	var shift:=Vector2.ZERO
	if lunge:
		var h:=Motor.unpack3(m.air_heading)
		var cap:float=Motor.actor_speed(w,a,float(rt.SKILLS.get(p.base,rt.SKILLS.TACKLE).speed_multiplier))*rt.slow(s,m)*rt.speed_boost(s,m)
		var desired:=Vector2(h.x,h.y)*minf(cap,Motor.COMBAT_MAX_PX)
		var v:=Motor.accelerate(a,Motor.unpack(m.velocity),desired)
		m.velocity=Motor.pack(v); shift=v*Motor.DT
	elif active and m.phase=="ready" and p.get("carrier") in ["body_contact","part_contact"]:
		var delta:Vector3=rt.Cognition.perceived_point(w,a,b)-old
		var flat:=Vector2(delta.x,delta.y)
		if flat.length()>maxf(w.SpatialMotion.volume(a).x+w.SpatialMotion.volume(b).x,w.SpatialMotion.volume(a).y+w.SpatialMotion.volume(b).y)+8:
			shift=flat.normalized()*Motor.actor_speed(w,a,2.0)*Motor.DT
	# Apply gravity even while stunned, winding up or releasing a move.
	Motor.Jump.step(w,a,shift,b if lunge else {})
	var at:=Motor.point3(w,a)
	m.air_velocity=Motor.pack3(((at-old)/Motor.DT).limit_length(Motor.COMBAT_MAX_PX))
	rt.Cognition.travelled(m,old.distance_to(at),at)
	if not active:
		if not m.attack.is_empty(): rt.resolve(w,s,a,b,m,"interrupted")
		elif m.phase=="windup": m.phase="recovery"; m.age=0
		if m.stun>0: m.stun=int(m.stun)-1
		return
	if lunge:
		rt.Cognition.probe(w,s,a,b,m,old,at)
		if rt.contact_now(w,s,a,b): rt.resolve(w,s,a,b,m,"missed" if rt.SpaceSkill.phased(w,b) else "contact")
		elif m.age>=rt.SKILLS.get(p.base,rt.SKILLS.TACKLE).dash: rt.resolve(w,s,a,b,m,"missed")
		return
	if m.phase=="evade":
		if not Motor.Jump.active(a): m.phase="ready"; m.age=0
		return
	if m.phase=="windup":
		if p.is_empty(): m.phase="ready"; m.age=0; m.erase("intent_program"); return
		if m.age>=rt.SKILLS.get(p.base,rt.SKILLS.TACKLE).windup:
			if rt.Cognition.visible(w,a,b): aim(w,a,b,m)
			rt.launch(w,s,a,m)
		return
	if m.phase=="dash":
		if rt.Program.melee(p.base):
			# A limb is bound to the moving body, never left hanging at the
			# original takeoff location. Detached carriers keep launch origin.
			m.attack.origin=Motor.pack3(at)
			if rt.Combo.count(p.base)>0: rt.step_combo(w,s,a,b,m)
			else: rt.EntityRuntime.step(w,s,a,b,m,true)
		elif rt.Program.ranged(p.base): rt.EntityRuntime.step(w,s,a,b,m,true)
		elif rt.Program.boost(p.base):
			if m.age>=12:rt.resolve(w,s,a,b,m,"boost")
		else: rt.resolve(w,s,a,b,m,"interrupted")
		return
	if m.phase=="recovery":
		if m.age>=rt.SKILLS.TACKLE.recovery: m.phase="ready"; m.age=0
		return
	if rt.Command.decision(w,s,a,b,m,"attack")=="attack": rt.air_arm(w,s,a,b,m)
