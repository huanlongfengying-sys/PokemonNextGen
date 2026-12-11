extends RefCounted
## An internal execution opcode, not an extra learned Pokemon move.
## Only the species profile can authorize its innate energy and initial form.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Energy=preload("res://runtime/ecology/ecology_energy_mastery.gd")
const ID:="CAPABILITY_CAST"
const BOOST:="CAPABILITY_BOOST"
const HEAL:="CAPABILITY_HEAL"
const SPACE:="CAPABILITY_SPACE"
const MORPH:="CAPABILITY_MORPH"
const SpaceSkill=preload("res://runtime/ecology/ecology_skill_space.gd")
const Operations=preload("res://runtime/ecology/ecology_skill_operations.gd")
const PARTS=Operations.BODY_PARTS
const PREFIX:="CAPABILITY_PART_"
const FORMS=["line","ball","net","cloud"]
const ELEMENTS=Operations.ENERGY_TYPES
const COST:=720
const COOLDOWN:=60
const POWER:=40
static func part_id(part:String)->String:
	return PREFIX+part.to_upper()
static func part_for(move:String)->String:
	var p:=move.trim_prefix(PREFIX).to_lower()
	return p if move==part_id(p) and p in PARTS else ""
## Public invention syntax describes a physical carrier or an anatomical
## actuator. Internal dispatch ids are derived, never learned move names.
static func lower_invention(raw:Dictionary)->Dictionary:
	if raw.has("base") or not raw.get("carrier") is String or not raw.get("mix") is Dictionary: return {}
	var p:=raw.duplicate(true)
	match p.carrier:
		"ball","line","net","cloud","compound":
			if p.has("part"): return {}
			p.base=ID
		"part_contact":
			if p.get("part") not in PARTS: return {}
			p.base=part_id(p.part); p.erase("part")
		"self_boost","self_heal":
			if p.has("part"): return {}
			p.base=BOOST if p.carrier=="self_boost" else HEAL
		"self_space","self_morph":
			if p.has("part"): return {}
			p.base=SPACE if p.carrier=="self_space" else MORPH
		_: return {}
	return p
static func internal(move:String)->bool:
	return move in [ID,BOOST,HEAL,SPACE,MORPH] or part_for(move)!=""
static func bases(profile:Dictionary)->Array:
	var out:Array=[]
	if not profile.get("innate_energy",[]).any(func(t):return t in ELEMENTS): return out
	if profile.get("techniques",[]).any(func(t):return t in FORMS): out.append(ID)
	if "part_contact" in profile.get("techniques",[]):
		for part in PARTS:
			if part in profile.get("parts",[]): out.append(part_id(part))
	if "self_boost" in profile.get("techniques",[]): out.append(BOOST)
	if "self_heal" in profile.get("techniques",[]): out.append(HEAL)
	if "self_morph" in profile.get("techniques",[]):out.append(MORPH)
	if profile.get("mobile",false) and profile.get("innate_energy",[]).any(func(t):return t in ["PSYCHIC","GHOST"]): out.append(SPACE)
	return out
static func profile_ready(profile:Dictionary)->bool:
	return not bases(profile).is_empty()
static func profile_for(a:Dictionary,w=null)->Dictionary:
	var p:Dictionary=(Energy.profile(w,a) if w!=null else Profiles.get_profile(a)).duplicate()
	if a.get("species_id")!="HUMAN" and a.get("moves",[]).any(func(slot):return slot.id in ["MINIMIZE","TRANSFORM"]):
		p.techniques=p.get("techniques",[]).duplicate()
		if "self_morph" not in p.techniques:p.techniques.append("self_morph")
	return p
static func available_bases(a:Dictionary,w=null)->Array:
	return bases(profile_for(a,w)) if ready(a) else []
static func ready(a:Dictionary)->bool:
	return not a.get("is_egg",false) and not a.has("battle_transform") and profile_ready(Profiles.get_profile(a))
static func permits_profile(profile:Dictionary,p:Dictionary)->bool:
	var move:String=str(p.get("base",""))
	if move==ID and p.get("carrier")=="compound":
		if not p.get("split") is Array or p.split.size()<2: return false
		var counts:Dictionary={}
		for i in range(p.split.size()):
			if not permits_profile(profile,compound_leaf(p,i)): return false
			var part:String=p.split[i].get("part","")
			if profile.get("part_counts",{}).has(part) and not p.split[i].has("after"):
				counts[part]=int(counts.get(part,0))+1
				if counts[part]>int(profile.part_counts[part]):return false
		return true
	if not move in bases(profile): return false
	var innate:Array=profile.get("innate_energy",[])
	if not p.get("mix") is Dictionary or p.mix.is_empty() or not p.mix.keys().all(func(t):return t in ELEMENTS and t in innate): return false
	if move==ID: return p.get("carrier") in FORMS and p.carrier in profile.get("techniques",[])
	if move==SPACE: return p.get("carrier")=="self_space" and SpaceSkill.energy_permits(p)
	if move==MORPH:return p.get("carrier")=="self_morph" and not preload("res://runtime/ecology/ecology_skill_morph.gd").compile(p.get("morph")).is_empty()
	return p.get("carrier")==("self_boost" if move==BOOST else "self_heal" if move==HEAL else "part_contact")
static func compound_leaf(p:Dictionary,i:int)->Dictionary:
	var c:Dictionary=p.split[i]
	var leaf:Dictionary={"base":part_id(c.part) if c.carrier=="part_contact" else ID,"carrier":c.carrier,"mix":c.get("mix",p.mix),"payload":c.payload}
	for k in ["vm","materialize","reaction_interval","structural","after_fusion","formation"]:
		if c.has(k): leaf[k]=c[k]
		elif p.has(k): leaf[k]=p[k]
	if p.get("coalesce",false) and c.carrier!="part_contact":
		leaf.coalesce=true
		if p.get("couple",false): leaf.couple=true
	if c.has("delivery"):
		leaf.delivery=c.delivery
		leaf.multi=true
	return leaf
static func activated_leaf(p:Dictionary,i:int,activation:Dictionary={})->Dictionary:
	var leaf:=compound_leaf(p,i)
	if activation.is_empty() or not p.split[i].get("after",{}).get("inherit",false): return leaf
	if not activation.get("registers") is Dictionary: return leaf
	var code:Array=[]
	for k in ["r0","r1","r2","r3","r4","r5","r6","r7"]:
		if activation.get("registers",{}).has(k): code.append({"op":"remember","slot":k,"value":{"const":activation.registers[k]}})
	code.append_array(leaf.get("vm",[]))
	if not code.is_empty(): leaf.vm=code
	return leaf
static func permits(a:Dictionary,p:Dictionary,w=null)->bool:
	return ready(a) and permits_profile(profile_for(a,w),p)
static func effect_permitted_profile(profile:Dictionary,p:Dictionary,row:Dictionary)->bool:
	var effect:Dictionary=Operations.INNATE_EFFECTS.get(row.get("technique",""),{})
	if effect.is_empty() or effect.kind!=row.get("kind") or not profile_ready(profile): return false
	if effect.has("form") and effect.form not in profile.get("techniques",[]): return false
	return effect.energy.any(func(t):return t in profile.get("innate_energy",[]) and int(p.get("mix",{}).get(t,0))>0)
static func candidates(a:Dictionary,w=null)->Array:
	var out:Array=[]
	if not ready(a): return out
	var profile:=profile_for(a,w)
	for form in FORMS:
		if form not in profile.techniques: continue
		for element in ELEMENTS:
			if element not in profile.innate_energy: continue
			out.append({"base":ID,"carrier":form,"mix":{element:100},"payload":[{"kind":"damage","share":100}]})
			if "construct" in profile.techniques and form in ["ball","line"]:
				for mode in ["free","tether"]:
					var spec:Dictionary={"mode":mode,"sense":96,"width":6}
					if mode=="tether":spec.merge({"length":96,"segments":6,"bend":35})
					out.append({"base":ID,"carrier":form,"mix":{element:100},"vm":[{"op":"wait","ticks":7},{"op":"velocity","percent":25}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":8,"count":4,"detach":true,"world":true,"drift":true,"seek":8,"construct":spec},"multi":true})
	for move in bases(profile):
		if move==ID: continue
		if move==MORPH:
			for element in profile.innate_energy:
				if element in ELEMENTS:out.append({"base":MORPH,"carrier":"self_morph","mix":{element:100},"morph":{"factor":125,"duration":10}})
			continue
		if move==SPACE:
			for element in profile.innate_energy:
				if element in ["PSYCHIC","GHOST"]:
					out.append({"base":SPACE,"carrier":"self_space","mix":{element:100},"space":{"direction":"away","distance":64,"phase":12 if element=="GHOST" else 0}})
			continue
		for element in ELEMENTS:
			if element in profile.innate_energy: out.append({"base":move,"carrier":"self_boost" if move==BOOST else "self_heal" if move==HEAL else "part_contact","mix":{element:100}})
	return out
## Export a user/AI invention without the canonical internal dispatch key.
## Old native recipes remain readable and retain their original effects.
static func invention(p:Dictionary)->Dictionary:
	if not internal(str(p.get("base",""))): return {}
	var result:=p.duplicate(true)
	var part:=part_for(result.base)
	result.erase("base")
	if part!="": result.part=part
	return result
static func damage_record(p:Dictionary)->Dictionary:
	return {"id":p.base,"type":p.mix.keys()[0],"category":1 if p.base==ID else 0,"base_damage":POWER}
