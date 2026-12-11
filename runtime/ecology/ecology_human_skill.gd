extends RefCounted
## Human recipe ownership adapter. Projection shares body/skill capability
## machinery; uid is supplied by the actor owner, not the control surface.
## The existing skill compiler, registry, GAS tree, VM, and stamina owners remain authoritative.
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const TALENTS=["aura","psychic","viridian"]
const PRACTICE_GOAL=5
static func is_actor(a:Dictionary)->bool:
	return a.get("human_skill_actor",false)==true and str(a.get("uid","")).begins_with("human:") and str(a.get("uid","")).length()>6 and a.get("species_id","")=="HUMAN"
static func fresh()->Dictionary:
	return {"serial":0,"skill_library":{},"skill_clock":Stamina.create(),"talents":{},"practice_wait":0}
static func physical_recipe(p:Dictionary)->bool:
	# Current HUMAN policy: anatomy and paid physical contact only.
	if not p.get("mix") is Dictionary or p.mix.is_empty() or not p.mix.keys().all(func(k):return k in ["NORMAL","FIGHTING"]):return false
	if p.get("base")=="TACKLE":
		return p.get("carrier")=="body_contact" and p.size()==3
	if p.get("carrier")!="part_contact" or p.get("base") not in ["CAPABILITY_PART_HAND","CAPABILITY_PART_FOOT","CAPABILITY_PART_BODY","CAPABILITY_PART_MOUTH"]:return false
	if not p.keys().all(func(k):return k in ["base","carrier","mix","output","brace","condition","vm","payload"]):return false
	if p.has("payload") and (not p.payload is Array or not p.payload.all(func(r):return r is Dictionary and r.get("kind")=="damage" and not r.has("when"))):return false
	if p.has("vm") and (not p.vm is Array or not preload("res://runtime/ecology/ecology_skill_control.gd").operations(p.vm).all(func(r):return r.op in ["wait","turn","track","untrack","velocity","accelerate","anchor","resume","contact_on","contact_off","actuate"])):return false
	return true
static func profile(_a:Dictionary)->Dictionary:
	return {"name":"训练家","body":"biped","mobile":true,"parts":["hand","foot","body"],"innate_energy":["NORMAL","FIGHTING"],"techniques":["part_contact"],"volume":[12,10,22]}
## Historical evidence only; never used for present ability admission.
static func historical_profile(a:Dictionary)->Dictionary:
	var talents:Dictionary=a.get("talents",{})
	var energies:Array=["NORMAL","FIGHTING"];var forms:Array=["part_contact"]
	if int(talents.get("aura",0))>=PRACTICE_GOAL:forms.append_array(["ball","line"])
	if int(talents.get("psychic",0))>=PRACTICE_GOAL:
		energies.append("PSYCHIC")
		for f in ["ball","line"]:
			if f not in forms:forms.append(f)
	if int(talents.get("viridian",0))>=PRACTICE_GOAL:energies.append("GRASS");forms.append("self_heal")
	return {"name":"训练家","body":"biped","mobile":true,"parts":["hand","foot","body"],"innate_energy":energies,"techniques":forms,"volume":[12,10,22]}
static func projection(state:Dictionary,needs:Dictionary,uid:String="human:player")->Dictionary:
	var a:=state.duplicate()
	a.merge(needs,true)
	a.merge({"human_skill_actor":true,"uid":uid,"species_id":"HUMAN","moves":[],"alive":float(needs.get("hp",100))>0,"is_egg":false,"status":"NONE","held_item":"","stress":0.0,"level":10,"contest":{"smart":128}},true)
	return a
static func basic(P,part:String="hand",element:String="FIGHTING")->Dictionary:
	return P.compile({"carrier":"part_contact","part":part,"mix":{element:100}})
static func permits(P,a:Dictionary,p:Dictionary,historical:bool=false)->bool:
	if not historical and not physical_recipe(p):return false
	if not P.valid_program(p) or not p.keys().all(func(k):return k in ["base","carrier","mix","output","brace","condition","vm","payload"]):return false
	if not P.Capability.internal(p.base) or not P.Capability.permits_profile(historical_profile(a) if historical else profile(a),p):return false
	if p.has("payload") and not p.payload.all(func(r):return r.kind=="damage" and not r.has("when")):return false
	if p.has("vm") and not P.VM.Flow.operations(p.vm).all(func(r):return r.op in ["wait","turn","track","untrack","velocity","accelerate","anchor","resume","contact_on","contact_off","actuate"]):return false
	if p.has("vm") and p.carrier!="part_contact" and P.VM.Flow.operations(p.vm).any(func(r):return r.op=="actuate"):return false
	if p.carrier=="part_contact":
		return P.BodySkill.actuation_allowed(a,p)
	if p.carrier in ["line","ball"]:
		var t:Dictionary=a.get("talents",{})
		return p.mix.keys().all(func(k):return k=="FIGHTING" and int(t.get("aura",0))>=PRACTICE_GOAL or k=="PSYCHIC" and int(t.get("psychic",0))>=PRACTICE_GOAL) and not p.has("brace")
	if p.carrier=="self_heal":
		return int(p.mix.get("GRASS",0))>=50 and not p.has("vm") and not p.has("output") and not p.has("payload")
	return false
static func baseline(P,p:Dictionary)->bool:
	return p==basic(P,"hand") or p==basic(P,"foot") or p==basic(P,"body")
static func control(P,a:Dictionary,p:Dictionary)->int:
	var score:=100
	for t in p.mix:
		var hits:=0
		for r in P.records(a).values():
			if r.recipe.mix.has(t):hits+=int(r.hits)
		score=mini(score,mini(100,10+hits*3))
	return score
static func capacity(P,a:Dictionary,p:Dictionary)->float:
	return minf(100.0,42.0+float(control(P,a,p))*0.38+minf(20.0,float(P.records(a).get(P.recipe_key(p),{}).get("hits",0))*2.0))
static func difficulty(P,p:Dictionary)->int:
	if Stamina.advanced_stage(p):return Stamina.stage_difficulty(p)
	return 8+maxi(0,p.mix.size()-1)*8+mini(32,P.VM.Flow.operations(p.get("vm",[])).size()*3)+maxi(0,int(Stamina.output_percent(p)-100)/5)+ (8 if p.carrier in ["line","ball"] else 0)
static func ready(P,a:Dictionary,p:Dictionary)->bool:
	return permits(P,a,p) and difficulty(P,p)<=capacity(P,a,p) and Stamina.price(p.base,0,p)<=Stamina.MAX
static func configure(P,state:Dictionary,needs:Dictionary,raw:Dictionary)->bool:
	var p:Dictionary=P.compile(raw)
	var a:=projection(state,needs)
	if p.is_empty() or not permits(P,a,p) or not ready(P,a,p):return false
	var key:String=P.recipe_key(p)
	var all:Dictionary=P.records(state)
	if not all.has(key) and not P.library_room(all):return false
	state.skill_research=all.get(key,{"recipe":p,"trials":0,"hits":0,"last_serial":0,"equipped":false})
	all.erase(key);state.skill_library=all
	return true
static func equip(P,state:Dictionary)->bool:
	if int(state.get("skill_research",{}).get("hits",0))<P.MASTERY_HITS:return false
	state.skill_research.equipped=true
	return true
static func record(P,state:Dictionary,p:Dictionary,hit:bool)->void:
	var key:String=P.recipe_key(p);var rows:Dictionary=P.records(state)
	if not rows.has(key):return
	var r:Dictionary=rows[key]
	if int(r.trials)>=P.MAX_TRIALS:return
	state.serial+=1;r.trials+=1;r.last_serial=state.serial
	if hit:r.hits+=1
	if state.has("skill_research") and P.recipe_key(state.skill_research.recipe)==key:state.skill_research=r
	else:state.skill_library[key]=r
static func train(_state:Dictionary,_needs:Dictionary,_talent:String)->bool:
	# Supernatural specializations are intentionally unavailable in this release.
	return false
static func valid(P,s:Variant)->bool:
	if not s is Dictionary or not s.keys().all(func(k):return k in ["serial","skill_library","skill_clock","talents","practice_wait","skill_research","skill_chain"]):return false
	if not Stamina.integer(s.get("serial")) or s.serial<0 or not s.get("skill_library") is Dictionary or not Stamina.valid_clock(s.get("skill_clock")) or not s.get("talents") is Dictionary or not Stamina.integer(s.get("practice_wait")) or s.practice_wait<0 or s.practice_wait>60:return false
	for t in s.talents:
		if t not in TALENTS or not Stamina.integer(s.talents[t]) or s.talents[t]<1 or s.talents[t]>PRACTICE_GOAL:return false
	var a:=projection(s,{"hp":100,"energy":100})
	if s.has("skill_research") and (not s.skill_research is Dictionary or not P.valid_record(s.skill_research,int(s.serial))):return false
	var records:Dictionary=P.records(s);var trials:=0
	if records.size()>int(s.serial)+P.LIBRARY_LIMIT:return false
	if s.has("skill_research") and s.skill_library.has(P.recipe_key(s.skill_research.get("recipe",{}))):return false
	for k in records:
		var r:Variant=records[k]
		if not P.valid_record(r,int(s.serial)) or k!=P.recipe_key(r.recipe) or not permits(P,a,r.recipe,true):return false
		trials+=int(r.trials)
	if trials>int(s.serial):return false
	if s.has("skill_chain") and (not P.chain_shape(s.skill_chain) or not P.chain_leaves(s.skill_chain).all(func(p):return permits(P,a,p,true) and (baseline(P,p) or records.get(P.recipe_key(p),{}).get("equipped",false)))):return false
	return true
static func guard(P,g:Variant,context:Dictionary)->bool:
	if not P.Operations.guard_valid(g,0,true):return false
	if g is String:
		match g:
			"always":return true
			"near":return float(context.get("target_distance",INF))<=44.0
			"wounded":return float(context.get("self_hp",100))<75.0
			"bound":return context.get("self_bound",0)>0
			"unbound":return context.get("self_bound",0)==0
		return false
	return P.VM.Flow.matches(g,context)
