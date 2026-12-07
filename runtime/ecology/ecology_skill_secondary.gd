extends RefCounted
## Native chances from pinned Showdown moves.ts. Mixtures spend only their
## native-type share on the secondary; no free extra effect from a branch.
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Data=preload("res://runtime/ecology/ecology_showdown_effect_data.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const NATIVE=Data.EFFECTS
const STATS=["ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]
const FLINCH=18
const DEFENSE=240
static func rule(move:String)->Dictionary:
	# Electroweb already owns a single finite net constraint. Never add a
	# second speed penalty for the very same effect.
	if move=="ELECTROWEB": return {}
	var spec:Dictionary=NATIVE.get(move,{})
	return spec if spec.get("effect","") in ["flinch","confusion","attack","defense","special_attack","special_defense","speed"] else {}
static func chance(recipe:Dictionary)->int:
	var spec:=rule(recipe.base)
	return 0 if spec.is_empty() else floori(float(spec.chance)*float(recipe.mix.get(spec.type,0))/100.0)
static func stage(s:Dictionary,m:Dictionary,stat:String)->float:
	if stat not in STATS: return 0.0
	var p:Dictionary=m.get("secondary_"+stat.to_lower(),{})
	return -float(p.get("stages",0)) if int(p.get("until",0))>int(s.rt.ticks) else 0.0
static func flinching(s:Dictionary,m:Dictionary)->bool:
	return int(m.get("flinch_until",0))>int(s.rt.ticks)
static func apply(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->Dictionary:
	var recipe:Dictionary=m.attack.get("program",{})
	var spec:=rule(str(recipe.get("base","")))
	if spec.is_empty() or not b.alive or b.hp<=0: return {}
	var c:=chance(recipe); var roll:int=w.rng.randi_range(1,100)
	var victim:Dictionary=s.rt.motors[b.uid]
	var p:Dictionary={"move":recipe.base,"roll":roll,"chance":c,"applied":roll<=c,"kind":spec.effect}
	if not p.applied: return p
	if spec.effect=="flinch":
		p.until=int(s.rt.ticks)+FLINCH; victim.flinch_until=p.until
	elif spec.effect=="confusion":
		p.before=int(victim.get("confusion_remaining",0))
		p.immune=w.Realtime.TransformSkill.ability(b)=="OWNTEMPO"
		p.after=p.before if p.before>0 or p.immune else w.rng.randi_range(Data.CONFUSION_MIN,Data.CONFUSION_MAX)
		if p.after>0: victim.confusion_remaining=p.after
	else:
		var prior:=int(-stage(s,victim,str(spec.effect).to_upper()))
		p.before=prior; p.after=mini(6,prior+1); p.until=int(s.rt.ticks)+DEFENSE
		victim["secondary_"+str(spec.effect)]={"stages":p.after,"until":p.until}
	return p
static func valid(p:Variant,recipe:Dictionary,tick:int)->bool:
	var spec:=rule(str(recipe.get("base","")))
	if not p is Dictionary or spec.is_empty() or p.get("move")!=recipe.base or p.get("kind")!=spec.effect or not p.get("applied") is bool: return false
	if not Stamina.integer(p.get("roll")) or p.roll<1 or p.roll>100 or not Stamina.integer(p.get("chance")) or p.chance!=chance(recipe) or p.applied!=(p.roll<=p.chance): return false
	if not p.applied: return p.size()==5
	if p.kind=="confusion":
		if p.size()!=8 or not p.get("immune") is bool or not Stamina.integer(p.get("before")) or not Stamina.integer(p.get("after")) or p.before<0 or p.before>Data.CONFUSION_MAX: return false
		return p.after==p.before if p.before>0 or p.immune else p.after>=Data.CONFUSION_MIN and p.after<=Data.CONFUSION_MAX
	if not Stamina.integer(p.get("until")): return false
	if p.kind=="flinch": return p.size()==6 and p.until==tick+FLINCH
	return p.size()==8 and p.until==tick+DEFENSE and Stamina.integer(p.get("before")) and Stamina.integer(p.get("after")) and p.before>=0 and p.before<=6 and p.after==mini(6,int(p.before)+1)
static func valid_motor(s:Dictionary,m:Dictionary)->bool:
	if m.has("flinch_until") and (not Stamina.integer(m.flinch_until) or m.flinch_until<1 or m.flinch_until>s.rt.ticks+FLINCH): return false
	if m.has("confusion_remaining") and (not Stamina.integer(m.confusion_remaining) or m.confusion_remaining<1 or m.confusion_remaining>Data.CONFUSION_MAX): return false
	for stat in STATS:
		var field: String="secondary_"+stat.to_lower()
		if not m.has(field): continue
		var p:Variant=m[field]
		if not p is Dictionary or p.size()!=2 or not Stamina.integer(p.get("stages")) or p.stages<1 or p.stages>6 or not Stamina.integer(p.get("until")) or p.until<1 or p.until>s.rt.ticks+DEFENSE: return false
	return true
## Scalar port of Showdown sim/battle-actions.ts getConfusionDamage.
static func confusion_damage(level:int,attack:float,defense:float,random:int)->int:
	var base:=floori(floorf(floorf(floorf(2.0*level/5.0+2.0)*Data.CONFUSION_POWER*attack)/maxf(1.0,defense))/50.0)+2
	return maxi(1,floori(float(base & 65535)*random/100.0))
## Port of Showdown data/conditions.ts onBeforeMove. Count down on a
## real release attempt, not on idle frames. Self-hit cancels the release
## before its SP is debited.
static func confusion_stalled(w,s:Dictionary,a:Dictionary,m:Dictionary)->bool:
	var before:int=int(m.get("confusion_remaining",0))
	if before<=0: return false
	var remaining:=before-1
	if remaining>0: m.confusion_remaining=remaining
	else: m.erase("confusion_remaining")
	var roll:int=w.rng.randi_range(1,100) if remaining>0 else 0
	var p:Dictionary={"session":s.id,"tick":int(s.rt.ticks),"before":before,"after":remaining,"roll":roll}
	var stalled:bool=remaining>0 and roll<=Data.CONFUSION_CHANCE
	if stalled:
		var attack:float=w.Realtime.effective_stat(w,a,"ATTACK")
		var defense:float=w.Realtime.effective_stat(w,a,"DEFENSE")
		var random:int=w.rng.randi_range(85,100)
		var amount:=confusion_damage(int(a.level),attack,defense,random)
		p.level=int(a.level); p.attack=attack; p.defense=defense; p.random=random; p.amount=amount; p.cap=Vitals.maximum(a)
		p.hp_before=float(a.hp)+float(a.hp_residual)
		w.Realtime.Items.damage_exact(w,a,amount)
		p.hp_after=float(a.hp)+float(a.hp_residual)
		if a.hp==0: w.Realtime.note_knockout(s)
	w.event("skill_confusion_attempt",a.uid,p)
	return stalled
static func valid_attempt(d:Dictionary)->bool:
	if not d.get("session") is String or not Stamina.integer(d.get("tick")) or d.tick<1 or d.tick>1500: return false
	for key in ["before","after","roll"]:
		if not Stamina.integer(d.get(key)): return false
	if d.before<1 or d.before>Data.CONFUSION_MAX or d.after!=d.before-1 or (d.roll!=0 if d.after==0 else d.roll<1 or d.roll>100): return false
	if d.after==0 or d.roll>Data.CONFUSION_CHANCE: return d.size()==5
	for key in ["level","random","amount","cap"]:
		if not Stamina.integer(d.get(key)): return false
	if d.size()!=13 or d.level<1 or d.level>100 or d.random<85 or d.random>100 or d.cap<1 or not Vitals.bounded(d.get("attack"),1,2000) or not Vitals.bounded(d.get("defense"),1,2000) or not Vitals.bounded(d.get("hp_before"),0,d.cap) or not Vitals.bounded(d.get("hp_after"),0,d.cap): return false
	return d.amount==confusion_damage(int(d.level),float(d.attack),float(d.defense),int(d.random)) and absf(float(d.hp_after)-maxf(0,float(d.hp_before)-float(d.amount)))<0.00001
static func valid_active(duels:Dictionary,events:Array)->bool:
	var history:Dictionary={}; var flinches:Dictionary={}; var confusion:Dictionary={}; var attempts:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="skill_confusion_attempt":
			if not valid_attempt(d): return false
			var key:String=d.session+"|"+e.uid
			if confusion.has(key) and confusion[key]!=d.before: return false
			if duels.has(d.session) and not confusion.has(key): return false
			if int(attempts.get(key,0))>=d.tick: return false
			attempts[key]=d.tick; confusion[key]=int(d.after)
			continue
		if e.kind!="battle_action" or not d.get("rt",{}).has("secondary"): continue
		var p:Dictionary=d.rt.secondary
		if not valid(p,d.program,int(d.rt.tick)) or d.damage<=0 or d.hp_after<=0: return false
		if not p.applied: continue
		var key:String=d.session+"|"+d.target
		if p.kind=="flinch": flinches[key]=p.until
		elif p.kind=="confusion":
			if confusion.has(key) and confusion[key]!=p.before: return false
			confusion[key]=int(p.after)
		else:
			key+="|"+p.kind
			var old:Dictionary=history.get(key,{})
			if not old.is_empty() and p.before!=(int(old.after) if old.until>d.rt.tick else 0): return false
			history[key]=p
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var key:String=s.id+"|"+uid
			var until:int=int(flinches.get(key,0))
			if int(m.get("flinch_until",0))!=until and (flinching(s,m) or until>s.rt.ticks): return false
			if int(m.get("confusion_remaining",0))!=int(confusion.get(key,0)): return false
			for stat in STATS:
				var p:Dictionary=history.get(key+"|"+stat.to_lower(),{})
				var expected:int=int(p.get("after",0)) if p.get("until",0)>s.rt.ticks else 0
				if int(-stage(s,m,stat))!=expected: return false
				if expected>0 and int(m["secondary_"+stat.to_lower()].until)!=int(p.until): return false
	return true
