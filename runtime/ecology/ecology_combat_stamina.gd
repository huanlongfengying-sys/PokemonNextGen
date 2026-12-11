extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Registry=preload("res://runtime/ecology/ecology_skill_registry.gd")
const Construct=preload("res://runtime/ecology/ecology_skill_construct.gd")
const Formation=preload("res://runtime/ecology/ecology_skill_formation.gd")
## All life and combat actions share the actor's energy (0..100 SP).
## Only timing metadata persists here; state() is a read-only projection.
const MAX:=6000
const UNIT:=60.0
const REGEN_DELAY:=60
const COSTS=Registry.COSTS
const COOLDOWNS=Registry.COOLDOWNS
const BERRY_RESTORE={"LEPPABERRY":20.0,"HOPOBERRY":15.0}
static func restore_berry(a:Dictionary,id:String)->bool:
	if not BERRY_RESTORE.has(id) or not a.get("alive",false) or a.get("is_egg",true) or int(a.get("hp",0))<=0:return false
	var before:float=a.energy
	# A finite consumed stimulant replenishes the canonical balance;
	# do not reset recharge delay, cooldowns, hunger or move counters.
	a.energy=minf(100.0,before+float(BERRY_RESTORE[id]))
	return a.energy>before
static func units(a:Dictionary)->int:
	return clampi(floori(float(a.get("energy",0))*UNIT+0.0001),0,MAX)
static func create()->Dictionary:
	return {"delay":0,"cooldowns":{}}
static func state(a:Dictionary)->Dictionary:
	var s:Dictionary=a.get("skill_clock",create()).duplicate(true)
	s.value=units(a)
	return s
static func ensure(a:Dictionary)->Dictionary:
	if not a.has("skill_clock"): a.skill_clock=create()
	return a.skill_clock
static func cooldown(a:Dictionary,move:String)->int:
	return int(a.get("skill_clock",{}).get("cooldowns",{}).get(move,0))
static func cost(move:String)->int:
	return int(COSTS.get(move,MAX+1))
# Discounts are restricted to ordinary direct damage casts; all shared
# material, field, combo and support budgets retain their existing price.
static func discountable(p:Dictionary)->bool:
	if p.get("base","") in ["COUNTER","MIRRORCOAT"] or Registry.COMBOS.has(p.get("base","")) or p.get("base","") in Registry.STATUS_CONTACT or Registry.DEBUFFS.has(p.get("base","")):return false
	if p.is_empty() or p.get("carrier","") not in ["body_contact","part_contact","line","ball","net","cloud"]:return false
	if not p.keys().all(func(k):return k in ["base","carrier","mix","payload"]):return false
	return not p.has("payload") or p.payload==[{"kind":"damage","share":100}]
static func trained_cost(move:String,control:int=0)->int:
	return cost(move)-floori(float(cost(move))*maxi(0,clampi(control,0,100)-39)/400.0)
static func output_allowed(p:Dictionary)->bool:
	if str(p.get("base","")).begins_with("CAPABILITY_PART_") and p.get("carrier")=="part_contact" and not p.has("formation"):
		return p.keys().all(func(k):return k in ["base","carrier","mix","output","payload","vm","condition","brace"])
	if p.has("formation"):return Formation.allowed(p) and not Formation.compile(p.formation).is_empty() and p.get("payload",[{"kind":"damage","share":100}])==[{"kind":"damage","share":100}]
	if p.get("base")!="CAPABILITY_CAST" or p.get("carrier") not in ["ball","line","net","cloud"]:return false
	if not p.keys().all(func(k):return k in ["base","carrier","mix","output","split","multi","payload","delivery","condition"]):return false
	if p.get("payload",[{"kind":"damage","share":100}])!=[{"kind":"damage","share":100}]:return false
	if not p.get("split",[]) is Array or not p.get("delivery",{}) is Dictionary:return false
	for lane in p.get("split",[]):
		if not lane is Dictionary or not lane.keys().all(func(k):return k in ["angle","share"]):return false
	var life:Dictionary=p.get("delivery",{})
	return life.is_empty() or life.get("mode")=="pulse" and not life.has("detach") and not life.has("targets")
static func output_percent(p:Dictionary)->int:
	return int(p.get("output",100))
static func brace_allowed(p:Dictionary)->bool:
	return p.get("carrier")=="part_contact" and str(p.get("base","")).begins_with("CAPABILITY_PART_") and p.keys().all(func(k):return k in ["base","carrier","mix","output","payload","vm","condition","brace"])
static func advanced_stage(p:Dictionary)->bool:
	return p.has("brace") or p.has("output") and brace_allowed(p)
static func stage_difficulty(p:Dictionary)->int:
	if not advanced_stage(p):return 0
	return 12+ceili(float(output_percent(p)-100)/5.0)+int(p.get("brace",0))/2+maxi(0,p.get("mix",{}).size()-1)*8+maxi(0,p.get("payload",[]).size()-1)*6+mini(20,p.get("vm",[]).size()*2)+(5 if p.has("condition") else 0)
static func price(move:String,control:int=0,p:Dictionary={})->int:
	var price_now:=ceili(float(trained_cost(move,control))*output_percent(p)/100.0)
	price_now+=Construct.surcharge(p)
	if move=="CAPABILITY_MORPH" and p.get("morph") is Dictionary:price_now+=absi(int(p.morph.get("factor",100))-100)*8+int(p.morph.get("duration",0))*12
	if move=="CAPABILITY_MORPH" and p.get("morph",{}).has("axes"):
		for axis in p.morph.axes:price_now+=absi(int(axis)-100)*8
	if move=="CAPABILITY_MORPH":
		for row in p.get("morph",{}).get("parts",{}).values():price_now+=int(row[0])*150+absi(int(row[1])-100)*8
		price_now+=int(p.get("morph",{}).get("replicas",0))*2100
	# Existing receipts retain their original price. New advanced stages
	# pay extra work for active bracing and simultaneous control.
	if advanced_stage(p):price_now+=ceili(float(cost(move))*(float(p.get("brace",0))+maxi(0,stage_difficulty(p)-12)*0.5)/100.0)
	return price_now
static func available(a:Dictionary,move:String,control:int=0,p:Dictionary={})->bool:
	return not a.is_egg and a.alive and a.hp>0 and COSTS.has(move) and cooldown(a,move)==0 and not recharging(a) and units(a)>=price(move,control,p)
static func recharging(a:Dictionary)->bool:
	for id in a.get("skill_clock",{}).get("cooldowns",{}):
		var recovery:int=Registry.MOTION.get(id,{}).get("recovery",27)
		if recovery>27 and cooldown(a,id)>int(COOLDOWNS[id])-recovery:return true
	return false
static func spend(a:Dictionary,move:String,control:int=0,p:Dictionary={})->Dictionary:
	if not available(a,move,control,p):return {}
	var paid_price:=price(move,control,p)
	var s:=ensure(a);var before:=units(a)
	NutritionSize.pay_energy(a,maxf(0.0,float(a.energy)-float(paid_price)/UNIT))
	s.delay=REGEN_DELAY;s.cooldowns[move]=COOLDOWNS[move]
	var d:Dictionary={"resource":"stamina-v1","stamina_before":before,"stamina_after":units(a),"stamina_cost":paid_price,"cooldown_ticks":COOLDOWNS[move]}
	if paid_price<cost(move):d.training_control=control
	return d
static func step(a:Dictionary,_phase:String="",_stunned:bool=false)->void:
	advance_clock(a,1)
static func advance_clock(a:Dictionary,steps:int)->void:
	if steps<=0:return
	if not a.has("skill_clock") or not a.alive or a.is_egg: return
	var s:Dictionary=a.skill_clock
	for id in s.cooldowns.keys():
		var left:=int(s.cooldowns[id])-steps
		if left<=0: s.cooldowns.erase(id)
		else: s.cooldowns[id]=left
	if int(s.delay)>0: s.delay=maxi(0,int(s.delay)-steps)
	# Only the ecology rest/sleep scheduler restores the unified SP.
	# Fixed-step time cannot refill it while the ecological actor is busy.
static func integer(n:Variant)->bool:
	return (n is int or n is float) and is_finite(float(n)) and n==floor(float(n))
static func valid_clock(s:Variant)->bool:
	if not s is Dictionary or not integer(s.get("delay")) or s.delay<0 or s.delay>REGEN_DELAY or not s.get("cooldowns") is Dictionary: return false
	for id in s.cooldowns:
		if not COOLDOWNS.has(id) or not integer(s.cooldowns[id]) or s.cooldowns[id]<1 or s.cooldowns[id]>COOLDOWNS[id]: return false
	return true
static func migrate(a:Dictionary)->bool:
	if not a.has("battle_stamina"): return not a.has("skill_clock")
	var old:Variant=a.battle_stamina
	if a.has("skill_clock") or a.is_egg or not valid_clock(old) or not integer(old.get("value")) or old.value<0 or old.value>MAX: return false
	a.energy=minf(float(a.energy),float(old.value)/UNIT)
	a.skill_clock={"delay":int(old.delay),"cooldowns":old.cooldowns.duplicate(true)}
	a.erase("battle_stamina")
	return true
static func valid(a:Dictionary)->bool:
	if a.has("battle_stamina"): return false
	if not a.has("skill_clock"): return true
	return not a.is_egg and valid_clock(a.skill_clock) and a.skill_clock.size()==2
static func valid_cost(d:Dictionary,move:String)->bool:
	if d.get("resource")!="stamina-v1" or not COSTS.has(move) or d.has("pp_before") or d.has("pp_after"): return false
	for k in ["stamina_before","stamina_after","stamina_cost","cooldown_ticks"]:
		if not integer(d.get(k)) or d[k]<0: return false
	var control:Variant=d.get("training_control",0)
	if not integer(control) or (d.has("training_control") and (control<40 or control>100 or not d.get("program") is Dictionary or d.program.get("base")!=move or not discountable(d.program) or d.has("copy_origin") or d.has("transform_origin"))):return false
	var raw:Variant=d.get("program",{})
	if not raw is Dictionary:return false
	var p:Dictionary=raw
	if p.has("brace") and (not integer(p.brace) or p.brace<10 or p.brace>60 or int(p.brace)%10!=0 or not brace_allowed(p) or control!=0 or d.has("copy_origin") or d.has("transform_origin")):return false
	if p.has("output") and (not integer(p.output) or p.output<125 or p.output>600 or int(p.output)%25!=0 or not output_allowed(p) or control!=0 or d.has("copy_origin") or d.has("transform_origin")):return false
	var paid_price:=price(move,int(control),p)
	return d.stamina_before<=MAX and d.stamina_before-d.stamina_after==paid_price and d.stamina_cost==paid_price and d.cooldown_ticks==COOLDOWNS[move]
static func proof_control(a:Dictionary,d:Dictionary)->bool:
	if not d.has("training_control"):return true
	var p:Dictionary=d.get("program",{})
	if p.get("mix",{}).is_empty():return false
	for t in p.mix:
		if int(a.get("energy_mastery",{}).get(t,{}).get("control",0))<int(d.training_control):return false
	return true
