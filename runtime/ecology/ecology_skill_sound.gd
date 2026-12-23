extends RefCounted
## Native Showdown Growl/Screech stages; same acoustic reach as the existing
## perception system. Finite propagation, actual opponent position.
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Boost=preload("res://runtime/ecology/ecology_skill_boost.gd")
const BASE={"GROWL":{"ATTACK":1},"SCREECH":{"DEFENSE":2}}
const DURATION=240
const SPEED=6.0
const MAX_AGE=24
const RANGE=128.0
const OCCLUDED=56.0
static func active(s:Dictionary,m:Dictionary)->bool:
	return int(m.get("sound_debuff",{}).get("until",0))>int(s.rt.ticks)
static func stage(s:Dictionary,m:Dictionary,stat:String)->float:
	var p:Dictionary=m.get("sound_debuff",{})
	return (-float(p.get("stages",{}).get(stat,0))+float(p.get("cleared",{}).get(stat,0)))/100.0 if active(s,m) else 0.0
static func distribution(recipe:Dictionary,clear:bool)->Dictionary:
	var native:Dictionary=BASE.get(recipe.base,{})
	if native.is_empty(): return {}
	var result:Dictionary={}; var total:int=int(native.values()[0])
	for t in recipe.mix:
		var stat:String=str(native.keys()[0]) if t=="NORMAL" else str(Boost.CHANNEL.get(t,""))
		if stat=="": return {}
		var units:int=int(recipe.mix[t])*total
		result[stat]=int(result.get(stat,0))+(units if clear else floori(float(units)*0.5))
	return result
static func distance(w,a:Dictionary,b:Dictionary)->float:
	return Motor.point3(w,a).distance_to(Motor.point3(w,b))
static func clear(w,a:Dictionary,b:Dictionary)->bool:
	if a.has("underground") or b.has("underground"): return w.Caves.combat_visible(w,a,b)
	return w.Habitat.sight_clear(w,Motor.point3(w,a)+Vector3(0,0,8),Motor.point3(w,b)+Vector3(0,0,8))
static func can_hear(w,a:Dictionary,b:Dictionary)->bool:
	if w.Realtime.SpaceSkill.phased(w,b): return false
	if a.has("underground") or b.has("underground"): return clear(w,a,b) and distance(w,a,b)<=RANGE
	return distance(w,a,b)<=(RANGE if clear(w,a,b) else OCCLUDED)
static func apply(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->Dictionary:
	var receiver:Dictionary=s.rt.motors[b.uid]
	var age:int=m.age; var clear_path:=clear(w,a,b); var d:=distance(w,a,b)
	if not can_hear(w,a,b) or active(s,receiver) or age<1 or age>MAX_AGE or d>minf(float(age)*SPEED,RANGE if clear_path else OCCLUDED) or not Stamina.valid_cost(m.attack,m.attack.program.base): return {}
	var shield:Dictionary=w.Realtime.Program.EnvironmentSkill.side_witness(w,s,b.uid,"mist")
	if not shield.is_empty():return {}
	var record:Dictionary={"move":m.attack.program.base,"mix":m.attack.program.mix.duplicate(),"stages":distribution(m.attack.program,clear_path),"until":int(s.rt.ticks)+DURATION,"clear":clear_path,"age":age}
	receiver.sound_debuff=record.duplicate(true)
	return record
static func valid(p:Variant,tick:int)->bool:
	if p is Dictionary and p.has("cleared"):
		if not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_mask(p,1):return false
		p=p.duplicate(false);p.erase("cleared")
	if not p is Dictionary or p.size()!=6 or not BASE.has(p.get("move")) or not p.get("mix") is Dictionary or not p.get("stages") is Dictionary or not p.get("clear") is bool: return false
	if not Stamina.integer(p.get("age")) or p.age<1 or p.age>MAX_AGE or not Stamina.integer(p.get("until")) or p.until<1 or p.until>tick+DURATION: return false
	var total:=0
	for t in p.mix:
		if not Boost.CHANNEL.has(t) or not Stamina.integer(p.mix[t]) or p.mix[t]<5 or p.mix[t]>100 or int(p.mix[t])%5!=0: return false
		total+=int(p.mix[t])
	if total!=100: return false
	var expected:=distribution({"base":p.move,"mix":p.mix},p.clear)
	if p.stages.size()!=expected.size(): return false
	for k in expected:
		if p.stages.get(k)!=expected[k]: return false
	return true
static func valid_active(duels:Dictionary,events:Array)->bool:
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var expected:Dictionary={}
			for e in events:
				var d:Dictionary=e.data
				if e.kind=="z_power_released" and e.uid==uid and d.get("session")==s.id and d.has("stage_reset"):
					var reset:Dictionary=e.data.stage_reset
					if reset.has("parts"):
						var replay:Dictionary=preload("res://runtime/ecology/ecology_skill_secondary.gd").reset_replay(reset,int(e.data.tick))
						if replay.is_empty():return false
						expected=replay.parts.get("sound_debuff",{})
					else:expected={}
					continue
				if e.kind not in ["battle_action","skill_area_contact"] or d.get("session")!=s.id:continue
				if preload("res://runtime/ecology/ecology_skill_secondary.gd").resets(d,uid):expected={}
				if d.get("target")==uid and d.get("rt",{}).has("sound"):expected=d.rt.sound
			var p:Dictionary=m.get("sound_debuff",{})
			if int(expected.get("until",0))>int(s.rt.ticks) and expected!=p: return false
			if active(s,m) and p!=expected: return false
	return true
