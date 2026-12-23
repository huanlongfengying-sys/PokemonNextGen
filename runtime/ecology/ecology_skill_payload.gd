extends RefCounted
## Composable effects use the original paid carrier, native HP, status
## immunities and slowing motor. Shares are subdivisions, not new energy.
const Capability=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
const Part=preload("res://runtime/ecology/ecology_skill_body.gd")
const Air=preload("res://runtime/ecology/ecology_skill_air.gd")
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
const Chemistry=preload("res://runtime/ecology/ecology_skill_chemistry.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Guard=preload("res://runtime/ecology/ecology_skill_guard_field.gd")
const Delivery=preload("res://runtime/ecology/ecology_skill_delivery.gd")
const Status=preload("res://runtime/ecology/ecology_skill_status.gd")
const Recovery=preload("res://runtime/ecology/ecology_skill_recovery.gd")
const Boost=preload("res://runtime/ecology/ecology_skill_boost.gd")
const Operations=preload("res://runtime/ecology/ecology_skill_operations.gd")
const KINDS=Operations.EFFECT_KINDS
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const TECHNIQUES=Operations.EFFECT_TECHNIQUES
static func compile(raw:Variant)->Array:
	if not raw is Array or raw.is_empty() or raw.size()>20: return []
	var rows:Array=[]; var total:=0
	for r in raw:
		if not r is Dictionary or r.get("kind") not in KINDS or not Stamina.integer(r.get("share")) or r.share<5 or r.share>100 or int(r.share)%5!=0: return []
		var row:Dictionary={"kind":r.kind,"share":int(r.share)}
		if r.kind!="damage":
			if r.size()!=3+(1 if r.has("when") else 0) or r.get("technique") not in TECHNIQUES[r.kind]: return []
			row.technique=r.technique
		elif r.size()!=2+(1 if r.has("when") else 0): return []
		if r.has("when"):
			var c:=VM.Flow.condition(r.when,0,Chemistry.Properties.LIMITS.merged(Operations.LIVE_METRICS).merged(VM.REGISTER_METRICS))
			if c.is_empty(): return []
			row.when=c
		rows.append(row); total+=int(r.share)
	if total!=100: return []
	rows.sort_custom(func(a,b):
		if a.kind!=b.kind: return KINDS.find(a.kind)<KINDS.find(b.kind)
		if a.get("technique","")!=b.get("technique",""): return a.get("technique","")<b.get("technique","")
		return JSON.stringify(a,"",true)<JSON.stringify(b,"",true))
	return rows
static func knows(w,a:Dictionary,recipe:Dictionary,rows:Array)->bool:
	var base:Dictionary=w.Realtime.Program.Capability.damage_record(recipe) if Capability.internal(recipe.base) else w.individual.catalog.get_record("moves",recipe.base)
	if int(base.get("category",2))==2 or int(base.get("base_damage",0))<=0: return false
	for row in rows:
		if row.kind=="damage": continue
		if Operations.INNATE_EFFECTS.has(row.technique):
			if not Capability.effect_permitted_profile(Capability.Energy.profile(w,a),recipe,row): return false
			continue
		if Capability.internal(row.technique):
			if not Capability.permits(a,support_recipe(recipe,row),w): return false
			continue
		if not a.moves.any(func(m):return m.id==row.technique): return false
		if row.kind=="heal" and (not Recovery.permits(a,row.technique) or not recipe.mix.has(Recovery.NATIVE[row.technique])): return false
		if row.kind=="fortify" and not recipe.mix.has(Boost.NATIVE[row.technique]): return false
		if row.kind=="guard" and not recipe.mix.has("NORMAL"): return false
		if row.kind=="status":
			var spec:=Status.spec(w,row.technique)
			if spec.is_empty() or not recipe.mix.has(spec.type): return false
	return true
## Reuse existing Showdown-derived support adapters. For a profile-authorized
## support row, its entire allocated share uses the same parent element mix.
## Legacy learned techniques still require their specific native element.
static func support_recipe(p:Dictionary,row:Dictionary)->Dictionary:
	var form:="self_heal" if row.kind=="heal" else "self_boost"
	if Capability.internal(row.technique):
		return {"base":row.technique,"carrier":form,"mix":p.mix.duplicate()}
	var native:String=Recovery.NATIVE[row.technique] if row.kind=="heal" else Boost.NATIVE[row.technique]
	return native_recipe(row,native,form)
static func support_scale(p:Dictionary,row:Dictionary,contact_share:int)->int:
	if Capability.internal(row.technique): return contact_share*int(row.share)
	var native:String=Recovery.NATIVE[row.technique] if row.kind=="heal" else Boost.NATIVE[row.technique]
	return fraction_for(p,row,contact_share,native)
static func profile_rows_valid(profile:Dictionary,p:Dictionary)->bool:
	if p.get("carrier")=="compound":
		for i in range(p.split.size()):
			if not profile_rows_valid(profile,Capability.compound_leaf(p,i)): return false
		return true
	for child in p.get("split",[{}]):
		for row in child.get("payload",p.get("payload",[])):
			if Capability.internal(str(row.get("technique",""))) and not Capability.permits_profile(profile,support_recipe(p,row)): return false
			if Operations.INNATE_EFFECTS.has(row.get("technique","")) and not Capability.effect_permitted_profile(profile,p,row): return false
	return true
static func rows_for(p:Dictionary,branch:int)->Array:
	var children:Array=p.get("split",[])
	return children[branch].get("payload",p.get("payload",[])) if branch>=0 and branch<children.size() else p.get("payload",[])
## Status classification follows the same admitted physical lane as damage.
## The parent compound is not itself a damaging/status allocation.
static func status_impact(p:Dictionary,c:Dictionary)->Dictionary:
	var branch:=int(c.get("branch",0))
	var leaf:=Capability.compound_leaf(p,branch) if p.get("carrier")=="compound" else p.duplicate(false)
	leaf.payload=rows_for(p,branch)
	return Chemistry.damage_recipe(leaf,c.get("native",c))
## Contact event context is derived from validated swept geometry and
## canonical trace, not from an arbitrary player-supplied event payload.
static func local_context(c:Dictionary,r:Dictionary,a:Dictionary,p:Dictionary)->Dictionary:
	var age:=int(c.age); var air:bool=c.from.size()==3
	var travel:=0.0; var distance:=0.0; var height:=0.0
	if p.has("vm"):
		var source:Variant=Motor.unpack3(c.origin) if air else Motor.unpack(r.source)
		var heading:Variant=Motor.unpack3(c.base_heading) if air else Motor.unpack(c.heading)
		var end:Variant=Motor.unpack3(c.to) if air else Motor.unpack(c.to)
		var target:Variant=Vector3(r.target[0],r.target[1],r.target_z) if air else Motor.unpack(r.target)
		var trace:Dictionary=c.get("trace",{})
		var prev:=Part.program_state(a,p,source,heading,age-1,trace)
		var current:=Part.program_state(a,p,source,heading,age,trace)
		var from:Variant=current.get("sweep_from",prev.point)
		var context:Dictionary={"age":age,"travel":float(prev.travel)+from.distance_to(end),"target_distance":end.distance_to(target),"bounces":0,"height":end.z if air else 0.0,"anchored":int(current.anchored),"speed":float(current.speed)*100.0,"body_part":Operations.BODY_PARTS.find(current.part)+1,"extension":float(current.extension)*100.0}
		context.merge(current.get("registers",{}))
		return context
	if air:
		var origin:=Motor.unpack3(c.origin); var h:=Motor.unpack3(c.base_heading)
		var previous:=Air.point(a,p.base,"part_contact",origin,h,0)
		for i in range(1,age):
			var q:=Air.point(a,p.base,"part_contact",origin,h,i)
			travel+=previous.distance_to(q); previous=q
		var end:=Motor.unpack3(c.to)
		travel+=previous.distance_to(end); height=end.z
		distance=end.distance_to(Vector3(r.target[0],r.target[1],r.target_z))
	else:
		var origin:=Motor.unpack(r.source); var h:=Motor.unpack(c.heading)
		var previous:=Part.point(a,p.base,origin,h,0)
		for i in range(1,age):
			var q:=Part.point(a,p.base,origin,h,i)
			travel+=previous.distance_to(q); previous=q
		var end:=Motor.unpack(c.to)
		travel+=previous.distance_to(end); distance=end.distance_to(Motor.unpack(r.target))
	# Local sweep has no projectile speed multiplier, anchor or ricochet.
	return {"age":age,"travel":travel,"target_distance":distance,"bounces":0,"height":height,"anchored":0,"body_part":Operations.BODY_PARTS.find(Part.part_for(a,p.base))+1,"extension":100.0}
static func event_context(c:Dictionary,r:Dictionary,p:Dictionary={})->Dictionary:
	var age:=int(c.age); var actual_age:=Delivery.age(c)
	var air:bool=c.from.size()==3; var attached:bool=c.has("attachment")
	var origin:=Motor.unpack3(c.origin); var initial:String=c.get("initial_shape",c.shape)
	var code:Array=c.get("vm",[]); var trace:Dictionary=c.get("trace",{})
	var state:Dictionary={}
	var dist:float; var height:=0.0; var travel:float
	if c.has("resume"):
		var end:Variant=Motor.unpack3(c.to) if air else Motor.unpack(c.to)
		var center:Variant=(Motor.unpack3(c.attachment.center) if air else Motor.unpack(c.attachment.center)) if attached else end
		var previous:=Delivery.resume_state(c.resume,p.carrier,age-1); var resumed:=Delivery.resume_state(c.resume,p.carrier,age)
		var from:Variant=Motor.unpack3(c.from) if air else Motor.unpack(c.from)
		var target:Variant=Vector3(r.target[0],r.target[1],r.target_z) if air else Motor.unpack(r.target)
		var context:Dictionary={"age":actual_age,"travel":float(previous.travel)+from.distance_to(end),"target_distance":center.distance_to(target),"bounces":0,"speed":float(resumed.speed)*100.0,"height":center.z if air else 0.0,"anchored":1 if attached or resumed.anchored else 0,"body_part":0,"extension":0.0}
		context.merge(resumed.get("registers",{}))
		return context
	if air:
		var heading:=Motor.unpack3(c.base_heading).rotated(Vector3.BACK,deg_to_rad(Delivery.initial_angle(p,int(c.get("branch",0))) if not p.is_empty() else float(c.angle)))
		state=VM.sample3(code,initial,origin,heading,age,trace)
		var previous:=VM.sample3(code,initial,origin,heading,age-1,trace)
		var end:=Motor.unpack3(c.to); var center:=Motor.unpack3(c.attachment.center) if attached else end
		travel=float(previous.travel)+Motor.unpack3(c.from).distance_to(end)
		height=center.z
		dist=center.distance_to(Vector3(float(r.target[0]),float(r.target[1]),float(r.target_z)))
	else:
		var heading:=Motor.unpack(c.heading)
		state=VM.sample(code,initial,Vector2(origin.x,origin.y),heading,age,trace)
		var previous:=VM.sample(code,initial,Vector2(origin.x,origin.y),heading,age-1,trace)
		var end:=Motor.unpack(c.to); var center:=Motor.unpack(c.attachment.center) if attached else end
		travel=float(previous.travel)+Motor.unpack(c.from).distance_to(end)
		dist=center.distance_to(Motor.unpack(r.target))
	var context:Dictionary={"age":actual_age,"travel":travel,"target_distance":dist,"bounces":int(state.bounces),"speed":float(state.speed)*100.0,"height":height,"anchored":1 if attached or state.anchored else 0,"body_part":0,"extension":0.0}
	context.merge(state.get("registers",{}))
	return context
static func live_keys(rows:Array)->Array:
	var keys:Array=[]
	for row in rows:
		if row.has("when"):
			for k in VM.Flow.live_keys(row.when):
				if k not in keys: keys.append(k)
	keys.sort()
	return keys
static func observe(w,a:Dictionary,b:Dictionary,rows:Array,proof:Dictionary)->void:
	var keys:=live_keys(rows)
	if not keys.is_empty(): proof.payload_sensors=Operations.live_sample(w,a,b,keys)
static func observations_valid(rows:Array,proof:Dictionary)->bool:
	var keys:=live_keys(rows)
	return not proof.has("payload_sensors") if keys.is_empty() else Operations.valid_sample(proof.get("payload_sensors"),keys)
static func active_rows(rows:Array,c:Dictionary,r:Dictionary,a:Dictionary={},p:Dictionary={})->Array:
	if not rows.any(func(x):return x.has("when")): return rows
	if p.get("carrier")=="compound":
		return active_rows(rows,c.native,r,a,Capability.activated_leaf(p,int(c.branch),c.get("activation",{})))
	var context:=local_context(c,r,a,p) if c.has("part") or c.get("shape")=="part_contact" else event_context(c,r,p)
	context.merge(Chemistry.properties(p,c.get("resume",{}),Chemistry.contact_tick(c)),true)
	context.merge(r.get("payload_sensors",{}),true)
	# LiGameAcademy FeatureEventListener: only matching conditions dispatch
	# their effect. A false row's already allocated energy expires.
	return rows.filter(func(x):return not x.has("when") or VM.Flow.matches(x.when,context))
static func row_for(rows:Array,kind:String)->Dictionary:
	for row in rows:
		if row.kind==kind: return row
	return {}
## The declared rows remain in the receipt; coalesce matching allocations
## only at the native owner, preserving one physical HP transaction.
static func grouped_rows(rows:Array,kind:String)->Array:
	var out:Array=[]; var index:Dictionary={}
	for row in rows:
		if row.kind!=kind: continue
		var technique:String=row.get("technique","")
		if not index.has(technique):
			index[technique]=out.size()
			var q:Dictionary={"kind":kind,"share":0}
			if technique!="": q.technique=technique
			out.append(q)
		out[index[technique]].share+=int(row.share)
	return out
static func aggregate_row(rows:Array,kind:String)->Dictionary:
	var grouped:=grouped_rows(rows,kind)
	return grouped[0] if not grouped.is_empty() else {}
static func fraction_for(p:Dictionary,row:Dictionary,branch_share:int,native:String)->int:
	return floori(float(branch_share)*int(row.share)*int(p.mix.get(native,0))/100.0)
static func native_recipe(row:Dictionary,native:String,form:String)->Dictionary:
	return {"base":row.technique,"carrier":form,"mix":{native:100}}
static func apply(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,proof:Dictionary,old:int)->Dictionary:
	# Native physical sweep has already authorized this contact. GAS
	# delivers the event; only the existing canonical adapter mutates HP.
	return w.Realtime.Program.Framework.contact({"session":s.id,"attack":m.attack.id,"source_uid":a.uid,"target_uid":b.uid,"tick":s.rt.ticks},func():return apply_native(w,s,a,b,m,proof,old))
static func apply_native(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary,proof:Dictionary,old:int)->Dictionary:
	var p:Dictionary=m.attack.program; var carrier:Dictionary=proof.get("carrier",proof.get("air_contact",proof.get("body",{})))
	var branch:=int(carrier.get("branch",0)); var contact_share:=Delivery.share(p,carrier)
	var declared:=rows_for(p,branch)
	observe(w,a,b,declared,proof)
	var rows:=active_rows(declared,carrier,proof,a,p)
	proof.payload_budget={"branch":branch,"share":contact_share,"rows":rows.duplicate(true)}
	if p.get("carrier")=="compound":
		var leaf:=Capability.compound_leaf(p,branch)
		p=p.duplicate(false); p.mix=leaf.mix
		for k in ["materialize","reaction_interval","structural"]:
			if leaf.has(k): p[k]=leaf[k]
	var state:Dictionary={"w":w,"s":s,"a":a,"b":b,"m":m,"p":p,"proof":proof,"carrier":carrier,"share":contact_share,"old":old,"amount":0,"effect":"immune"}
	execute_rows(state,rows,{"session":s.id,"attack":m.attack.id,"source_uid":a.uid,"target_uid":b.uid})
	return {"amount":state.amount,"effect":state.effect}
## Single effect-component registry for all contexts. An adapter supplies
## the actual native transaction, not an alternative effect scheduler.
static func execute_rows(state:Dictionary,rows:Array,metadata:Dictionary)->bool:
	var handlers:Dictionary={"damage":effect_damage,"bind":effect_bind,"status":effect_status,"heal":effect_heal,"fortify":effect_fortify,"guard":effect_guard}
	var steps:Array[Callable]=[]
	for kind in handlers:
		var group:=grouped_rows(rows,kind)
		if group.is_empty(): continue
		var handler:Callable=handlers[kind]
		if group.size()>1:
			match kind:
				"status": steps.append(func(): execute_status_group(state,group))
				"bind": steps.append(func(): execute_bind_group(state,group))
				"heal": steps.append(func(): execute_heal_group(state,group))
				"fortify": steps.append(func(): execute_fortify_group(state,group))
			continue
		for row in group:
			steps.append(func():
				state.row=row
				handler.call(state))
	if rows.any(func(r):return r.kind=="perception"):
		steps.append(func():effect_perception(state,rows))
	var okay:bool=state.w.Realtime.Program.Framework.execute_effects(metadata,steps)
	if not okay: push_error("GAS paid effect execution did not complete")
	return okay
static func effect_damage(x:Dictionary)->void:
	var w=x.w; var s:Dictionary=x.s; var a:Dictionary=x.a; var b:Dictionary=x.b; var p:Dictionary=x.p; var m:Dictionary=x.m; var proof:Dictionary=x.proof; var old:int=x.old; var contact_share:int=x.share
	var damage_row:Dictionary=x.row
	if not damage_row.is_empty():
		var c:Dictionary=x.get("carrier",{})
		var damage_program:=Capability.compound_leaf(p,int(c.branch)) if p.get("carrier")=="compound" else p
		var potential:int=w.Realtime.damage(w,a,b,Chemistry.damage_recipe(damage_program,c.get("native",c)),-1.0,int(c.get("native",c).get("age",0)),{} if x.has("damage_transaction") else proof)
		x.amount=floori(float(potential)*contact_share*int(damage_row.share)/10000.0)
		proof.payload_budget.potential=potential
		if x.amount>0 and x.has("damage_transaction"):
			var applied:bool=x.damage_transaction.call(x.amount,potential,int(damage_row.share))
			if applied: x.effect="damage"; x.amount=old-int(b.hp)
			else: x.amount=0
		elif x.amount>0:
			s.rt.contact={"attacker":a.uid,"target":b.uid,"attack":m.attack.id,"turn":s.turn,"proof":proof}
			var hit:bool=w.hit(a,b,x.amount,false,{"session":s.id,"turn":s.turn,"move":p.base,"hp_before":old,"rt":proof})
			s.rt.erase("contact")
			if hit: x.effect="damage"; x.amount=old-int(b.hp)
			else: x.amount=0
static func binding_duration(p:Dictionary,c:Dictionary,row:Dictionary,share:int)->int:
	if c.has("native"): return binding_duration(p,c.native,row,share)
	var factor:=1.0
	if p.get("materialize",false):
		var props:=Chemistry.properties(p,c.get("resume",{}),Chemistry.contact_tick(c))
		# A brittle or weak material cannot maintain the same hold.
		factor=clampf(float(props.get("material_cohesion",0))/90.0,0.15,1.0)
	if Operations.INNATE_EFFECTS.has(row.get("technique","")):
		factor*=float(Operations.effect_energy_share(p.mix,row.technique))/100.0
	return floori(120.0*share*int(row.share)*factor/10000.0)
static func effect_bind(x:Dictionary)->void:
	var w=x.w; var s:Dictionary=x.s; var a:Dictionary=x.a; var b:Dictionary=x.b; var m:Dictionary=x.m; var proof:Dictionary=x.proof; var contact_share:int=x.share
	var bind_row:Dictionary=x.row
	if b.hp>0 and not bind_row.is_empty() and s.get("rt",{}).get("motors",{}).has(b.uid):
		var motor:Dictionary=s.rt.motors[b.uid]
		var duration:=binding_duration(x.p,x.carrier,bind_row,contact_share)
		if duration>0:
			var until:=int(s.rt.ticks)+duration
			var material:String="silk" if bind_row.technique in ["STRINGSHOT","CAPABILITY_BIND_FIBER"] else "energy"
			if until>=int(motor.get("net_until",0)):
				motor.net_until=until; motor.net_material=material
			proof.payload_bind={"technique":bind_row.technique,"duration":duration,"until":until,"material":material}
			w.event("net_bound",b.uid,{"session":s.id,"attack":m.attack.id,"until":until,"source":a.uid,"material":material})
			if x.effect!="damage": x.effect="speed"
static func execute_bind_group(x:Dictionary,group:Array)->void:
	var proof:Dictionary=x.proof; var grants:Array=[]; var strongest:Dictionary={}
	for row in group:
		x.row=row; effect_bind(x)
		if not proof.has("payload_bind"): continue
		var grant:Dictionary=proof.payload_bind
		grants.append(grant)
		if strongest.is_empty() or grant.duration>=strongest.duration: strongest=grant
		proof.erase("payload_bind")
	if not grants.is_empty():
		proof.payload_bind_parts=grants
		proof.payload_bind=strongest
static func valid_bind_group(proof:Dictionary,p:Dictionary,c:Dictionary,rows:Array,share:int,alive:bool)->bool:
	var group:=grouped_rows(rows,"bind"); var grants:Array=[]; var strongest:Dictionary={}
	if alive:
		for row in group:
			var duration:=binding_duration(p,c,row,share)
			if duration<=0: continue
			var g:Dictionary={"technique":row.technique,"duration":duration,"until":int(proof.tick)+duration,"material":"silk" if row.technique in ["STRINGSHOT","CAPABILITY_BIND_FIBER"] else "energy"}
			grants.append(g)
			if strongest.is_empty() or duration>=strongest.duration: strongest=g
	if grants.is_empty(): return not proof.has("payload_bind") and not proof.has("payload_bind_parts")
	if not same_data(proof.get("payload_bind"),strongest): return false
	return same_data(proof.get("payload_bind_parts"),grants) if group.size()>1 else not proof.has("payload_bind_parts")
static func effect_status(x:Dictionary)->void:
	var w=x.w; var a:Dictionary=x.a; var b:Dictionary=x.b; var p:Dictionary=x.p; var proof:Dictionary=x.proof; var contact_share:int=x.share
	var status_row:Dictionary=x.row
	if b.hp>0 and not status_row.is_empty():
		var spec:=Status.spec(w,status_row.technique)
		var impact:=status_impact(p,x.get("carrier",{}))
		var share:int=int(impact.mix.get(spec.type,0))
		var chance:=floori(float(spec.chance)*share*contact_share*int(status_row.share)/1000000.0)
		var ability:String=w.Realtime.Program.AbilityEffects.defender_ability(w,a,b); var types:Array=w.Realtime.TransformSkill.types(w,b)
		var suppressed:=""
		var serene:bool=false
		if w.Realtime.Program.AbilityEffects.payload_secondary(impact):
			if w.Realtime.TransformSkill.ability(a,w)=="SHEERFORCE":suppressed="SHEERFORCE"
			elif ability=="SHIELDDUST":suppressed="SHIELDDUST"
			serene=w.Realtime.TransformSkill.ability(a,w)=="SERENEGRACE"
		chance=w.Realtime.Program.AbilityEffects.secondary_chance(chance,serene)
		var item:String=w.Realtime.Items.active_item(w,b)
		var blocked:bool=Status.immune(spec.status,status_row.technique,types,ability,item) or (spec.status=="PARALYSIS" and spec.type=="ELECTRIC" and "GROUND" in types)
		var guard:Dictionary=w.Realtime.Program.EnvironmentSkill.status_guard(w,b,spec.status,a)
		blocked=blocked or not guard.is_empty()
		var roll:int=w.rng.randi_range(1,100); var before:String=b.status
		var applied:bool=not blocked and suppressed=="" and before=="NONE" and roll<=chance
		if applied: b.status=spec.status; b.status_turns=spec.duration
		proof.payload_status={"technique":status_row.technique,"status":spec.status,"share":share,"chance":chance,"roll":roll,"immune":blocked,"before":before,"applied":applied,"duration":spec.duration,"ability":ability,"item":item}
		if not guard.is_empty():proof.payload_status.field_guard=guard
		if b.has("battle_trait"):proof.payload_status.trait_types=types.duplicate()
		if suppressed!="":proof.payload_status.suppressed=suppressed
		if serene:proof.payload_status.serene_grace=true
		if applied and x.effect=="immune": x.effect="status"
static func execute_status_group(x:Dictionary,group:Array)->void:
	var proof:Dictionary=x.proof
	var attempts:Array=[]; var winner:Dictionary={}
	for row in group:
		x.row=row
		effect_status(x)
		if not proof.has("payload_status"): continue
		var attempt:Dictionary=proof.payload_status
		attempts.append(attempt)
		if attempt.applied: winner=attempt
		proof.erase("payload_status")
	if not attempts.is_empty():
		proof.payload_status_attempts=attempts
		proof.payload_status=winner if not winner.is_empty() else attempts.back()
static func valid_status_group(w,proof:Dictionary,p:Dictionary,rows:Array,share:int,types:Array,alive:bool)->bool:
	var group:=grouped_rows(rows,"status")
	if not alive or group.is_empty(): return not proof.has("payload_status") and not proof.has("payload_status_attempts")
	if group.size()==1: return not proof.has("payload_status_attempts") and valid_status_row(w,proof.get("payload_status"),p,group[0],share,types)
	var attempts:Variant=proof.get("payload_status_attempts")
	if not attempts is Array or attempts.size()!=group.size(): return false
	var winner:Dictionary={}; var expected_before:String=""
	for i in range(group.size()):
		var x:Variant=attempts[i]
		if not valid_status_row(w,x,p,group[i],share,types): return false
		if i>0 and x.before!=expected_before: return false
		expected_before=x.status if x.applied else x.before
		if x.applied:
			if not winner.is_empty(): return false
			winner=x
	return proof.get("payload_status")== (winner if not winner.is_empty() else attempts.back())
static func effect_heal(x:Dictionary)->void:
	var w=x.w; var a:Dictionary=x.a; var p:Dictionary=x.p; var m:Dictionary=x.m; var proof:Dictionary=x.proof; var contact_share:int=x.share
	var heal:Dictionary=x.row
	if not heal.is_empty():
		var scale:=support_scale(p,heal,contact_share)
		var result:=Recovery.apply(w,a,support_recipe(p,heal),m.attack,scale,p.base)
		if not result.is_empty():
			proof.payload_heal=result
			if x.effect=="immune": x.effect="heal"
static func execute_heal_group(x:Dictionary,group:Array)->void:
	var proof:Dictionary=x.proof; var results:Array=[]; var latest:Dictionary={}
	for row in group:
		x.row=row; effect_heal(x)
		var result:Dictionary=proof.get("payload_heal",{})
		results.append(result)
		if not result.is_empty(): latest=result
		proof.erase("payload_heal")
	if not latest.is_empty():
		proof.payload_heal_parts=results
		proof.payload_heal=latest
static func valid_heal_group(proof:Dictionary,p:Dictionary,rows:Array,share:int)->bool:
	var group:=grouped_rows(rows,"heal")
	if not proof.has("payload_heal"): return not proof.has("payload_heal_parts")
	if group.is_empty(): return false
	if group.size()==1: return not proof.has("payload_heal_parts") and Recovery.valid(proof.payload_heal,support_recipe(p,group[0]),support_scale(p,group[0],share))
	var results:Variant=proof.get("payload_heal_parts")
	if not results is Array or results.size()!=group.size(): return false
	var latest:Dictionary={}
	for i in range(group.size()):
		var result:Variant=results[i]
		if not result is Dictionary: return false
		if result.is_empty(): continue
		if not Recovery.valid(result,support_recipe(p,group[i]),support_scale(p,group[i],share)): return false
		if not latest.is_empty() and (absf(float(latest.after)-float(result.before))>0.000003 or absf(float(latest.hunger_after)-float(result.hunger_before))>0.000003 or absf(float(latest.thirst_after)-float(result.thirst_before))>0.000003): return false
		latest=result
	return not latest.is_empty() and proof.payload_heal==latest
static func fortify_components(p:Dictionary,group:Array,share:int)->Array:
	return group.map(func(row):return {"move":row.technique,"mix":support_recipe(p,row).mix,"scale":support_scale(p,row,share)})
static func execute_fortify_group(x:Dictionary,group:Array)->void:
	if x.a.hp<=0: return
	var result:=Boost.composite(x.s,x.m,fortify_components(x.p,group,x.share))
	if not result.is_empty():
		x.proof.payload_fortify=result
		if x.effect=="immune": x.effect="defense"
static func valid_fortify_group(proof:Dictionary,p:Dictionary,rows:Array,share:int)->bool:
	var group:=grouped_rows(rows,"fortify")
	if not proof.has("payload_fortify"): return true
	if group.is_empty(): return false
	var x:Variant=proof.payload_fortify
	if not Boost.valid(x,int(proof.tick)) or x.until!=proof.tick+Boost.DURATION: return false
	if group.size()>1:
		var expected:=Boost.composite_state(fortify_components(p,group,share),int(proof.tick))
		return not expected.is_empty() and same_data(x,expected)
	var row:Dictionary=group[0]; var scale:=support_scale(p,row,share); var mix:Dictionary=support_recipe(p,row).mix
	return x.move==row.technique and x.mix.size()==mix.size() and mix.keys().all(func(k):return x.mix.get(k)==mix[k]) and x.get("scale",10000)==scale
static func effect_fortify(x:Dictionary)->void:
	var s:Dictionary=x.s; var a:Dictionary=x.a; var p:Dictionary=x.p; var m:Dictionary=x.m; var proof:Dictionary=x.proof; var contact_share:int=x.share
	var fortify:Dictionary=x.row
	if not fortify.is_empty() and a.hp>0:
		var scale:=support_scale(p,fortify,contact_share)
		var result:=Boost.effect(s,m,support_recipe(p,fortify),scale,x.w)
		if not result.is_empty():
			proof.payload_fortify=result
			if x.effect=="immune": x.effect="defense"
static func effect_guard(x:Dictionary)->void:
	var s:Dictionary=x.s; var a:Dictionary=x.a; var p:Dictionary=x.p; var m:Dictionary=x.m; var proof:Dictionary=x.proof; var carrier:Dictionary=x.carrier
	var guard:Dictionary=x.row
	if not guard.is_empty() and a.hp>0:
		var field:=Guard.grant(p,carrier,guard,int(m.attack.stamina_cost),int(s.rt.ticks),int(m.attack.id))
		if not field.is_empty():
			m.guard_field=field.duplicate(true); proof.payload_guard=field
			if x.effect=="immune": x.effect="defense"
static func effect_perception(x:Dictionary,rows:Array)->void:
	if x.b.hp<=0 or not x.s.get("rt",{}).get("motors",{}).has(x.b.uid):return
	var grant:Dictionary=x.w.Realtime.Cognition.perception_grant(x.p,rows,x.share,int(x.s.rt.ticks),x.a.uid)
	if grant.is_empty():return
	var motor:Dictionary=x.s.rt.motors[x.b.uid]
	motor.perception=grant.duplicate(true)
	var imprint:Dictionary=x.w.Birds.Life.Perception.make_imprint(grant,x.w.minute,x.s.id,x.proof,x.p)
	if not imprint.is_empty():x.b.sensory_imprint=imprint
	for k in ["threat","auditory","tactical_plan","tactical_memory","tactical_retry"]:motor.erase(k)
	if motor.phase=="evade":motor.phase="ready";motor.age=0
	x.proof.payload_perception=grant
	if x.effect=="immune":x.effect="status"
static func valid(w,d:Dictionary,types:Array,damage_hit:bool,a:Dictionary={})->bool:
	var p:Dictionary=d.get("program",{}); var r:Dictionary=d.rt
	var custom:bool=w.Realtime.Program.has_payload(p)
	if not custom or r.reason not in ["contact","observe"]: return not r.has("payload_sensors") and not r.has("payload_budget") and not r.has("payload_bind") and not r.has("payload_bind_parts") and not r.has("payload_status") and not r.has("payload_status_attempts") and not r.has("payload_heal") and not r.has("payload_heal_parts") and not r.has("payload_fortify") and not r.has("payload_guard") and not r.has("payload_perception")
	var contact:Variant={} if r.reason=="observe" else r.get("carrier",r.get("air_contact",r.get("body")))
	if not r.get("payload_budget") is Dictionary or not contact is Dictionary: return false
	var budget:Dictionary=r.payload_budget; var branch:=int(contact.get("branch",0)); var share:=Delivery.share(p,contact)
	var declared:=rows_for(p,branch)
	if declared.is_empty() or not observations_valid(declared,r): return false
	var rows:=active_rows(declared,contact,r,a,p)
	if p.get("carrier")=="compound":
		var leaf:=Capability.compound_leaf(p,branch)
		p=p.duplicate(false); p.mix=leaf.mix
		for k in ["materialize","reaction_interval","structural"]:
			if leaf.has(k): p[k]=leaf[k]
	if not Stamina.integer(budget.get("branch")) or budget.branch!=branch or budget.get("share")!=share or JSON.stringify(budget.get("rows"),"",true)!=JSON.stringify(rows,"",true): return false
	var damage:=aggregate_row(rows,"damage")
	if damage.is_empty():
		if budget.size()!=3 or damage_hit: return false
	else:
		if budget.size()!=4 or not Stamina.integer(budget.get("potential")) or budget.potential<0 or budget.potential>100000: return false
		if int(d.get("damage",d.get("amount",0)))>floori(float(budget.potential)*share*int(damage.share)/10000.0): return false
	# The canonical hit receipt is recorded before secondary effects.
	if d.has("attacker"): return damage_hit and not r.has("payload_bind") and not r.has("payload_bind_parts") and not r.has("payload_status") and not r.has("payload_status_attempts") and not r.has("payload_heal") and not r.has("payload_heal_parts") and not r.has("payload_fortify") and not r.has("payload_guard") and not r.has("payload_perception")
	var alive:bool=d.get("hp_after",0)>0
	if not valid_bind_group(r,p,contact,rows,share,alive): return false
	if not valid_status_group(w,r,status_impact(p,contact),rows,share,types,alive): return false
	if not valid_heal_group(r,p,rows,share) or not valid_fortify_group(r,p,rows,share): return false
	var guard_row:=aggregate_row(rows,"guard")
	var expected_guard:=Guard.grant(p,contact,guard_row,int(d.get("stamina_cost",0)),int(r.tick),int(r.attack)) if not guard_row.is_empty() else {}
	if r.has("payload_guard")!=not expected_guard.is_empty(): return false
	if r.has("payload_guard") and (not Guard.valid_state(r.payload_guard) or not Guard.same(r.payload_guard,expected_guard)): return false
	var perception:Dictionary=w.Realtime.Cognition.perception_grant(p,rows,share,int(r.tick),str(a.get("uid",""))) if alive else {}
	if r.has("payload_perception")!=not perception.is_empty():return false
	if r.has("payload_perception") and not same_data(r.payload_perception,perception):return false
	return d.get("effect")==("damage" if damage_hit else "speed" if r.has("payload_bind") else "status" if r.get("payload_status",{}).get("applied",false) else "heal" if r.has("payload_heal") else "defense" if r.has("payload_fortify") or r.has("payload_guard") else "status" if r.has("payload_perception") else "immune")

static func valid_status_row(w,x:Variant,p:Dictionary,status:Dictionary,share:int,types:Array)->bool:
	if not x is Dictionary or x.size()!=11+int(x.has("field_guard"))+int(x.has("trait_types"))+int(x.has("suppressed"))+int(x.has("serene_grace")) or x.technique!=status.technique or not x.get("applied") is bool or not x.get("immune") is bool or not x.get("before") is String or not x.get("ability") is String or not x.get("item") is String or not Stamina.integer(x.get("roll")) or x.roll<1 or x.roll>100: return false
	var spec:=Status.spec(w,status.technique)
	if spec.is_empty() or x.status!=spec.status or x.share!=p.mix.get(spec.type,0) or x.duration!=spec.duration: return false
	if x.has("serene_grace") and (x.serene_grace!=true or not w.Realtime.Program.AbilityEffects.payload_secondary(p)):return false
	if x.chance!=w.Realtime.Program.AbilityEffects.secondary_chance(floori(float(spec.chance)*x.share*share*int(status.share)/1000000.0),x.has("serene_grace")):return false
	if x.has("trait_types"):
		if not w.Realtime.TransformSkill.valid_types(x.trait_types):return false
		types=x.trait_types
	var blocked:bool=Status.immune(x.status,x.technique,types,x.ability,x.item) or (x.status=="PARALYSIS" and spec.type=="ELECTRIC" and "GROUND" in types)
	if x.has("field_guard"):
		if not w.Realtime.Program.EnvironmentSkill.valid_guard(x.field_guard,x.status):return false
		if x.field_guard.kind=="sun" and x.ability!="LEAFGUARD":return false
		blocked=true
	if x.has("suppressed") and (not w.Realtime.Program.AbilityEffects.payload_secondary(p) or x.suppressed not in ["SHEERFORCE","SHIELDDUST"] or x.suppressed=="SHIELDDUST" and x.ability!="SHIELDDUST"):return false
	return x.immune==blocked and x.applied==(not blocked and not x.has("suppressed") and x.before=="NONE" and x.roll<=x.chance)

static func same_data(a:Variant,b:Variant)->bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(b)),"",true)
