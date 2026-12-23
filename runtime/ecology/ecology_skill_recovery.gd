extends RefCounted
## Showdown moves.ts Recover/Roost heal=[1,2], adapted to unified HP,
## actual nutrition constraints and paid shared SP. No revive or status cure.
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Capability=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
const NATIVE={"CAPABILITY_HEAL":"NORMAL","RECOVER":"NORMAL","ROOST":"FLYING","SLACKOFF":"NORMAL","SOFTBOILED":"NORMAL","MOONLIGHT":"FAIRY","SYNTHESIS":"GRASS","MORNINGSUN":"NORMAL","REST":"PSYCHIC"}
static func permits(a:Dictionary,move:String)->bool:
	return NATIVE.has(move) and (move!=Capability.HEAL or move in Capability.available_bases(a)) and (move!="ROOST" or Profiles.capability(a,"fly"))
static func fraction(recipe:Dictionary,weather:String="")->float:
	var native_fraction:=1.0 if recipe.base=="REST" else 2.0/3.0 if weather=="sun" else 0.25 if weather!="" else 0.5
	var total:=0.0
	for t in recipe.mix:
		total+=float(recipe.mix[t])*(native_fraction if t==NATIVE.get(recipe.base) else 0.4 if t in ["GRASS","WATER","FAIRY","PSYCHIC"] else 0.25)/100.0
	return total
static func ready(w,a:Dictionary,recipe:Dictionary)->bool:
	return not w.Realtime.Secondary.heal_blocked(w,a) and permits(a,recipe.base) and a.alive and not a.is_egg and a.hp>0 and a.hunger<60 and a.thirst<60 and not Vitals.critical(a,w) and float(a.get("infection_load",0))<20 and float(a.get("bleeding",0))<=0 and (Vitals.percent(a)<80 if recipe.base!="REST" else rest_ready(w,a,recipe))
static func rest_ready(w,a:Dictionary,recipe:Dictionary)->bool:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	return not s.is_empty() and s.get("phase")=="realtime" and not s.get("group",false) and not s.get("water_combat",false) and not s.get("airborne_combat",false) and not s.get("spatial_bout",false) and not s.has("cave") and recipe.mix=={"PSYCHIC":100} and (Vitals.percent(a)<100 or a.status!="NONE") and a.status!="SLEEP" and w.Realtime.TransformSkill.ability(a,w) not in ["INSOMNIA","VITALSPIRIT","SWEETVEIL"]
static func apply(w,a:Dictionary,recipe:Dictionary,payment:Dictionary,scale:int=10000,paid_base:String="")->Dictionary:
	if scale<1 or scale>10000 or not ready(w,a,recipe) or not Stamina.valid_cost(payment,recipe.base if paid_base=="" else paid_base): return {}
	var cap:=Vitals.maximum(a)
	var before:=float(a.hp)+float(a.hp_residual)
	var hunger:float=a.hunger; var thirst:float=a.thirst
	var weather:String=w.Realtime.Program.EnvironmentSkill.weather(w.duels.get(w.duel_of(a.uid),{}),w) if recipe.base in ["MOONLIGHT","SYNTHESIS","MORNINGSUN"] else ""
	Vitals.change(a,fraction(recipe,weather)*100.0*float(scale)/10000.0)
	var after:=float(a.hp)+float(a.hp_residual)
	a.hunger=minf(100.0,hunger+6.0*float(scale)/10000.0); a.thirst=minf(100.0,thirst+4.0*float(scale)/10000.0)
	var status_before:String=a.status
	if recipe.base=="REST":a.status="SLEEP";a.status_turns=3
	var result:Dictionary={"before":snappedf(before,0.000001),"after":snappedf(after,0.000001),"cap":cap,"hunger_before":hunger,"hunger_after":a.hunger,"thirst_before":thirst,"thirst_after":a.thirst,"mix":recipe.mix.duplicate()}
	if recipe.base in ["MOONLIGHT","SYNTHESIS","MORNINGSUN"]:result.weather=weather
	if recipe.base=="REST":result.merge({"status_before":status_before,"status_after":"SLEEP","sleep_ticks":3})
	return result
static func valid(p:Variant,recipe:Dictionary,scale:int=10000)->bool:
	if scale<1 or scale>10000 or not p is Dictionary or p.size()!=(11 if recipe.get("base")=="REST" else 9 if recipe.get("base") in ["MOONLIGHT","SYNTHESIS","MORNINGSUN"] else 8) or not NATIVE.has(recipe.get("base")) or not p.get("mix") is Dictionary or p.mix.size()!=recipe.mix.size() or not recipe.mix.keys().all(func(k):return p.mix.get(k)==recipe.mix[k]) or not Stamina.integer(p.get("cap")) or p.cap<1: return false
	if recipe.base in ["MOONLIGHT","SYNTHESIS","MORNINGSUN"] and p.get("weather") not in ["","sun","rain","sand","hail","snow"]:return false
	if recipe.base not in ["MOONLIGHT","SYNTHESIS","MORNINGSUN"] and p.has("weather"):return false
	for k in ["before","after"]:
		if not Vitals.bounded(p.get(k),0,float(p.cap)): return false
	for k in ["hunger_before","hunger_after","thirst_before","thirst_after"]:
		if not Vitals.bounded(p.get(k),0,100): return false
	var rest:bool=recipe.base=="REST"
	if rest and (recipe.mix.size()!=1 or recipe.mix.get("PSYCHIC",0)!=100 or p.get("status_before") not in ["NONE","BURN","POISON","TOXIC","PARALYSIS","FROZEN"] or p.get("status_after")!="SLEEP" or p.get("sleep_ticks")!=3 or p.before>=p.cap and p.status_before=="NONE"):return false
	return p.before>0 and (p.before<=p.cap and p.after>=p.before if rest else p.before<0.8*p.cap and p.after>p.before) and absf(float(p.after)-minf(float(p.cap),float(p.before)+float(p.cap)*fraction(recipe,str(p.get("weather","")))*float(scale)/10000.0))<0.000003 and p.hunger_before<60 and p.thirst_before<60 and absf(float(p.hunger_after)-float(p.hunger_before)-6.0*float(scale)/10000.0)<0.000003 and absf(float(p.thirst_after)-float(p.thirst_before)-4.0*float(scale)/10000.0)<0.000003
static func support(a:Dictionary,fraction:float)->Dictionary:
	var cap:=Vitals.maximum(a);var before:float=float(a.hp)+float(a.hp_residual)
	if a.alive and a.hp>0:Vitals.change(a,100.0*fraction)
	return {"cap":cap,"before":before,"after":float(a.hp)+float(a.hp_residual)}
static func valid_support(p:Variant,fraction:float)->bool:
	return p is Dictionary and p.size()==3 and Stamina.integer(p.get("cap")) and p.cap>=1 and Vitals.bounded(p.get("before"),0,p.cap) and p.before>0 and Vitals.bounded(p.get("after"),0,p.cap) and absf(float(p.after)-minf(float(p.cap),float(p.before)+fraction*float(p.cap)))<0.00001
static func selfcare(w,a:Dictionary,requested:Dictionary={})->bool:
	var pupa:bool=Profiles.stage(a,"pupa")
	var stationary:bool=pupa and a.activity=="pupa_rest" and a.attached!="" and a.reserve>=6 and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air")
	if pupa and not stationary: return false
	if not w.realtime_combat_enabled or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.duel_of(a.uid)!="" or (not stationary and (not w.Defense.grounded(a) or (a.activity!="rest" and (requested.is_empty() or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"))))) or a.has("underground") or a.energy<45 or w.Defense.active(a): return false
	var recipe:Dictionary={}
	var research:Dictionary=a.get("skill_research",{})
	# A proposed innate recovery can be used for actual self-maintenance.
	# This does not award battle mastery or inject a learned move.
	if not requested.is_empty():
		if requested.get("base")=="REST" or not NATIVE.has(requested.get("base")) or not w.Realtime.Program.same_recipe(research.get("recipe",{}),requested):return false
		recipe=requested
	elif (research.get("equipped",false) or research.get("recipe",{}).get("base")==Capability.HEAL) and NATIVE.has(research.get("recipe",{}).get("base")) and w.Realtime.Program.knows(w,a,research.recipe): recipe=research.recipe
	else:
		for slot in a.moves:
			if not NATIVE.has(slot.id) or slot.id=="REST": continue
			recipe={"base":slot.id,"carrier":"self_heal","mix":{NATIVE[slot.id]:100}}
			break
	if recipe.is_empty():
		for p in Capability.candidates(a):
			if p.base==Capability.HEAL:
				recipe=p; break
	if recipe.is_empty() or recipe.base=="REST" or not ready(w,a,recipe) or not w.Realtime.Program.knows(w,a,recipe): return false
	var payment:=Stamina.spend(a,recipe.base)
	if payment.is_empty(): return false
	var healing:=apply(w,a,recipe,payment)
	if healing.is_empty(): return false
	if not stationary: a.activity="guard"
	var receipt:Dictionary={"move":recipe.base,"recipe":recipe.duplicate(true),"heal":healing}; receipt.merge(payment)
	if recipe.base==Capability.HEAL: receipt.source_species=a.species_id
	if stationary:
		receipt.reserve_before=a.reserve
		a.reserve=float(a.reserve)-6.0
		receipt.reserve_after=a.reserve
	w.event("skill_selfcare",a.uid,receipt)
	return true
static func valid_selfcare(w,e:Dictionary,actors:Dictionary)->bool:
	var d:Dictionary=e.data
	if not actors.has(e.uid): return false
	var actor:Dictionary=actors[e.uid]
	var source:String=str(d.get("source_species",actor.species_id))
	if not Profiles.supports_species(source): return false
	if source!=actor.species_id:
		var seen:Dictionary={}; var queue:Array=[source]
		while not queue.is_empty():
			var id:String=queue.pop_front()
			if seen.has(id) or not Profiles.FAMILY.has(id): continue
			seen[id]=true
			var profile:Dictionary=Profiles.FAMILY[id]
			var evolution:Variant=profile.get("evolution","")
			if evolution is String and evolution!="": queue.append(evolution)
			for row in profile.get("native_kanto_evolutions",[]):
				if row is Array and row.size()>=2 and row[0]==id: queue.append(str(row[1]))
		if not seen.has(actor.species_id): return false
	if d.has("reserve_before") or d.has("reserve_after"):
		if Profiles.FAMILY[source].get("life_stage")!="pupa" or not Vitals.bounded(d.get("reserve_before"),6,100) or not Vitals.bounded(d.get("reserve_after"),0,94) or absf(float(d.reserve_before)-float(d.reserve_after)-6.0)>0.000003: return false
	# Validate paid historical receipts against the historical ability grant,
	# not the current release's execution policy.
	var profile:Dictionary=preload("res://runtime/ecology/ecology_human_skill.gd").historical_profile({"talents":actor.get("human_mind",{}).get("talents",{})}) if source=="HUMAN" else Profiles.declaration(source)
	return (d.get("move")!=Capability.HEAL or Capability.permits_profile(profile,d.get("recipe",{}))) and w.Realtime.Program.valid_program(d.get("recipe")) and d.recipe.base==d.get("move") and Stamina.valid_cost(d,d.move) and valid(d.get("heal"),d.recipe)
