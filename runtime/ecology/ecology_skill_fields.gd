extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
## A detached field keeps the original paid attack and its branch receipts.
## The actor motor is temporarily bound only while the common resolver runs.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Air=preload("res://runtime/ecology/ecology_skill_air.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Compound=preload("res://runtime/ecology/ecology_skill_compound.gd")
# A fused source can leave its caster only when the actual continuation
# is stationary through every remaining scheduled pulse. Never use the
# original pre-collision recipe center as a replacement for its seed.
static func stable_fusion(attack:Dictionary,age:int)->bool:
	var p:Dictionary=attack.program
	for key in attack.get("fusion_seeds",{}):
		var bi:=int(key)
		if int(attack.get("spent_children",0))&(1<<bi): continue
		var seed:Dictionary=attack.fusion_seeds[key]
		if not Delivery.policy(p,bi).get("detach",false) or not Delivery.fusion_seed_valid(seed,age,true) or Delivery.VM.reactive(seed.vm) or int(seed.age)>=age: return false
		var st:=Delivery.resume_state(seed,p.carrier,age-1)
		if not st.anchored: return false
		for now in range(age,mini(Delivery.branch_limit(p,bi),int(seed.age)+Delivery.VM.MAX_TICKS)+1):
			var next:=Delivery.resume_state(seed,p.carrier,now)
			if not next.anchored or next.shape!=st.shape or next.point.distance_to(st.point)>0.001: return false
	return true
static func detach(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->bool:
	if m.attack.is_empty() or not Delivery.detachable(m.attack.get("program",{})) or (m.attack.has("chain") and not Delivery.world_field(m.attack.program)) or m.attack.has("detached"): return false
	var age:=int(m.age)-int(m.attack.program.get("delay",0))
	if age!=Delivery.detach_age(m.attack.program) or int(m.attack.get("spent_children",0))&Delivery.short_mask(m.attack.program)!=Delivery.short_mask(m.attack.program): return false
	if not m.attack.get("fusion_seeds",{}).is_empty():
		if Delivery.world_field(m.attack.program) or not stable_fusion(m.attack,age): return false
	if Delivery.world_field(m.attack.program): return w.WorldFields.promote(w,s,a,b,m)
	if not s.rt.has("fields"): s.rt.fields={}
	var id:=str(int(m.attack.id))
	if s.rt.fields.has(id): return false
	m.attack.detached=true
	s.rt.fields[id]={"owner":a.uid,"target":b.uid,"attack":m.attack,"heading":m.heading.duplicate()}
	var receipt:Dictionary={"session":s.id,"attack":int(m.attack.id),"tick":int(s.rt.ticks),"origin":m.attack.origin.duplicate(),"heading":m.heading.duplicate(),"target":b.uid}
	if s.get("airborne_combat",false):
		s.rt.fields[id].air_heading=m.air_heading.duplicate(); receipt.air_heading=m.air_heading.duplicate()
	w.event("skill_field_detached",a.uid,receipt)
	m.attack={}; m.phase="recovery"; m.age=0; m.velocity=[0.0,0.0]
	a.activity="rest"
	return true
static func step(w,s:Dictionary,closing:bool=false)->void:
	if not s.rt.has("fields"): return
	var ids:Array=s.rt.fields.keys(); ids.sort_custom(func(a,b):return int(a)<int(b))
	for key in ids:
		var runner_key:String=s.id+":"+key
		var active:bool=w.Realtime.Program.Framework.step_field(w,runner_key,func():return step_one(w,s,key,closing))
		if not active and s.rt.fields.has(key):
			push_error("GAS field lifecycle stopped before native settlement")
	if s.rt.fields.is_empty(): s.rt.erase("fields")
static func step_one(w,s:Dictionary,key:String,closing:bool)->bool:
	var field:Dictionary=s.rt.fields[key]
	var a:Dictionary=w.animals[field.owner]; var b:Dictionary=w.animals[field.target]
	var age:=int(s.rt.ticks)-int(field.attack.start)
	if not closing and age<=Delivery.detach_age(field.attack.program)+int(field.attack.program.get("delay",0)): return true
	var m:Dictionary=s.rt.motors[a.uid]
	var old:Dictionary={}
	for k in ["attack","phase","age","heading","velocity"]: old[k]=m[k]
	if field.has("air_heading"):
		old.air_heading=m.air_heading; old.air_velocity=m.air_velocity
		m.air_heading=field.air_heading
	var activity:String=a.activity
	m.attack=field.attack; m.phase="dash"; m.age=age; m.heading=field.heading
	if closing or s.rt.ending!="" or a.hp<=0 or not a.alive:
		w.Realtime.Program.Branch.finish(w,s,a,b,m,"interrupted")
	else:
		w.Realtime.EntityRuntime.step_native(w,s,a,b,m,field.has("air_heading"),false)
	if m.attack.is_empty(): s.rt.fields.erase(key)
	for k in old: m[k]=old[k]
	a.activity=activity
	return s.rt.fields.has(key)
static func valid(w,s:Dictionary,actors:Dictionary,used:Dictionary)->int:
	var fields:Variant=s.rt.get("fields",{})
	if not fields is Dictionary or fields.size()>(w.Realtime.MAX_RECORD_ATTACKS if w.Realtime.open_fight(s) else w.Realtime.MAX_LAUNCHES): return -1
	for key in fields:
		var f:Variant=fields[key]
		if not f is Dictionary or f.size()!=(5 if s.get("airborne_combat",false) else 4) or f.get("owner") not in s.ids or f.get("target") not in s.ids or not w.Realtime.Group.opposing(s,f.owner,f.target) or not Motor.valid_pair(f.get("heading"),1): return -1
		if absf(Motor.unpack(f.heading).length()-1.0)>0.001: return -1
		var air:bool=s.get("airborne_combat",false)
		if f.has("air_heading")!=air or (air and not valid_air_heading(f.air_heading)): return -1
		var p:Variant=f.get("attack")
		if not p is Dictionary or not Stamina.integer(p.get("id")) or p.id<1 or p.id>s.rt.launched or str(int(p.id))!=key or used.has(p.id) or p.get("detached")!=true or p.has("chain") or not Stamina.integer(p.get("start")): return -1
		var recipe:Variant=p.get("program")
		if not recipe is Dictionary or not w.Realtime.Program.valid_program(recipe) or not Delivery.detachable(recipe) or not w.Realtime.Program.composite_venue_permits(s,recipe) or not Stamina.valid_cost(p,recipe.base): return -1
		var age:=int(s.rt.ticks)-int(p.start)
		if age<Delivery.detach_age(recipe)+int(recipe.get("delay",0)) or age>Delivery.max_age(recipe)+int(recipe.get("delay",0)) or not Motor.valid_triple(p.get("origin"),Coordinates.MAX_COORD) or (not air and absf(float(p.origin[2]))>0.001) or (air and (p.origin[2]<0 or p.origin[2]>244)) or not (Compound.valid_pending(p,age,air,f.air_heading if air else f.heading) if recipe.carrier=="compound" else Air.valid_pending(p,age,s,f.owner) if air else Carrier.valid_pending(p,age,s,f.owner)): return -1
		if not p.get("fusion_seeds",{}).is_empty() and (Delivery.world_field(recipe) or not stable_fusion(p,Delivery.detach_age(recipe))): return -1
		if not w.Realtime.Program.Branch.valid_rows(recipe,p.get("branch_rows"),int(p.get("spent_children",0))): return -1
		var a:Dictionary=actors[f.owner]
		if recipe.base==w.Realtime.Program.Capability.ID and not w.Realtime.Program.knows(w,a,recipe): return -1
		if not w.Realtime.Program.research_intent(a,w.Realtime.Program.recipe_key(recipe)) or not w.Realtime.Program.composite_intent(w,s,a,recipe): return -1
		used[p.id]=true
	return fields.size()
static func valid_air_heading(v:Variant)->bool:
	return Motor.valid_triple(v,1) and absf(Motor.unpack3(v).length()-1.0)<0.001
static func valid_history(duels:Dictionary,events:Array)->bool:
	var paid:Dictionary={}; var detached:Dictionary={}; var closed:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="rt_move_released" and Delivery.detachable(d.get("program",{})):
			var k:=str(d.session)+":"+str(int(d.attack))
			if not Motor.valid_triple(d.get("field_origin"),Coordinates.MAX_COORD) or not Motor.valid_pair(d.get("field_heading"),1): return false
			if d.has("field_air_heading") and not valid_air_heading(d.field_air_heading): return false
			paid[k]=e
		if e.kind=="skill_field_detached":
			if not d.get("session") is String or not Stamina.integer(d.get("attack")) or not Stamina.integer(d.get("tick")) or not Motor.valid_triple(d.get("origin"),Coordinates.MAX_COORD) or not Motor.valid_pair(d.get("heading"),1) or not d.get("target") is String: return false
			var k:String=d.session+":"+str(int(d.attack))
			if detached.has(k) or closed.has(k) or (d.has("air_heading") and not valid_air_heading(d.air_heading)): return false
			if paid.has(k):
				var release:Dictionary=paid[k]
				if release.uid!=e.uid or d.origin!=release.data.field_origin or d.heading!=release.data.field_heading or d.get("air_heading",[])!=release.data.get("field_air_heading",[]) or int(d.tick)-int(release.data.tick)!=Delivery.detach_age(release.data.program)+int(release.data.program.get("delay",0)): return false
			detached[k]=e
		if e.kind not in ["battle_action","hit"] or not d.get("rt") is Dictionary: continue
		var rt:Dictionary=d.rt
		var k:=str(d.get("session",""))+":"+str(int(rt.get("attack",0)))
		if rt.has("detached"):
			if rt.detached!=true or not Delivery.detachable(d.get("program",{})): return false
			if detached.has(k):
				var entry:Dictionary=detached[k]
				var uid:String=d.get("attacker",e.uid)
				if entry.uid!=uid or int(rt.tick)<int(entry.data.tick) or Motor.unpack(rt.source).distance_to(Vector2(float(entry.data.origin[0]),float(entry.data.origin[1])))>0.002 or (entry.data.has("air_heading") and absf(float(rt.get("source_z",-1000))-float(entry.data.origin[2]))>0.002): return false
			elif paid.has(k): return false
		elif detached.has(k): return false
		if e.kind=="battle_action" and not rt.get("branch_partial",false): closed[k]=true
	for s in duels.values():
		if s.phase!="realtime": continue
		for f in s.rt.get("fields",{}).values():
			var k:String=s.id+":"+str(int(f.attack.id))
			if not paid.has(k) or not detached.has(k) or closed.has(k) or detached[k].uid!=f.owner or detached[k].data.target!=f.target or detached[k].data.origin!=f.attack.origin or detached[k].data.heading!=f.heading or detached[k].data.get("air_heading",[])!=f.get("air_heading",[]): return false
			var original:Dictionary=paid[k].data
			if f.attack.start!=original.tick or JSON.stringify(f.attack.program,"",true)!=JSON.stringify(original.program,"",true): return false
			for field in ["resource","stamina_before","stamina_after","stamina_cost","cooldown_ticks"]:
				if f.attack.get(field)!=original.get(field): return false
		for k in detached:
			if detached[k].data.session!=s.id or closed.has(k): continue
			if not s.rt.get("fields",{}).has(str(int(detached[k].data.attack))): return false
	return true

