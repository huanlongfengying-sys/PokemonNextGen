extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## One physical tether per duel. Inspired by CDDA's grab/break prerequisites
## and Showdown's partiallytrapped flag; independently implemented geometry.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Dynamics=preload("res://runtime/ecology/ecology_body_dynamics.gd")
const DURATION=90
const MOVES=["BIND","WRAP"]
static func holding(s:Dictionary,uid:String)->bool:
	return s.rt.get("grip",{}).get("holder")==uid
static func caught(s:Dictionary,uid:String)->bool:
	return s.rt.get("grip",{}).get("victim")==uid
static func attach(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,proof:Dictionary)->Dictionary:
	if s.rt.has("grip") or not MOVES.has(m.attack.program.base) or not Stamina.valid_cost(m.attack,m.attack.program.base): return {}
	var p:Dictionary={"holder":a.uid,"victim":b.uid,"attack":int(m.attack.id),"tick":int(s.rt.ticks),"until":int(s.rt.ticks)+DURATION,"range":snappedf(Motor.point(a).distance_to(Motor.point(b))+4.0,0.000001),"source":proof.source.duplicate(),"target":proof.target.duplicate(),"move":m.attack.program.base}
	if s.get("airborne_combat",false):
		p.source_z=proof.source_z; p.target_z=proof.target_z
		p.range=snappedf(Motor.point3(w,a).distance_to(Motor.point3(w,b))+4.0,0.000001)
		s.rt.motors[b.uid].air_velocity=[0.0,0.0,0.0]
	s.rt.grip=p.duplicate(true)
	s.rt.motors[b.uid].erase("grip_escape_until")
	s.rt.motors[b.uid].velocity=[0.0,0.0]
	return p
static func valid(p:Variant,tick:int,ids:Array)->bool:
	if not p is Dictionary or p.size() not in [9,11] or p.get("holder") not in ids or p.get("victim") not in ids or p.holder==p.victim or p.get("move") not in MOVES: return false
	for k in ["attack","tick","until"]:
		if not Stamina.integer(p.get(k)) or p[k]<1: return false
	if p.tick>tick or p.until!=p.tick+DURATION or p.attack>6 or not Motor.valid_pair(p.get("source"),Coordinates.MAX_COORD) or not Motor.valid_pair(p.get("target"),Coordinates.MAX_COORD): return false
	var a:=Motor.unpack(p.source); var b:=Motor.unpack(p.target); var distance:=a.distance_to(b)
	if p.size()==11:
		if p.move!="BIND" or not height_valid(p.get("source_z")) or not height_valid(p.get("target_z")): return false
		distance=Vector3(a.x,a.y,float(p.source_z)).distance_to(Vector3(b.x,b.y,float(p.target_z)))
	elif p.has("source_z") or p.has("target_z"): return false
	return (p.get("range") is int or p.get("range") is float) and is_finite(float(p.range)) and absf(float(p.range)-distance-4.0)<0.002 and p.range<=128
static func height_valid(z:Variant)->bool:
	return (z is float or z is int) and is_finite(float(z)) and z>=0.0 and z<=244.0
static func update(w,s:Dictionary)->void:
	if not s.rt.has("grip"): return
	var g:Dictionary=s.rt.grip
	var a:Dictionary=w.animals[g.holder]; var b:Dictionary=w.animals[g.victim]
	var reason:=""
	if int(s.rt.ticks)>=int(g.until): reason="expired"
	elif not a.alive or not b.alive or a.hp<=0 or b.hp<=0 or s.rt.motors[a.uid].stun>0: reason="interrupted"
	elif not Dynamics.within_span(Motor.point3(w,a),Motor.point3(w,b),float(g.range)): reason="separated"
	elif not (w.Caves.combat_visible(w,a,b) if s.has("cave") else w.Habitat.sight_clear(w,Motor.point3(w,a),Motor.point3(w,b))): reason="blocked"
	if reason!="":
		var receipt:Dictionary={"session":s.id,"attack":g.attack,"holder":g.holder,"tick":s.rt.ticks,"reason":reason,"source":Motor.pack(Motor.point(a)),"target":Motor.pack(Motor.point(b))}
		if s.get("airborne_combat",false):
			receipt.source_z=Motor.point3(w,a).z; receipt.target_z=Motor.point3(w,b).z
		w.event("grip_released",g.victim,receipt)
		s.rt.erase("grip")
static func escape_direction(w,s:Dictionary,a:Dictionary,b:Dictionary)->Vector2:
	var g:Dictionary=s.rt.get("grip",{})
	if g.get("victim")!=a.uid: return Vector2.ZERO
	var m:Dictionary=s.rt.motors[a.uid]
	if int(s.rt.ticks)-int(g.tick)>=12 and int(m.get("grip_escape_until",0))<=int(s.rt.ticks) and Stamina.available(a,"EVADE"):
		# Compare actual attack/speed and holder strength, not random escape.
		var own:float=w.Realtime.effective_stat(w,a,"ATTACK")+w.Realtime.effective_stat(w,a,"SPEED")
		var resistance:float=w.Realtime.effective_stat(w,b,"ATTACK")*1.5
		var payment:=Stamina.spend(a,"EVADE")
		if not payment.is_empty():
			var duration:=30 if Dynamics.force_sufficient(own,resistance) else 12
			m.grip_escape_until=int(s.rt.ticks)+duration
			var receipt:Dictionary={"session":s.id,"attack":g.attack,"holder":b.uid,"tick":s.rt.ticks,"until":m.grip_escape_until,"force":own,"resistance":resistance}; receipt.merge(payment)
			w.event("grip_escape",a.uid,receipt)
	return (Motor.point(a)-Motor.point(b)).normalized()
static func escape_direction3(w,s:Dictionary,a:Dictionary,b:Dictionary)->Vector3:
	escape_direction(w,s,a,b) # Same paid escape authority.
	return (Motor.point3(w,a)-Motor.point3(w,b)).normalized()
static func factor(s:Dictionary,uid:String)->float:
	if not caught(s,uid): return 1.0
	return 0.85 if int(s.rt.motors[uid].get("grip_escape_until",0))>int(s.rt.ticks) else 0.0
static func valid_active(duels:Dictionary,events:Array)->bool:
	for id in duels:
		var s:Dictionary=duels[id]
		if s.phase!="realtime": continue
		var expected:Dictionary={}; var escapes:Dictionary={}
		for e in events:
			var d:Dictionary=e.data
			if d.get("session")!=id: continue
			if e.kind=="battle_action" and d.get("rt",{}).has("grip"): expected=d.rt.grip
			elif e.kind=="grip_released" and not expected.is_empty() and d.attack==expected.attack: expected={}
			elif e.kind=="grip_escape": escapes[e.uid]=d
		if s.rt.get("grip",{})!=expected: return false
		for uid in s.ids:
			var until:int=int(s.rt.motors[uid].get("grip_escape_until",0))
			if until>int(s.rt.ticks) and int(escapes.get(uid,{}).get("until",0))!=until: return false
	return true
static func valid_event(e:Dictionary,actors:Dictionary)->bool:
	var d:Dictionary=e.data
	if not actors.has(e.uid) or not actors.has(d.get("holder")) or d.holder==e.uid or not d.get("session") is String or not d.session.begins_with("spar:"): return false
	for k in ["attack","tick"]:
		if not Stamina.integer(d.get(k)) or d[k]<1: return false
	if d.attack>6 or d.tick>1500: return false
	if e.kind=="grip_released":
		return d.get("reason") in ["expired","interrupted","separated","blocked"] and Motor.valid_pair(d.get("source"),Coordinates.MAX_COORD) and Motor.valid_pair(d.get("target"),Coordinates.MAX_COORD) and (not d.has("source_z") and not d.has("target_z") or height_valid(d.get("source_z")) and height_valid(d.get("target_z")))
	if not Stamina.valid_cost(d,"EVADE") or not Stamina.integer(d.get("until")) or not (d.get("force") is int or d.get("force") is float) or not (d.get("resistance") is int or d.get("resistance") is float): return false
	return is_finite(float(d.force)) and is_finite(float(d.resistance)) and d.force>0 and d.resistance>0 and d.until==d.tick+(30 if d.force>=d.resistance else 12)
