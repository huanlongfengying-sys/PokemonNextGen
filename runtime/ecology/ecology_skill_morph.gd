extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## MINIMIZE is a temporary geometry transform, not a hereditary mutation.
## Weight, nutritional demand, meat yield and IV/EV remain unchanged.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const DURATION=30
static func factor(mix:Dictionary)->int:
	return 85-floori(float(mix.get("NORMAL",0))*0.15)
static func apply(w,s:Dictionary,a:Dictionary,m:Dictionary)->Dictionary:
	if a.has("body_shape") or a.is_egg or not a.alive or a.hp<=0 or a.has("underground") or not w.Defense.grounded(a) or not Stamina.valid_cost(m.attack,"MINIMIZE"): return {}
	var p:Dictionary={"move":"MINIMIZE","factor":factor(m.attack.program.mix),"mix":m.attack.program.mix.duplicate(),"started":w.minute,"until":w.minute+DURATION,"session":s.id,"attack":int(m.attack.id)}
	a.body_shape=p.duplicate(true)
	return p
static func valid(p:Variant,minute:int)->bool:
	if not p is Dictionary or p.size()!=7 or p.get("move")!="MINIMIZE" or not p.get("mix") is Dictionary or not p.get("session") is String or not p.session.begins_with("spar:"): return false
	for k in ["factor","started","until","attack"]:
		if not Stamina.integer(p.get(k)): return false
	if p.factor<70 or p.factor>85 or p.started<0 or p.started>minute or p.until!=p.started+DURATION or p.attack<1 or p.attack>6: return false
	var total:=0
	for t in p.mix:
		if not Stamina.integer(p.mix[t]) or p.mix[t]<5 or p.mix[t]>100 or int(p.mix[t])%5!=0: return false
		total+=int(p.mix[t])
	return total==100 and p.factor==factor(p.mix)
static func try_restore(w,a:Dictionary)->bool:
	if not a.has("body_shape") or w.minute<int(a.body_shape.until) or a.has("underground") or a.has("rt_space") or a.has("rt_walk") or a.has("rt_air") or a.attached!="": return false
	var pos:=Motor.point3(w,a)
	var probe:Dictionary=a.duplicate(false); probe.erase("body_shape")
	if not w.SpatialMotion.solid_clear(w,probe,pos,pos) or w.SpatialMotion.collision_count(w,probe,pos,true)>0: return false
	var prior:Dictionary=a.body_shape.duplicate(true); a.erase("body_shape")
	w.event("shape_reverted",a.uid,{"shape":prior,"at":Motor.pack3(pos)})
	return true
static func tick(w)->void:
	for a in w.animals.values():
		if a.has("body_shape"): try_restore(w,a)
static func valid_history(actors:Dictionary,events:Array,minute:int)->bool:
	var states:Dictionary={}; var known:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="battle_action" and d.get("rt",{}).has("morph"):
			var p:Dictionary=d.rt.morph
			if not valid(p,int(e.minute)) or p.started!=e.minute or p.session!=d.session or p.attack!=d.rt.attack or states.has(e.uid): return false
			states[e.uid]=p; known[e.uid]=true
		if e.kind=="shape_reverted":
			if not actors.has(e.uid) or not valid(d.get("shape"),int(e.minute)) or d.shape.until>e.minute or not Motor.valid_triple(d.get("at"),Coordinates.MAX_COORD): return false
			if known.has(e.uid) and states.get(e.uid,{})!=d.shape: return false
			states.erase(e.uid); known[e.uid]=true
		if e.kind in ["hit","battle_action"] and d.has("body_size"):
			var source:String=d.attacker if e.kind=="hit" else e.uid
			var target:String=e.uid if e.kind=="hit" else d.target
			var scales:Array=d.get("body_form",[100,100])
			if scales.size()!=2: return false
			if known.has(source) and scales[0]!=states.get(source,{}).get("factor",100): return false
			if known.has(target) and scales[1]!=states.get(target,{}).get("factor",100): return false
	for uid in actors:
		var a:Dictionary=actors[uid]
		if a.has("body_shape"):
			if a.is_egg or not valid(a.body_shape,minute): return false
			if known.has(uid):
				if states.get(uid,{})!=a.body_shape: return false
			elif not events.is_empty() and int(a.body_shape.started)>=int(events[0].minute): return false
		elif states.has(uid): return false
	return true
