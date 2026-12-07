extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## Budgeted physical guard shell. Uses the native paid payload and existing
## swept hitbox collision, not a new HP/SP pool or unconditional invulnerability.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const Ops=preload("res://runtime/ecology/ecology_skill_operations.gd")
static func grant(p:Dictionary,c:Dictionary,row:Dictionary,cost:int,tick:int,attack:int)->Dictionary:
	var energy:int=Ops.effect_energy_share(p.mix,row.technique) if row.get("technique","")=="CAPABILITY_GUARD" else int(p.mix.get("NORMAL",0))
	var scale:=float(Delivery.share(p,c)*int(row.share)*energy)/1000000.0
	var capacity:=floori(float(cost)*scale)
	if capacity<=0: return {}
	return {"attack":attack,"index":Delivery.contact_index(p,c),"tick":tick,"until":tick+60+floori(60.0*scale),"radius":20+floori(16.0*scale),"capacity":capacity,"remaining":capacity}
static func valid_state(g:Variant)->bool:
	if not g is Dictionary or g.size()!=7: return false
	for k in ["attack","index","tick","until","radius","capacity","remaining"]:
		if not Stamina.integer(g.get(k)): return false
	return g.attack>=1 and g.attack<=6 and g.index>=0 and g.index<Delivery.MAX_CONTACTS and g.tick>=1 and g.until>=g.tick+60 and g.until<=g.tick+120 and g.radius>=20 and g.radius<=36 and g.capacity>0 and g.capacity<=1800 and g.remaining>=0 and g.remaining<=g.capacity
static func active(g:Dictionary,tick:int)->bool:
	return not g.is_empty() and int(g.remaining)>0 and int(g.until)>tick
static func expire(s:Dictionary,m:Dictionary)->void:
	if m.has("guard_field") and not active(m.guard_field,int(s.rt.ticks)): m.erase("guard_field")
static func same(a:Dictionary,b:Dictionary)->bool:
	if a.size()!=b.size(): return false
	for k in a:
		if a[k]!=b.get(k): return false
	return true
static func intercept(w,a:Dictionary,m:Dictionary,proof:Dictionary,blocker:float,material:Dictionary,bi:int=0,spent:int=0)->bool:
	var id:String=w.duel_of(a.uid)
	if not w.duels.has(id): return false
	var s:Dictionary=w.duels[id]
	var parent:Dictionary=s.rt.motors[a.uid].attack
	if parent.is_empty() or parent.id!=m.attack.id: return false
	var p:Dictionary=parent.program
	var share:=Delivery.proof_remaining(p,bi,proof,spent); var amount:=floori(float(parent.stamina_cost)*share/100.0)
	if amount<=0: return false
	var air:bool=proof.from.size()==3
	var f:Variant=Motor.unpack3(proof.from) if air else Motor.unpack(proof.from)
	var t:Variant=Motor.unpack3(proof.to) if air else Motor.unpack(proof.to)
	var maximum:=blocker if blocker>=0 else 2.0
	if not material.is_empty():
		var length:float=f.distance_to(t)
		maximum=minf(maximum,f.distance_to(Motor.unpack(material.at))/length if length>0.00001 else 0.0)
	var chosen:Dictionary={}; var best:=maximum
	var ids:Array=s.ids.duplicate(); ids.sort()
	for uid in ids:
		if not w.Realtime.Group.opposing(s,a.uid,uid): continue
		var defender:Dictionary=w.animals[uid]
		var g:Dictionary=s.rt.motors[uid].get("guard_field",{})
		if not defender.alive or defender.hp<=0 or not active(g,int(s.rt.ticks)) or int(g.remaining)<amount: continue
		var center:Variant=Motor.point3(w,defender) if air else Motor.point(defender)
		var reach:float=float(g.radius)+float(w.Realtime.Carrier.spec(proof.shape).width)
		var fraction:float=w.Realtime.AirSkill.fraction(f,t,center,Vector3.ONE*reach) if air else w.Realtime.Carrier.swept_box(f,t,center,Vector2.ONE*reach)
		if fraction>=0 and fraction<best:
			best=fraction
			chosen={"uid":uid,"center":Motor.pack3(center) if air else Motor.pack(center),"at":Motor.pack3(f.lerp(t,fraction)) if air else Motor.pack(f.lerp(t,fraction))}
	if chosen.is_empty(): return false
	var motor:Dictionary=s.rt.motors[chosen.uid]; var guard:Dictionary=motor.guard_field
	var receipt:Dictionary={"session":id,"source":a.uid,"attack":int(parent.id),"tick":int(s.rt.ticks),"branch":bi,"spent":spent,"energy":amount,"before":int(guard.remaining),"after":int(guard.remaining)-amount,"grant_attack":int(guard.attack),"grant_index":int(guard.index),"grant_tick":int(guard.tick),"radius":int(guard.radius),"center":chosen.center,"at":chosen.at,"sweep":proof.duplicate(true)}
	guard.remaining=receipt.after
	w.event("skill_guard_intercepted",chosen.uid,receipt)
	expire(s,motor)
	return true
static func valid_air_geometry(w,d:Dictionary,p:Dictionary)->bool:
	var c:Dictionary=d.sweep
	if not Stamina.integer(c.get("age")) or c.age<1 or c.age>Delivery.max_age(p) or c.get("shape") not in w.Realtime.Carrier.SPECS: return false
	for key in ["from","to","origin","base_heading"]:
		if not Motor.valid_triple(c.get(key),1 if key=="base_heading" else Coordinates.MAX_COORD): return false
	var heading:=Motor.unpack3(c.base_heading); var origin:=Motor.unpack3(c.origin)
	if absf(heading.length()-1)>0.001: return false
	var child:Dictionary=Delivery.children(p)[int(d.branch)]
	if c.get("branch")!=d.branch or c.get("share")!=Delivery.proof_weight(p,int(d.branch),c) or c.get("angle")!=child.angle or c.get("delay")!=p.get("delay",0): return false
	heading=heading.rotated(Vector3.BACK,deg_to_rad(Delivery.initial_angle(p,int(d.branch))))
	var code:Array=[] if c.has("resume") else Delivery.code(p,int(d.branch))
	if c.has("resume") and (not Delivery.resume_shape(c.resume,int(c.age)) or c.resume.origin.size()!=3): return false
	if c.has("vm")!=not code.is_empty(): return false
	var tr:Dictionary=c.get("trace",{})
	if not code.is_empty():
		if not w.Realtime.Carrier.VM.same_code(c.vm,code) or c.get("initial_shape")!=p.carrier: return false
		if w.Realtime.Carrier.VM.reactive(code):
			if not w.Realtime.AirSkill.trace3_valid(code,p.carrier,origin,heading,int(c.age),tr): return false
		elif c.has("trace"): return false
	elif c.has("trace") or c.get("initial_shape",c.shape)!=p.carrier: return false
	var prev:Dictionary=Delivery.resume_state(c.resume,p.carrier,int(c.age)-1) if c.has("resume") else w.Realtime.AirSkill.state3(p,int(d.branch),origin,heading,int(c.age)-1,tr)
	var current:Dictionary=Delivery.resume_state(c.resume,p.carrier,int(c.age)) if c.has("resume") else w.Realtime.AirSkill.state3(p,int(d.branch),origin,heading,int(c.age),tr)
	if current.shape!=c.shape: return false
	var f:=Motor.unpack3(c.from); var t:=Motor.unpack3(c.to); var start:Vector3=prev.point; var end:Vector3=current.point
	if f.distance_to(start)>0.003 or f.distance_to(t)+t.distance_to(end)>f.distance_to(end)+0.003: return false
	var center:=Motor.unpack3(d.center); var reach:float=float(d.radius)+float(w.Realtime.Carrier.spec(c.shape).width)
	var n:float=w.Realtime.AirSkill.fraction(f,t,center,Vector3.ONE*reach)
	return n>=0 and f.lerp(t,n).distance_to(Motor.unpack3(d.at))<0.003
static func valid_geometry(w,d:Dictionary,p:Dictionary)->bool:
	if p.get("carrier")=="compound":
		var leaf:Dictionary=w.Realtime.Program.Capability.activated_leaf(p,int(d.branch),d.sweep.get("activation",{}))
		if leaf.carrier=="part_contact": return false
		var local:=d.duplicate(false); local.branch=0
		return valid_geometry(w,local,leaf)
	var c:Variant=d.get("sweep")
	if c is Dictionary and c.get("from",[]) is Array and c.from.size()==3: return valid_air_geometry(w,d,p)
	if not c is Dictionary or not Stamina.integer(c.get("age")) or c.age<1 or c.age>Delivery.max_age(p) or c.get("shape") not in w.Realtime.Carrier.SPECS: return false
	for key in ["from","to"]:
		if not Motor.valid_pair(c.get(key),Coordinates.MAX_COORD): return false
	if not Motor.valid_triple(c.get("origin"),Coordinates.MAX_COORD) or not Motor.valid_pair(c.get("heading"),1): return false
	var heading:=Motor.unpack(c.heading)
	if absf(heading.length()-1.0)>0.001: return false
	var child:Dictionary=Delivery.children(p)[int(d.branch)]
	var code:Array=[] if c.has("resume") else Delivery.code(p,int(d.branch))
	if c.has("resume") and not Delivery.resume_shape(c.resume,int(c.age)): return false
	if c.has("vm")!=not code.is_empty(): return false
	if not code.is_empty():
		if not w.Realtime.Carrier.VM.same_code(c.vm,code) or c.get("initial_shape")!=p.carrier: return false
		if w.Realtime.Carrier.VM.reactive(code) and not w.Realtime.Carrier.valid_trace(c,int(c.age),heading): return false
	elif c.get("initial_shape",c.shape)!=p.carrier: return false
	if w.Realtime.Carrier.current_shape(c,int(c.age))!=c.shape: return false
	var f:=Motor.unpack(c.from); var t:=Motor.unpack(c.to)
	var start:Vector2=w.Realtime.Carrier.point(c,heading,int(c.age)-1)
	var end:Vector2=w.Realtime.Carrier.point(c,heading,int(c.age))
	if f.distance_to(start)>0.003 or f.distance_to(t)+t.distance_to(end)>f.distance_to(end)+0.003: return false
	var center:=Motor.unpack(d.center); var extent:=Vector2.ONE*(float(d.radius)+float(w.Realtime.Carrier.spec(c.shape).width))
	var n:float=w.Realtime.Carrier.swept_box(f,t,center,extent)
	return n>=0 and f.lerp(t,n).distance_to(Motor.unpack(d.at))<0.003
static func valid_vectors(d:Dictionary)->bool:
	var c:Variant=d.get("sweep")
	if not c is Dictionary or not c.get("from") is Array: return false
	if c.from.size()==3: return Motor.valid_triple(d.get("center"),Coordinates.MAX_COORD) and Motor.valid_triple(d.get("at"),Coordinates.MAX_COORD)
	return Motor.valid_pair(d.get("center"),Coordinates.MAX_COORD) and Motor.valid_pair(d.get("at"),Coordinates.MAX_COORD)
static func valid_history(w,duels:Dictionary,events:Array,actors:Dictionary)->bool:
	var grants:Dictionary={}; var releases:Dictionary={}; var partial:Dictionary={}; var stopped:Dictionary={}
	for e in events:
		var d:Dictionary=e.data; var id:String=d.get("session","")
		if e.kind=="rt_move_released": releases[id+":"+str(int(d.attack))]=e
		if e.kind=="battle_action":
			var r:Dictionary=d.get("rt",{})
			if r.has("payload_guard"):
				var g:Dictionary=r.payload_guard
				if not valid_state(g): return false
				grants[id+"|"+e.uid]=g.duplicate(true)
			if r.get("branch_partial",false):
				var cast:String=id+":"+str(int(r.attack))
				var c:Dictionary=w.Realtime.Program.Branch.contact(r)
				if stopped.has(cast+":"+str(int(c.branch))): return false
				var rows:Array=partial.get(cast,[])
				rows.append(w.Realtime.Program.Branch.row(d,0)); partial[cast]=rows
			elif r.get("reason")=="contact":
				if stopped.has(id+":"+str(int(r.attack))+":"+str(int(w.Realtime.Program.Branch.contact(r).get("branch",0)))): return false
		if e.kind=="skill_material_contact":
			var material_key:String=id+":"+str(int(d.attack))+":"+str(int(d.branch))
			if stopped.has(material_key): return false
			stopped[material_key]=true
		if e.kind!="skill_guard_intercepted": continue
		if not actors.has(e.uid) or not actors.has(d.get("source")) or e.uid==d.source or not id.begins_with("spar:"): return false
		for k in ["attack","tick","branch","spent","energy","before","after","grant_attack","grant_index","grant_tick","radius"]:
			if not Stamina.integer(d.get(k)): return false
		if d.attack<1 or d.attack>6 or d.branch<0 or d.branch>=Delivery.MAX_BRANCHES or d.spent<0 or d.spent>11 or d.tick<1 or d.energy<1 or d.before>d.after+d.energy or d.before-d.after!=d.energy or d.after<0 or d.before>1800 or d.radius<20 or d.radius>36 or d.grant_tick>d.tick or not valid_vectors(d): return false
		var cast:String=id+":"+str(int(d.attack)); var key:String=cast+":"+str(int(d.branch))
		if stopped.has(key): return false
		stopped[key]=true
		var prior:Dictionary=grants.get(id+"|"+e.uid,{})
		if not prior.is_empty():
			if not active(prior,int(d.tick)) or prior.attack!=d.grant_attack or prior.index!=d.grant_index or prior.tick!=d.grant_tick or prior.radius!=d.radius or prior.remaining!=d.before: return false
			prior.remaining=d.after
		elif duels.has(id): return false
		if releases.has(cast):
			var paid:Dictionary=releases[cast]; var p:Dictionary=paid.data.get("program",{})
			if paid.uid!=d.source or p.is_empty() or int(d.branch)>=Delivery.children(p).size(): return false
			if not valid_geometry(w,d,p) or int(d.tick)-int(paid.data.tick)!=int(d.sweep.age)+int(p.get("delay",0))+int(d.sweep.get("activation",{}).get("start",0)): return false
			var spent:=Delivery.spent_slots(p,int(d.branch),int(d.sweep.age),partial.get(cast,[]))
			if spent!=d.spent or d.energy!=floori(float(paid.data.stamina_cost)*Delivery.proof_remaining(p,int(d.branch),d.sweep,spent)/100.0): return false
		elif duels.has(id): return false
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var g:Dictionary=grants.get(s.id+"|"+uid,{})
			var actual:Dictionary=s.rt.motors[uid].get("guard_field",{})
			if active(g,int(s.rt.ticks)):
				if not valid_state(actual) or not same(g,actual): return false
			elif active(actual,int(s.rt.ticks)): return false
	return true
