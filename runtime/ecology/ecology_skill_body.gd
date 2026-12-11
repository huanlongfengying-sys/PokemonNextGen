extends RefCounted
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
const Registry=preload("res://runtime/ecology/ecology_skill_registry.gd")
## Adapted from CodingQuests HitboxComponent.try_register_hit and
## WeaponController's active window (MIT, pinned in NONRANGED_SOURCE_MANIFEST).
## Pure deterministic simulation, no secondary HealthComponent.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const Formation=preload("res://runtime/ecology/ecology_skill_formation.gd")
const Equipment=preload("res://runtime/ecology/ecology_player_equipment.gd")
const PARTS=Registry.PARTS
const ACTIVE=12
static func part_for(a:Dictionary,move:String)->String:
	# BIND is a holding action; birds can clasp with their feet, but
	# cannot anatomically WRAP a whole body.
	if move=="BIND" and Profiles.has_part(a,"talon"): return "talon"
	return str(PARTS.get(move,""))
static func permits(a:Dictionary,move:String)->bool:
	return Profiles.has_part(a,part_for(a,move))
static func register_hit(registered:Array,target:String)->bool:
	# Scalar port of upstream HitboxComponent.try_register_hit.
	if registered.has(target): return false
	registered.append(target)
	return true
static func tool_for(a:Dictionary,recipe:Dictionary)->String:
	# An ordinary NORMAL hand strike can transmit the equipped physical tool;
	# FIGHTING punches and non-hand techniques remain unarmed.
	if recipe.get("base")!="CAPABILITY_PART_HAND" or recipe.get("mix")!={"NORMAL":100} or recipe.size()!=3:return ""
	var equipment:Dictionary=a.get("human_equipment",{})
	var id:String=equipment.get("slots",{}).get("hand","")
	return id if Equipment.GOODS.get(id,{}).has("attack") and int(equipment.get("wear",{}).get(id,0))>0 else ""
static func tool_reach(id:String)->float:return float(Equipment.GOODS.get(id,{}).get("reach",0.0))
static func point(a:Dictionary,move:String,origin:Vector2,heading:Vector2,age:float,extension_factor:float=1.0,tool_extension:float=0.0)->Vector2:
	var part:String=part_for(a,move)
	var vol:=Body.collision_volume(a)
	var f:=clampf(float(age)/ACTIVE,0,1)
	var dir:=heading
	if part in ["wing","claw","tail","talon"]:
		dir=heading.rotated(lerpf(-0.65,0.65,f))
	var edge:=1.0/maxf(absf(dir.x)/maxf(vol.x,0.01),absf(dir.y)/maxf(vol.y,0.01))
	var extension:float=(18.0 if part=="foot" else 14.0 if part=="hand" else 10.0 if part=="wing" or part=="tail" else 6.0)*Profiles.Size.part_scale(a,part)
	if part=="hand" and preload("res://runtime/ecology/ecology_human_skill.gd").is_actor(a):extension+=clampf(float(a.get("human_weapon_reach",0.0)),0,16)
	if part=="hand":extension+=tool_extension
	return origin+dir*(edge+extension*clampf(extension_factor,0.0,1.0)*sin(f*PI))
static func reach(a:Dictionary,b:Dictionary,move:String,recipe:Dictionary={})->float:
	var part:=part_for(a,move)
	var extension:=12.0*Profiles.Size.scale(a)
	if a.get("body_shape",{}).get("parts",{}).has(part):extension=maxf(extension,18.0*Profiles.Size.part_scale(a,part))
	return Body.collision_volume(a).length()+Body.collision_volume(b).length()+extension+tool_reach(tool_for(a,recipe))
## The same VM owns instruction timing, steering and conditions. The
## local-point adapter bounds every sample to an anatomical sweep.
static func point3(a:Dictionary,move:String,origin:Vector3,heading:Vector3,age:float,extension_factor:float=1.0)->Vector3:
	var part:=part_for(a,move)
	var vol:=Body.collision_volume(a); var f:=clampf(age/ACTIVE,0,1)
	var d:=heading.rotated(Vector3.BACK,lerpf(-0.65,0.65,f)) if part in ["wing","tail","claw","talon"] else heading
	var edge:=1.0/maxf(absf(d.z)/maxf(vol.z,0.01),maxf(absf(d.x)/maxf(vol.x,0.01),absf(d.y)/maxf(vol.y,0.01)))
	var extension:float=(18.0 if part=="foot" else 14.0 if part=="hand" else 10.0 if part in ["wing","tail"] else 6.0)*Profiles.Size.part_scale(a,part)
	return origin+d*(edge+extension*clampf(extension_factor,0.0,1.0)*sin(f*PI))
static func vm_allowed(code:Array)->bool:
	# Free projectile shape and ricochet instructions require a detached
	# carrier. A limb cannot teleport or turn itself into an energy cloud.
	return not code.is_empty() and VM.Flow.operations(code).all(func(x):return x.op not in ["shape","reflect","after_bounce"])
static func actuation_allowed(a:Dictionary,recipe:Dictionary)->bool:
	var ops:=VM.Flow.operations(recipe.get("vm",[])).filter(func(x):return x.op=="actuate")
	if ops.is_empty(): return true
	return str(recipe.base).begins_with("CAPABILITY_PART_") and ops.all(func(x):return Profiles.has_part(a,x.part))
static func program_state(a:Dictionary,recipe:Dictionary,origin:Variant,heading:Variant,age:int,trace:Dictionary={},tool_override:Variant=null)->Dictionary:
	var move:String=recipe.base
	var part:=part_for(a,move)
	var extension_px:=tool_reach(tool_for(a,recipe) if tool_override==null else str(tool_override))
	var local_point:=func(h,phase,extension,active):
		var selected:String=move if active==part else "CAPABILITY_PART_"+str(active).to_upper()
		return point3(a,selected,origin,h,phase,extension) if origin is Vector3 else point(a,selected,origin,h,phase,extension,extension_px)
	var code:=Delivery.code(recipe,0)
	if code.is_empty():
		var release:=Formation.release_tick(recipe)
		var at:Variant=local_point.call(heading,float(age if release==0 else mini(age,release)),1.0,part)
		if release>0 and age>release:at+=heading*float(age-release)*float(Carrier.SPECS.ball.speed)*Motor.DT
		return {"point":at,"heading":heading,"speed":1.0,"anchored":release>0 and age<=release,"travel":0.0,"registers":{},"part":part,"extension":1.0,"contact_enabled":release==0 or age>release}
	return VM.sample_spatial(code,"line",origin,heading,age,trace,1.0,false,local_point,part,{},0,{},null,Formation.release_tick(recipe))
static func valid_trace(trace:Variant,age:int,spatial:bool,code:Array=[])->bool:
	if not trace is Dictionary or trace.size()!=2+(1 if trace.has("sensors") else 0)+(1 if trace.has("locks") else 0) or not trace.get("targets") is Array or trace.targets.size()!=age or not trace.get("bounces") is Array or not trace.bounces.is_empty(): return false
	if trace.has("locks") and (not trace.locks is Array or trace.locks.size()!=age or not trace.locks.all(func(uid):return uid is String and not uid.is_empty())):return false
	return VM.sensors_valid(code,trace,age) and trace.targets.all(func(x):return Motor.valid_triple(x,Coordinates.MAX_COORD) if spatial else Motor.valid_pair(x,Coordinates.MAX_COORD))
static func record_trace(w,a:Dictionary,b:Dictionary,attack:Dictionary,target:Variant,age:int)->Dictionary:
	var code:=Delivery.code(attack.program,0)
	if not VM.reactive(code): return {}
	if not attack.has("body_trace"):
		attack.body_trace={"targets":[],"bounces":[]}
		if w.duels.get(w.duel_of(a.uid),{}).get("group",false):attack.body_trace.locks=[]
	var tr:Dictionary=attack.body_trace
	if tr.targets.size()==age-1:
		tr.targets.append(Motor.pack3(target) if target is Vector3 else Motor.pack(target))
		if tr.has("locks"):tr.locks.append(b.uid)
		VM.record_sensors(w,a,b,code,tr)
	return tr
static func can_reach(a:Dictionary,b:Dictionary,move:String,recipe:Dictionary={},w=null)->bool:
	var origin:=Motor.point(a); var target:=Motor.point(b)
	var heading:Vector2=(target-origin).normalized()
	if heading.length_squared()<0.01 or origin.distance_to(target)>reach(a,b,move,recipe)+maxf(0.0,Formation.radius(recipe)-4.0)+(60-Formation.release_tick(recipe))*3.0*(1.0 if Formation.release_tick(recipe)>0 else 0.0): return false
	# Predict only the target's current location, never its future movement.
	# A local part sweep must not arm repeatedly outside its real reach.
	var p:=recipe if not recipe.is_empty() else {"base":move}
	var trace:Dictionary={"targets":[],"bounces":[]}
	if VM.reactive(p.get("vm",[])):
		for i in range(Formation.life(p)):
			trace.targets.append(Motor.pack(target))
			if w!=null: VM.record_sensors(w,a,b,p.get("vm",[]),trace)
	var previous:Vector2=program_state(a,p,origin,heading,0,trace).point
	for age in range(1,Formation.life(p)+1):
		var state:=program_state(a,p,origin,heading,age,trace)
		var next:Vector2=state.point
		if state.get("contact_enabled",true) and Carrier.fraction(b,state.get("sweep_from",previous),next,target,Formation.shape(p))>=0: return true
		previous=next
	# A future live predicate can activate a currently dormant stroke.
	# Admit only within the original measured anatomy, not remote hits.
	if not VM.live_keys(p.get("vm",[])).is_empty(): return can_reach(a,b,move)
	return false
static func body_descriptor(a:Dictionary)->Dictionary:
	var d:Dictionary={"species_id":str(a.get("battle_transform",{}).get("species",a.species_id)),"size_value":Profiles.Size.percentile(a),"is_egg":false}
	if a.has("body_shape"):
		d.body_shape={"factor":a.body_shape.factor}
		if a.body_shape.has("axes"):d.body_shape.axes=a.body_shape.axes.duplicate()
		if a.body_shape.has("parts"):d.body_shape.parts=a.body_shape.parts.duplicate(true)
	return d
static func valid_descriptor(a:Variant,move:String)->bool:
	if not a is Dictionary or a.size()!=3+(1 if a.has("body_shape") else 0) or not Profiles.supports_species(a.get("species_id","")) or a.get("is_egg")!=false or not a.has("size_value") or not Profiles.Size.valid(a):return false
	if a.has("body_shape"):
		var morph=preload("res://runtime/ecology/ecology_skill_morph.gd")
		if not a.body_shape is Dictionary or not a.body_shape.has("factor") or not morph.valid_witness(morph.witness(a.body_shape)) or a.body_shape!=morph.descriptor(morph.witness(a.body_shape)):return false
	return permits(a,move)
static func sweep(w,a:Dictionary,b:Dictionary,m:Dictionary)->Dictionary:
	var move:String=m.attack.program.base
	var origin:=Motor.point(a); var heading:=Motor.unpack(m.heading)
	var age:=clampi(int(m.age),1,Formation.life(m.attack.program))
	var trace:=record_trace(w,a,b,m.attack,Motor.point(b),age) if m.attack.program.has("vm") else {}
	var from:Vector2=program_state(a,m.attack.program,origin,heading,age-1,trace).point
	var current:=program_state(a,m.attack.program,origin,heading,age,trace)
	from=current.get("sweep_from",from)
	if current.part!=part_for(a,move): a.activity="bite" if current.part in ["mouth","beak"] else "slash"
	var to:Vector2=current.point
	var shape:=Formation.shape(m.attack.program)
	var world_owned:=Formation.world(m.attack.program)
	var first_due:bool=not world_owned or age==int(m.attack.program.delivery.start) and m.attack.branch_rows.is_empty()
	var t:=Carrier.live_fraction(w,b,from,to,Motor.point(b),shape) if first_due and current.get("contact_enabled",true) and not w.Realtime.SpaceSkill.phased(w,b) else -1.0
	var end:=from.lerp(to,t) if t>=0 else to
	var proof:Dictionary={"part":current.part,"age":age,"heading":Motor.pack(heading),"from":Motor.pack(from),"to":Motor.pack(end)}
	var tool:=tool_for(a,m.attack.program)
	if tool!="":proof.tool=tool
	if not trace.is_empty(): proof.trace=trace.duplicate(true)
	if world_owned:proof.merge({"branch":0,"share":100,"life_slot":0,"long_field":true})
	if (not a.has("underground") and not w.Habitat.sight_clear(w,Vector3(origin.x,origin.y,8),Vector3(end.x,end.y,8))) or Carrier.first_blocker(w,a,b,from,end,shape)>=0 or Carrier.first_blocker(w,a,b,origin,end,shape)>=0: return {"reason":"blocked","proof":proof}
	if t>=0 and current.get("contact_enabled",true): return {"reason":"contact","proof":proof}
	return {"reason":"missed" if age>=Formation.life(m.attack.program) else "","proof":proof}
static func valid_contact(a:Dictionary,b:Dictionary,move:String,origin:Vector2,target:Vector2,p:Variant,recipe:Dictionary={})->bool:
	if not PARTS.has(move) or not permits(a,move) or not p is Dictionary or p.size()!=5+(1 if p.has("trace") else 0)+(1 if p.has("tool") else 0)+(4 if Formation.world(recipe) else 0): return false
	if p.has("tool") and (not p.tool is String or not Equipment.GOODS.get(p.tool,{}).has("attack") or move!="CAPABILITY_PART_HAND" or recipe.get("mix")!={"NORMAL":100} or recipe.size()!=3):return false
	if Formation.world(recipe) and (p.get("branch")!=0 or p.get("share")!=100 or p.get("life_slot")!=0 or not Delivery.valid_contact(recipe,p)):return false
	if not Motor.valid_pair(p.get("heading"),1) or not Motor.valid_pair(p.get("from"),Coordinates.MAX_COORD) or not Motor.valid_pair(p.get("to"),Coordinates.MAX_COORD): return false
	if not (p.get("age") is int or p.get("age") is float) or not is_finite(float(p.age)) or p.age<1 or p.age>Formation.life(recipe) or p.age!=int(p.age): return false
	var h:=Motor.unpack(p.heading)
	if absf(h.length()-1.0)>0.001: return false
	var program:=recipe if not recipe.is_empty() else {"base":move}
	if not actuation_allowed(a,program): return false
	var trace:Dictionary=p.get("trace",{})
	if p.has("trace")!=VM.reactive(program.get("vm",[])): return false
	if p.has("trace") and (not valid_trace(trace,int(p.age),false,program.get("vm",[])) or Motor.unpack(trace.targets.back()).distance_to(target)>0.002): return false
	var from:Vector2=program_state(a,program,origin,h,int(p.age)-1,trace,p.get("tool","")).point
	var current:=program_state(a,program,origin,h,int(p.age),trace,p.get("tool",""))
	from=current.get("sweep_from",from)
	if p.get("part")!=current.part: return false
	if not current.get("contact_enabled",true): return false
	var to:Vector2=current.point
	var t:=Carrier.fraction(b,from,to,target,Formation.shape(program))
	return t>=0 and from.distance_to(Motor.unpack(p.from))<0.002 and from.lerp(to,t).distance_to(Motor.unpack(p.to))<0.002
