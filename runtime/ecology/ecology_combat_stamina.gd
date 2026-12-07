extends RefCounted
const Registry=preload("res://runtime/ecology/ecology_skill_registry.gd")
## All life and combat actions share the actor's energy (0..100 SP).
## Only timing metadata persists here; state() is a read-only projection.
const MAX:=6000
const UNIT:=60.0
const REGEN_DELAY:=60
const COSTS=Registry.COSTS
const COOLDOWNS=Registry.COOLDOWNS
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
static func available(a:Dictionary,move:String)->bool:
	return not a.is_egg and a.alive and a.hp>0 and COSTS.has(move) and cooldown(a,move)==0 and units(a)>=cost(move)
static func spend(a:Dictionary,move:String)->Dictionary:
	if not available(a,move): return {}
	var s:=ensure(a); var before:=units(a)
	a.energy=maxf(0.0,float(a.energy)-float(cost(move))/UNIT)
	s.delay=REGEN_DELAY; s.cooldowns[move]=COOLDOWNS[move]
	return {"resource":"stamina-v1","stamina_before":before,"stamina_after":units(a),"stamina_cost":cost(move),"cooldown_ticks":COOLDOWNS[move]}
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
	return d.stamina_before<=MAX and d.stamina_before-d.stamina_after==COSTS[move] and d.stamina_cost==COSTS[move] and d.cooldown_ticks==COOLDOWNS[move]
