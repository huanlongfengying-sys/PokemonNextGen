extends RefCounted
## Native chances from pinned Showdown moves.ts. Mixtures spend only their
## native-type share on the secondary; no free extra effect from a branch.
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Data=preload("res://runtime/ecology/ecology_showdown_effect_data.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const NATIVE=Data.EFFECTS
const DEBUFFS=preload("res://runtime/ecology/ecology_skill_registry.gd").DEBUFFS
const STATS=["ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED","ACCURACY","EVASION"]
const BASE_STATS=["ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]
const SELF_SWAP={"mode":"self_swap","axes":["ATTACK","DEFENSE"]}
const FLINCH=18
const DEFENSE=240
const TRAP_DURATION=150
const TRAP_INTERVAL=30
const RESTRICTION=180
const MODES=["taunt","disable","encore","torment","silence","heal_block"]
const FREE_RESTRICTIONS=["taunt","torment","silence","heal_block"]
static func rule(move:String)->Dictionary:
	# Electroweb already owns a single finite net constraint. Never add a
	# second speed penalty for the very same effect.
	if move=="ELECTROWEB": return {}
	if DEBUFFS.has(move):return DEBUFFS[move]
	var extra:Dictionary=preload("res://runtime/ecology/ecology_skill_registry.gd").EXTRA_SECONDARIES.get(move,{})
	if not extra.is_empty():return extra
	var spec:Dictionary=NATIVE.get(move,{})
	return spec if spec.get("effect","") in ["flinch","confusion","attack","defense","special_attack","special_defense","speed"] else {}
static func chance(recipe:Dictionary)->int:
	var spec:=rule(recipe.base)
	return 0 if spec.is_empty() else floori(float(spec.chance)*float(recipe.mix.get(spec.type,0))/100.0)
static func stage(s:Dictionary,m:Dictionary,stat:String)->float:
	if stat not in STATS: return 0.0
	var p:Dictionary=m.get("secondary_"+stat.to_lower(),{})
	return -float(p.get("stages",0)) if int(p.get("until",0))>int(s.rt.ticks) else 0.0
## Accuracy/evasion stages perturb the actual aim, never invalidate a
## geometric hit after contact. A positive net stage offsets adverse stages.
static func aim_spread(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->float:
	var own:Dictionary=s.rt.motors[a.uid];var foe:Dictionary=s.rt.motors[b.uid]
	var acc:float=w.Realtime.Boost.stage(s,own,"ACCURACY")+stage(s,own,"ACCURACY")
	var evade:float=w.Realtime.Boost.stage(s,foe,"EVASION")+stage(s,foe,"EVASION")
	if preload("res://runtime/ecology/ecology_skill_registry.gd").POWER_RULES.get(move)=="ignore_defense" or not w.Realtime.Program.EnvironmentSkill.active(s,"target:identified_ghost:"+b.uid).is_empty() or not w.Realtime.Program.EnvironmentSkill.active(s,"target:identified_dark:"+b.uid).is_empty():evade=minf(0.0,evade)
	var net:=clampf(acc-evade+(2.0 if w.Realtime.Program.EnvironmentSkill.gravity(s) else 0.0),-6.0,6.0)
	if not w.Realtime.Program.EnvironmentSkill.lock_grant(s,a.uid,b.uid).is_empty():return 0.0
	var weather:String=preload("res://runtime/ecology/ecology_skill_registry.gd").AIM_RULES.get(move,"")
	if weather!="" and w.Realtime.Program.EnvironmentSkill.weather(s)==weather:return 0.0
	if net>=0.0 and weather=="":return 0.0
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	if not row.is_empty() and int(row.get("accuracy",100))==0:return 0.0
	if weather!="":
		# Nominal accuracy becomes physical yaw uncertainty, never a post-contact veto.
		return deg_to_rad(65.0*(1.0-clampf(float(row.get("accuracy",100))/100.0,0.0,1.0)*3.0/(3.0+maxf(0.0,-net))))
	# 3/(3+|negative stage|) maps to bounded angular uncertainty.
	return deg_to_rad(65.0*(1.0-3.0/(3.0+absf(net)))) if net<0.0 else 0.0
static func on_user(move:String)->bool:
	return rule(move).get("recipient","target")=="self"
## Signed inverse stages preserve the legacy positive-is-debuff motor schema.
static func adjust(s:Dictionary,m:Dictionary,stat:String,delta:float)->Dictionary:
	var prior:=snappedf(-stage(s,m,stat.to_upper()),0.01)
	var after:=snappedf(clampf(prior-delta,-6.0,6.0),0.01)
	var until:=int(s.rt.ticks)+DEFENSE
	var key:="secondary_"+stat
	if after==0:m.erase(key)
	else:m[key]={"stages":after,"until":until}
	return {"before":prior,"after":after}
static func live(s:Dictionary,m:Dictionary)->bool:
	if m.has("base_stats") or int(m.get("native_trap",{}).get("until",0))>int(s.rt.ticks) or flinching(s,m):return true
	for p in m.get("restrictions",{}).values():
		if int(p.until)>int(s.rt.ticks):return true
	for stat in STATS:
		if stage(s,m,stat)!=0.0:return true
	return false
static func trapped(s:Dictionary,m:Dictionary)->bool:
	return int(m.get("native_trap",{}).get("until",0))>int(s.rt.ticks) and not rule(str(m.get("native_trap",{}).get("move",""))).get("escape_only",false)
static func escape_locked(w,s:Dictionary,uid:String)->bool:
	var m:Dictionary=s.get("rt",{}).get("motors",{}).get(uid,{})
	var p:Dictionary=m.get("native_trap",{})
	if int(p.get("until",0))>int(s.get("rt",{}).get("ticks",0)) and w.animals.has(p.get("source","")) and w.animals[p.source].hp>0:return true
	return not w.Realtime.Program.EnvironmentSkill.active(s,w.Realtime.Program.EnvironmentSkill.key("self","ingrain",uid)).is_empty()
static func trap_state(move:String,source:String,attack:int,tick:int)->Dictionary:
	return {"move":move,"source":source,"attack":attack,"start":tick,"until":tick+TRAP_DURATION}
static func same_trap(a:Dictionary,b:Dictionary)->bool:
	if a.size()!=b.size():return false
	for k in b:
		if not a.has(k):return false
		if k in ["attack","start","until"]:
			if not Stamina.integer(a[k]) or int(a[k])!=int(b[k]):return false
		elif a[k]!=b[k]:return false
	return true
static func valid_trap(s:Dictionary,p:Variant)->bool:
	return p is Dictionary and p.size()==5 and rule(str(p.get("move",""))).get("effect")=="trap" and p.get("source") in s.ids and Stamina.integer(p.get("attack")) and p.attack>0 and p.attack<=s.rt.launched and Stamina.integer(p.get("start")) and p.start>0 and p.start<=s.rt.ticks and p.get("until")==p.start+TRAP_DURATION
static func step_traps(w,s:Dictionary)->void:
	for uid in s.ids:
		var m:Dictionary=s.rt.motors[uid]
		var p:Dictionary=m.get("native_trap",{})
		if p.is_empty():continue
		var tick:int=s.rt.ticks
		var b:Dictionary=w.animals[uid]
		if tick>p.until or b.hp<=0 or not w.animals.has(p.source) or w.animals[p.source].hp<=0:
			m.erase("native_trap")
			w.event("skill_trap_ended",uid,{"session":s.id,"tick":tick,"trap":p})
			continue
		if not rule(p.move).get("escape_only",false) and tick>p.start and (tick-int(p.start))%TRAP_INTERVAL==0:
			var before:float=float(b.hp)+float(b.hp_residual)
			Vitals.harm(w,b,12.5)
			w.event("skill_trap_damage",uid,{"session":s.id,"tick":tick,"trap":p,"before":before,"after":float(b.hp)+float(b.hp_residual),"cap":Vitals.maximum(b)})
			if b.hp==0:w.Motor.knockout_air(w,b);w.Realtime.note_knockout(s)
static func flinching(s:Dictionary,m:Dictionary)->bool:
	return int(m.get("flinch_until",0))>int(s.rt.ticks)
static func last_action(w,s:Dictionary,uid:String)->Dictionary:
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i]
		if e.kind=="battle_action" and e.uid==uid and e.data.get("session")==s.id and e.data.has("rt") and not e.data.rt.get("branch_partial",false):return e.data
	return {}
static func restricted(s:Dictionary,uid:String,mode:String)->bool:
	return int(s.get("rt",{}).get("motors",{}).get(uid,{}).get("restrictions",{}).get(mode,{}).get("until",0))>int(s.get("rt",{}).get("ticks",0))
static func heal_blocked(w,a:Dictionary)->bool:
	return restricted(w.duels.get(w.duel_of(a.uid),{}),a.uid,"heal_block")
static func healing_move(move:String)->bool:
	var r=preload("res://runtime/ecology/ecology_skill_registry.gd")
	return r.FORMS.get(move)=="self_heal" or r.VITAL_EXCHANGE.get(move,0)>0.0 or r.DEBUFFS.get(move,{}).get("effect") in ["heal_target","strength_sap"] or r.FIELD_RULES.get(move,{}).get("kind") in ["heal_side","wish","swallow","aqua_ring","ingrain"]
static func allows(w,s:Dictionary,a:Dictionary,move:String)->bool:
	var restrictions:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("restrictions",{})
	for p in s.get("rt",{}).get("conditions",{}).values():
		if p.kind=="imprison" and p.until>s.rt.ticks and w.Realtime.Group.opposing(s,a.uid,p.source) and w.animals.has(p.source) and w.animals[p.source].hp>0 and w.animals[p.source].moves.any(func(slot):return slot.id==move):return false
	for mode in restrictions:
		var p:Dictionary=restrictions[mode]
		if int(p.until)<=int(s.rt.ticks):continue
		if mode=="disable" and move==p.locked or mode=="encore" and move!=p.locked:return false
		if mode=="heal_block" and healing_move(move):return false
		if mode=="torment" and last_action(w,s,a.uid).get("move")==move:return false
		if mode=="silence" and "Sound" in w.individual.catalog.get_record("moves",move).get("flags",[]):return false
		if mode=="taunt":
			if w.Realtime.Program.Capability.internal(move):
				if not w.Realtime.Program.Capability.ID==move and w.Realtime.Program.Capability.part_for(move)=="":return false
			elif int(w.individual.catalog.get_record("moves",move).get("category",2))==2:return false
	return true
static func restriction_state(p:Dictionary)->Dictionary:
	return {"move":p.move,"locked":p.locked,"serial":p.serial,"until":p.until}
static func same_restriction(a:Dictionary,b:Dictionary)->bool:
	return a.size()==b.size() and b.keys().all(func(k):return a.get(k)==b[k])
static func stage_number(x:Variant)->bool:
	return (x is float or x is int) and is_finite(float(x)) and absf(float(x))<=6.0 and absf(float(x)-snappedf(float(x),0.01))<0.000001
static func stage_vector(s:Dictionary,m:Dictionary)->Dictionary:
	var out:Dictionary={}
	for stat in STATS:
		out[stat]=snappedf(clampf(stage(s,m,stat)+preload("res://runtime/ecology/ecology_skill_boost.gd").stage(s,m,stat)+preload("res://runtime/ecology/ecology_skill_sound.gd").stage(s,m,stat),-6.0,6.0),0.01)
	return out
static func transfer_result(spec:Dictionary,own:Dictionary,other:Dictionary)->Array:
	var x:=own.duplicate();var y:=other.duplicate()
	for stat in spec.axes:
		x[stat]=other[stat]
		if spec.mode=="swap":y[stat]=own[stat]
	return [x,y]
static func write_vector(s:Dictionary,m:Dictionary,v:Dictionary)->void:
	reset_stages(m)
	for stat in STATS:
		if v[stat]!=0:m["secondary_"+stat.to_lower()]={"stages":-float(v[stat]),"until":int(s.rt.ticks)+DEFENSE}
static func transfer(s:Dictionary,a:Dictionary,b:Dictionary,spec:Dictionary)->Dictionary:
	var ma:Dictionary=s.rt.motors[a.uid];var mb:Dictionary=s.rt.motors[b.uid]
	var own:=stage_vector(s,ma);var other:=stage_vector(s,mb)
	var out:=transfer_result(spec,own,other)
	write_vector(s,ma,out[0])
	if spec.mode=="swap":write_vector(s,mb,out[1])
	return {"own":own,"other":other,"after":out[0],"target_after":out[1]}
static func valid_transfer(p:Variant,spec:Dictionary)->bool:
	if not p is Dictionary or p.size()!=4:return false
	for k in ["own","other","after","target_after"]:
		var row:Variant=p.get(k)
		if not row is Dictionary or row.size()!=STATS.size() or not STATS.all(func(stat):return stage_number(row.get(stat))):return false
	var out:=transfer_result(spec,p.own,p.other)
	return STATS.all(func(stat):return p.after[stat]==out[0][stat] and p.target_after[stat]==out[1][stat])
static func base_stat(w,a:Dictionary,stat:String,fallback:float)->float:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	return float(s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("base_stats",{}).get(stat,fallback))
static func base_vector(w,a:Dictionary)->Dictionary:
	var out:Dictionary={}
	var native:Dictionary=w.individual.stats(a)
	for stat in BASE_STATS:out[stat]=base_stat(w,a,stat,w.Realtime.TransformSkill.stat(a,stat,float(native[stat])))
	return out
static func base_result(spec:Dictionary,own:Dictionary,other:Dictionary)->Array:
	var x:=own.duplicate();var y:=other.duplicate()
	if spec.mode=="self_swap":
		x.ATTACK=own.DEFENSE;x.DEFENSE=own.ATTACK
		return [x,y]
	for stat in spec.axes:
		if spec.mode=="mean":
			x[stat]=floorf((float(own[stat])+float(other[stat]))/2.0);y[stat]=x[stat]
		else:x[stat]=other[stat];y[stat]=own[stat]
	return [x,y]
static func base_transfer(w,s:Dictionary,a:Dictionary,b:Dictionary,spec:Dictionary)->Dictionary:
	var own:=base_vector(w,a);var other:=base_vector(w,b);var out:=base_result(spec,own,other)
	s.rt.motors[a.uid].base_stats=out[0]
	if spec.mode!="self_swap":s.rt.motors[b.uid].base_stats=out[1]
	return {"own":own,"other":other,"after":out[0],"target_after":out[1]}
static func valid_base_vector(v:Variant)->bool:
	return v is Dictionary and v.size()==BASE_STATS.size() and BASE_STATS.all(func(stat):return Vitals.bounded(v.get(stat),1,10000) and Stamina.integer(v[stat]))
static func valid_base_transfer(p:Variant,spec:Dictionary)->bool:
	if not p is Dictionary or p.size()!=4:return false
	for k in ["own","other","after","target_after"]:
		if not valid_base_vector(p.get(k)):return false
	var out:=base_result(spec,p.own,p.other)
	return p.after==out[0] and p.target_after==out[1] and (spec.mode!="self_swap" or p.own==p.other)
static func remember_base(ledger:Dictionary,sid:String,uid:String,other:String,p:Dictionary,spec:Dictionary)->bool:
	if not valid_base_transfer(p,spec):return false
	for pair in [[uid,p.own,p.after],[other,p.other,p.target_after]]:
		var k:String=sid+"|"+pair[0]
		if ledger.has(k) and ledger[k]!=pair[1]:return false
	if spec.mode!="self_swap":ledger[sid+"|"+other]=p.target_after
	ledger[sid+"|"+uid]=p.after
	return true
static func hp_row(a:Dictionary)->Dictionary:
	return {"cap":Vitals.maximum(a),"before":float(a.hp)+float(a.hp_residual),"after":float(a.hp)+float(a.hp_residual)}
static func set_hp(a:Dictionary,row:Dictionary,value:float)->void:
	Vitals.change(a,(value-float(row.before))*100.0/float(row.cap))
	row.after=float(a.hp)+float(a.hp_residual)
static func share_hp(a:Dictionary,b:Dictionary)->Dictionary:
	var x:=hp_row(a);var y:=hp_row(b);var average:=floorf((float(x.before)+float(y.before))*0.5)
	set_hp(a,x,minf(float(x.cap),maxf(1.0,average)));set_hp(b,y,minf(float(y.cap),maxf(1.0,average)))
	return {"own":x,"other":y}
static func valid_hp_row(p:Variant)->bool:
	return p is Dictionary and p.size()==3 and Stamina.integer(p.get("cap")) and p.cap>0 and Vitals.bounded(p.get("before"),0.000001,p.cap) and Vitals.bounded(p.get("after"),0.000001,p.cap)
static func valid_hp_share(p:Variant)->bool:
	if not p is Dictionary or p.size()!=2 or not valid_hp_row(p.get("own")) or not valid_hp_row(p.get("other")):return false
	var average:=floorf((float(p.own.before)+float(p.other.before))*0.5)
	return absf(float(p.own.after)-minf(float(p.own.cap),maxf(1.0,average)))<0.00001 and absf(float(p.other.after)-minf(float(p.other.cap),maxf(1.0,average)))<0.00001
static func reset_stages(m:Dictionary)->void:
	m.erase("body_boost");m.erase("sound_debuff")
	for stat in STATS:m.erase("secondary_"+stat.to_lower())
static func resets(d:Dictionary,uid:String)->bool:
	var r:Dictionary=d.get("rt",{})
	var p:Dictionary=r.get("secondary",{})
	if p.get("kind")=="stage_transfer" and p.get("applied",false):
		return p.get("source")==uid or d.get("target")==uid and rule(d.move).mode=="swap"
	if r.get("field_condition",{}).get("kind")=="belly_drum" and r.field_condition.source==uid:return true
	return r.get("field_condition",{}).get("kind")=="reset_stages" or r.get("secondary",{}).get("kind")=="reset_stages" and r.secondary.get("applied",false) and d.get("target")==uid
static func confuse(w,b:Dictionary,victim:Dictionary)->Dictionary:
	var before:int=int(victim.get("confusion_remaining",0))
	var immune:bool=w.Realtime.TransformSkill.ability(b)=="OWNTEMPO"
	var after:int=before if before>0 or immune else w.rng.randi_range(Data.CONFUSION_MIN,Data.CONFUSION_MAX)
	if after>0:victim.confusion_remaining=after
	return {"before":before,"after":after,"immune":immune}
static func valid_confusion(p:Variant)->bool:
	if not p is Dictionary or p.size()!=3 or not p.get("immune") is bool or not Stamina.integer(p.get("before")) or not Stamina.integer(p.get("after")) or p.before<0 or p.before>Data.CONFUSION_MAX:return false
	return p.after==p.before if p.before>0 or p.immune else p.after>=Data.CONFUSION_MIN and p.after<=Data.CONFUSION_MAX
static func recent_change(w,s:Dictionary,uid:String,raised:bool)->bool:
	if s.is_empty():return false
	for event in w.recent_events("battle_action"):
		var d:Dictionary=event.data
		if d.get("session")!=s.id or int(s.rt.ticks)-int(d.get("rt",{}).get("tick",-9999))>180:continue
		var p:Dictionary=d.rt.get("secondary",{})
		if p.get("applied",false) and (event.uid if on_user(d.move) else d.target)==uid:
			var changes:Dictionary=p.get("changes",{})
			if p.has("before") and p.has("after") and p.kind in ["attack","defense","special_attack","special_defense","speed","accuracy","evasion"]:changes={p.kind:p}
			for change in changes.values():
				if float(change.after)<float(change.before) if raised else float(change.after)>float(change.before):return true
		var f:Dictionary=d.rt.get("field_condition",{})
		for r in f.get("support",[]):
			if r.get("uid")!=uid:continue
			for change in r.get("changes",{}).values():
				if float(change.after)<float(change.before) if raised else float(change.after)>float(change.before):return true
	return false
static func can_attract(w,a:Dictionary,b:Dictionary)->bool:
	return a.gender in ["MALE","FEMALE"] and b.gender in ["MALE","FEMALE"] and a.gender!=b.gender and w.Realtime.TransformSkill.ability(b)!="OBLIVIOUS"
static func apply(w,s:Dictionary,a:Dictionary,b:Dictionary,m:Dictionary)->Dictionary:
	var recipe:Dictionary=m.attack.get("program",{})
	var spec:=rule(str(recipe.get("base","")))
	if spec.is_empty():return {}
	var self_target:bool=spec.get("recipient","target")=="self"
	var recipient:Dictionary=a if self_target else b
	if not recipient.alive or recipient.hp<=0:return {}
	var c:=chance(recipe); var roll:int=w.rng.randi_range(1,100)
	var victim:Dictionary=s.rt.motors[recipient.uid]
	var p:Dictionary={"move":recipe.base,"roll":roll,"chance":c,"applied":roll<=c,"kind":spec.effect}
	if spec.effect=="restriction":
		var prior:=last_action(w,s,recipient.uid) if spec.mode not in FREE_RESTRICTIONS else {}
		p.locked=prior.get("move","");p.serial=int(prior.get("serial",0))
		p.applied=p.applied and (spec.mode in FREE_RESTRICTIONS or not prior.is_empty())
		p.until=int(s.rt.ticks)+RESTRICTION
		if p.applied:
			if not victim.has("restrictions"):victim.restrictions={}
			victim.restrictions[spec.mode]=restriction_state(p)
		return p
	if p.applied and not self_target and (spec.effect in ["attack","defense","special_attack","special_defense","speed","accuracy","evasion"] or spec.effect=="stages" and spec.deltas.values().all(func(x):return x<0)):
		var shield:Dictionary=w.Realtime.Program.EnvironmentSkill.side_witness(w,s,recipient.uid,"mist")
		if not shield.is_empty():p.applied=false;p.field_guard=shield;return p
	if spec.has("trigger"):
		match spec.trigger:
			"ko":p.triggered=b.hp<=0
			"attract":p.triggered=can_attract(w,a,b)
			"poison":p.triggered=b.status in ["POISON","TOXIC"]
			"raised":p.triggered=recent_change(w,s,b.uid,true)
		p.applied=p.applied and p.triggered
	if not p.applied: return p
	if spec.effect=="force_exit":
		var blocked:bool=w.Realtime.TransformSkill.ability(b)=="SUCTIONCUPS" or not w.Realtime.Program.EnvironmentSkill.active(s,w.Realtime.Program.EnvironmentSkill.key("self","ingrain",b.uid)).is_empty()
		p.blocked=blocked or b.get("custody","")=="trainer" or not w.Defense.grounded(b) or s.has("predator") or s.has("defender") or s.has("bird_conflict") or s.get("group",false) and not w.Realtime.Group.mergeable(s)
		p.applied=not p.blocked
	elif spec.effect=="spite":
		var last:=last_action(w,s,b.uid)
		var prior_move:String=last.get("move","")
		var pp:int=w.individual.catalog.get_record("moves",prior_move).get("total_pp",0)
		p.prior=prior_move;p.serial=int(last.get("serial",0));p.pp=pp
		p.before=float(b.energy)
		if pp>0:w.NutritionSize.pay_energy(b,maxf(0.0,float(b.energy)-100.0*float(spec.get("pp_loss",4))/float(pp)))
		p.after=float(b.energy);p.applied=pp>0 and p.after<p.before
	elif spec.effect=="base_transfer":
		p.source=a.uid;p.transfer=base_transfer(w,s,a,b,spec)
	elif spec.effect=="vital_share":
		p.vital=share_hp(a,b)
	elif spec.effect=="strength_sap":
		var attack:float=w.Realtime.effective_stat(w,b,"ATTACK")
		p.attack=attack;p.hp=hp_row(a);p.change=adjust(s,victim,"attack",-1)
		set_hp(a,p.hp,minf(float(p.hp.cap),float(p.hp.before)+attack))
		p.until=int(s.rt.ticks)+DEFENSE
	elif spec.effect=="stage_transfer":
		p.source=a.uid;p.transfer=transfer(s,a,b,spec)
	elif spec.effect=="target_condition":
		p.condition=w.Realtime.Program.EnvironmentSkill.target_offer(w,s,a,b,recipe.base,int(m.attack.id));p.applied=not p.condition.is_empty()
	elif spec.effect=="heal_target":
		if heal_blocked(w,b):p.applied=false;return p
		p.healing=w.Realtime.Recovery.support(b,0.5*float(recipe.mix.get(spec.type,0))/100.0)
		p.applied=p.healing.after>p.healing.before
	elif spec.effect=="status_transfer":
		var old_status:String=a.status
		var duration:int=a.status_turns
		var status_owner=w.Realtime.StatusSkill
		var types:Array=w.Realtime.TransformSkill.types(w,b)
		var ability:String=w.Realtime.TransformSkill.ability(b)
		var item:String=w.Realtime.Items.active_item(w,b)
		var guard:Dictionary=w.Realtime.Program.EnvironmentSkill.status_guard(w,b,old_status)
		p.applied=b.status=="NONE" and old_status in ["BURN","POISON","TOXIC","PARALYSIS"] and duration>0 and guard.is_empty() and not status_owner.immune(old_status,recipe.base,types,ability,item)
		p.transfer={"status":old_status,"turns":duration,"target_before":b.status,"types":types.duplicate(),"ability":ability,"item":item,"guard":guard}
		if p.applied:
			b.status=old_status;b.status_turns=duration;a.status="NONE";a.status_turns=0
	elif spec.effect=="trait":
		if not w.Realtime.TransformSkill.trait_permits(s,a,b):return {}
		p.trait=w.Realtime.TransformSkill.trait_apply(w,s,a,b,spec,recipe.base,int(m.attack.id))
		p.applied=p.trait.changed
	elif spec.effect=="item_swap":
		p.merge(w.Realtime.Items.swap(a,b,w,spec.get("gift",false)))
		p.applied=p.swapped
	elif spec.effect=="reset_stages":reset_stages(victim)
	elif spec.effect=="trap":
		p.until=int(s.rt.ticks)+TRAP_DURATION
		victim.native_trap=trap_state(recipe.base,a.uid,int(m.attack.id),int(s.rt.ticks))
	elif spec.effect=="flinch":
		p.until=int(s.rt.ticks)+FLINCH; victim.flinch_until=p.until
	elif spec.effect=="confusion":
		p.merge(confuse(w,b,victim))
	elif spec.effect=="stages":
		p.changes={}
		p.until=int(s.rt.ticks)+DEFENSE
		for stat in spec.deltas:
			p.changes[stat]=adjust(s,victim,stat,int(spec.deltas[stat]))
		if spec.get("confusion",false):p.confusion=confuse(w,recipient,victim)
		if spec.get("cleanup",false):
			p.cleanup={"trap":victim.get("native_trap",{}).duplicate(true),"net":int(victim.get("net_until",0)),"fields":w.Realtime.Program.EnvironmentSkill.clear_bindings(w,s,recipient)}
			victim.erase("native_trap");victim.erase("net_until");victim.erase("net_material")
	else:
		var change:=adjust(s,victim,str(spec.effect),-int(spec.get("stages",1)))
		p.merge(change)
		p.until=int(s.rt.ticks)+DEFENSE
	return p
static func valid(p:Variant,recipe:Dictionary,tick:int)->bool:
	var spec:=rule(str(recipe.get("base","")))
	if not p is Dictionary or spec.is_empty() or p.get("move")!=recipe.base or p.get("kind")!=spec.effect or not p.get("applied") is bool: return false
	if not Stamina.integer(p.get("roll")) or p.roll<1 or p.roll>100 or not Stamina.integer(p.get("chance")) or p.chance!=chance(recipe) or (p.kind not in ["restriction","item_swap","trait","heal_target","target_condition","spite","force_exit","status_transfer"] and p.applied!=(p.roll<=p.chance and not p.has("field_guard") and p.get("triggered",true))): return false
	if p.has("field_guard"):
		return p.size()==6 and p.roll<=p.chance and not p.applied and not on_user(recipe.base) and (spec.effect in ["attack","defense","special_attack","special_defense","speed","accuracy","evasion"] or spec.effect=="stages" and spec.deltas.values().all(func(x):return x<0)) and preload("res://runtime/ecology/ecology_skill_environment.gd").valid_guard(p.field_guard,"mist")
	if spec.has("trigger"):
		if not p.get("triggered") is bool:return false
	elif p.has("triggered"):return false
	if p.kind=="status_transfer":
		if p.roll>p.chance:return p.size()==5 and not p.applied
		var q:Variant=p.get("transfer")
		if not q is Dictionary or q.size()!=7 or not q.get("status") is String or not q.get("target_before") is String or not Stamina.integer(q.get("turns")) or q.turns<0 or q.turns>12 or not q.get("types") is Array or not q.get("ability") is String or not q.get("item") is String or not q.get("guard") is Dictionary:return false
		var st=preload("res://runtime/ecology/ecology_skill_status.gd")
		return p.applied==(q.target_before=="NONE" and q.status in ["BURN","POISON","TOXIC","PARALYSIS"] and q.turns>0 and q.guard.is_empty() and not st.immune(q.status,recipe.base,q.types,q.ability,q.item))
	if p.kind=="force_exit":
		if p.roll>p.chance:return p.size()==5 and not p.applied
		return p.size()==6 and p.get("blocked") is bool and p.applied==not p.blocked
	if p.kind=="spite":
		if p.roll>p.chance:return p.size()==5 and not p.applied
		if p.size()!=10 or not p.get("prior") is String or not Stamina.integer(p.get("serial")) or not Stamina.integer(p.get("pp")) or p.pp<0 or p.pp>64 or not Vitals.bounded(p.get("before"),0,100) or not Vitals.bounded(p.get("after"),0,100):return false
		return absf(float(p.after)-(maxf(0.0,float(p.before)-100.0*float(spec.get("pp_loss",4))/float(p.pp)) if p.pp>0 else float(p.before)))<0.000001 and p.applied==(p.after<p.before)
	if p.kind=="base_transfer":
		return p.size()==7 and p.get("source") is String and valid_base_transfer(p.get("transfer"),spec) if p.applied else p.size()==5
	if p.kind=="vital_share":return p.size()==6 and valid_hp_share(p.get("vital")) if p.applied else p.size()==5
	if p.kind=="strength_sap":
		return p.size()==9 and Vitals.bounded(p.get("attack"),1,10000) and valid_hp_row(p.get("hp")) and valid_delta(p.get("change"),-1) and p.get("until")==tick+DEFENSE and absf(float(p.hp.after)-minf(float(p.hp.cap),float(p.hp.before)+float(p.attack)))<0.00001 if p.applied else p.size()==5
	if p.kind=="stage_transfer":
		return p.size()==7 and p.get("source") is String and valid_transfer(p.get("transfer"),spec) if p.applied else p.size()==5
	if p.kind=="target_condition":
		if p.roll>p.chance:return p.size()==5 and not p.applied
		return p.size()==6 and p.get("condition") is Dictionary and p.applied==not p.condition.is_empty() and (not p.applied or preload("res://runtime/ecology/ecology_skill_environment.gd").valid_target_state(p.condition) and p.condition.start==tick and p.condition.move==recipe.base)
	if p.kind=="heal_target":
		if p.roll>p.chance:return p.size()==5 and not p.applied
		return p.size()==6 and preload("res://runtime/ecology/ecology_skill_recovery.gd").valid_support(p.get("healing"),0.5*float(recipe.mix.get(spec.type,0))/100.0) and p.applied==(p.healing.after>p.healing.before)
	if p.kind in ["trait","item_swap"] and p.roll>p.chance:return p.size()==5 and not p.applied
	if p.kind=="trait":return p.size()==6 and p.get("trait") is Dictionary and preload("res://runtime/ecology/ecology_skill_transform.gd").valid_trait_receipt(p.trait,spec) and p.applied==(p.roll<=p.chance and p.trait.changed)
	if p.kind=="item_swap":return p.size()==10 and p.applied==(p.roll<=p.chance and p.get("swapped",false)) and (preload("res://runtime/ecology/ecology_skill_items.gd").valid_swap(p,spec.get("gift",false)) if p.roll<=p.chance else false)
	if p.kind=="restriction":
		if p.size()!=8 or not p.get("locked") is String or not Stamina.integer(p.get("serial")) or p.serial<0 or p.get("until")!=tick+RESTRICTION or (p.locked=="")!=(p.serial==0):return false
		if spec.mode in FREE_RESTRICTIONS and p.serial!=0:return false
		return p.applied==(p.roll<=p.chance and (spec.mode in FREE_RESTRICTIONS or p.serial>0))
	if not p.applied or p.kind=="reset_stages": return p.size()==5+int(p.has("triggered"))
	if p.kind=="confusion":
		if p.size()!=8+int(p.has("triggered")) or not p.get("immune") is bool or not Stamina.integer(p.get("before")) or not Stamina.integer(p.get("after")) or p.before<0 or p.before>Data.CONFUSION_MAX: return false
		return p.after==p.before if p.before>0 or p.immune else p.after>=Data.CONFUSION_MIN and p.after<=Data.CONFUSION_MAX
	if not Stamina.integer(p.get("until")): return false
	if p.kind=="trap":return p.size()==6 and p.until==tick+TRAP_DURATION
	if p.kind=="flinch": return p.size()==6 and p.until==tick+FLINCH
	if p.kind=="stages":
		if p.size()!=7+int(spec.get("confusion",false))+int(p.has("triggered"))+int(spec.get("cleanup",false)) or p.until!=tick+DEFENSE or not p.get("changes") is Dictionary or p.changes.size()!=spec.deltas.size():return false
		if spec.get("cleanup",false):
			var c:Variant=p.get("cleanup")
			if not c is Dictionary or c.size()!=3 or not c.get("trap") is Dictionary or not Stamina.integer(c.get("net")) or c.net<0 or c.net>tick+120 or not c.get("fields") is Array:return false
			if not c.trap.is_empty() and (rule(c.trap.get("move","")).get("effect")!="trap" or c.trap.get("until",0)<tick or c.trap.get("start",tick)>=tick):return false
		for stat in spec.deltas:
			if not valid_delta(p.changes.get(stat),int(spec.deltas[stat])):return false
		return valid_confusion(p.get("confusion")) if spec.get("confusion",false) else not p.has("confusion")
	return p.size()==8 and p.until==tick+DEFENSE and valid_delta({"before":p.get("before"),"after":p.get("after")},-int(spec.get("stages",1)))
static func valid_delta(p:Variant,delta:float)->bool:
	return p is Dictionary and p.size()==2 and stage_number(p.get("before")) and stage_number(p.get("after")) and absf(float(p.after)-clampf(float(p.before)-delta,-6.0,6.0))<0.000001
static func valid_action(d:Dictionary)->bool:
	var p:Variant=d.get("rt",{}).get("secondary")
	if not p is Dictionary or not d.get("program") is Dictionary or not valid(p,d.program,int(d.rt.tick)):return false
	if p.kind=="target_condition" and p.applied and ((not d.rt.has("magic_coat") and p.condition.target!=d.target) or p.condition.attack!=d.rt.attack):return false
	if p.kind=="vital_share" and p.applied:return d.rt.reason=="contact" and d.damage==0 and d.effect=="debuff" and d.hp_before==ceili(float(p.vital.other.before)) and d.hp_after==ceili(float(p.vital.other.after))
	if p.kind=="heal_target":return d.rt.reason=="contact" and d.damage==0 and d.effect==("heal" if p.applied else "miss") and (not p.has("healing") and d.hp_after==d.hp_before or p.has("healing") and d.hp_before==ceili(float(p.healing.before)) and d.hp_after==ceili(float(p.healing.after)))
	if d.move=="SCALESHOT" and on_user(d.move) and d.get("combo_damage",0)>0:return d.effect=="combo"
	if p.has("triggered") and rule(d.move).get("trigger")=="ko" and p.triggered!=(d.get("hp_after",0)<=0):return false
	if d.get("hp_after",0)<=0 and not on_user(d.move):return false
	return d.get("damage",0)>0 and d.rt.reason=="contact" or DEBUFFS.has(d.move) and d.rt.reason=="contact" and d.get("effect")==("debuff" if p.applied else "miss")
static func valid_motor(s:Dictionary,m:Dictionary)->bool:
	if m.has("base_stats") and not valid_base_vector(m.base_stats):return false
	if m.has("native_trap") and not valid_trap(s,m.native_trap):return false
	if m.has("restrictions"):
		if not m.restrictions is Dictionary:return false
		for mode in m.restrictions:
			var p:Variant=m.restrictions[mode]
			if mode not in MODES or not p is Dictionary or p.size()!=4 or rule(str(p.get("move",""))).get("mode")!=mode or not p.get("locked") is String or not Stamina.integer(p.get("serial")) or p.serial<0 or (p.serial==0)!=(p.locked=="") or not Stamina.integer(p.get("until")) or p.until<1 or p.until>s.rt.ticks+RESTRICTION:return false
	if m.has("perception"):
		var p:Variant=m.perception
		if not p is Dictionary or p.size()!=4+int(p.has("identity"))+int(p.has("mind"))+int(p.has("imprint")) or p.get("source") not in s.ids:return false
		for k in ["turn","mask","until"]:
			if not Stamina.integer(p.get(k)) or p[k]<0:return false
		for k in ["identity","mind","imprint"]:
			if p.has(k) and (not Stamina.integer(p[k]) or p[k]<1):return false
		var total:int=int(p.turn)+int(p.mask)+int(p.get("identity",0))+int(p.get("mind",0))+int(p.get("imprint",0))
		if total<1 or total>100 or p.until<1 or p.until>int(s.rt.ticks)+240:return false
	if m.has("flinch_until") and (not Stamina.integer(m.flinch_until) or m.flinch_until<1 or m.flinch_until>s.rt.ticks+FLINCH): return false
	if m.has("confusion_remaining") and (not Stamina.integer(m.confusion_remaining) or m.confusion_remaining<1 or m.confusion_remaining>Data.CONFUSION_MAX): return false
	for stat in STATS:
		var field: String="secondary_"+stat.to_lower()
		if not m.has(field): continue
		var p:Variant=m[field]
		if not p is Dictionary or p.size()!=2 or not stage_number(p.get("stages")) or p.stages==0 or absf(float(p.stages))>6.0 or not Stamina.integer(p.get("until")) or p.until<1 or p.until>s.rt.ticks+DEFENSE: return false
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
	var boosts:Dictionary={};var sounds:Dictionary={};var perceptions:Dictionary={};var traps:Dictionary={};var trap_pulses:Dictionary={};var restricted:Dictionary={};var actions:Dictionary={};var bases:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="skill_switch_replacement":
			var p:Dictionary=d.get("field",{});var prior:Dictionary=actions.get(d.previous+"|"+d.source,{})
			if not preload("res://runtime/ecology/ecology_skill_environment.gd").valid_state(p) or not preload("res://runtime/ecology/ecology_skill_environment.gd").same(prior.get("rt",{}).get("field_condition",{}),p) or p.support[0].replacement!=e.uid:return false
			if p.kind=="switch_pass":
				for stat in STATS:history[d.session+"|"+e.uid+"|"+stat.to_lower()]={"after":-float(p.support[0].vector[stat]),"until":DEFENSE}
		if e.kind=="battle_action" and d.get("rt",{}).has("payload_perception"):
			perceptions[d.session+"|"+d.target]=d.rt.payload_perception
		if e.kind in ["skill_trap_damage","skill_trap_ended"]:
			var p:Variant=d.get("trap")
			if not p is Dictionary or p.size()!=5 or rule(str(p.get("move",""))).get("effect")!="trap" or not Stamina.integer(p.get("start")) or not Stamina.integer(p.get("attack")) or p.get("until")!=p.start+TRAP_DURATION or not Stamina.integer(d.get("tick")) or d.tick<=p.start or not d.get("session") is String:return false
			var key:String=d.session+"|"+e.uid
			if traps.has(key) and not same_trap(traps[key],p):return false
			if e.kind=="skill_trap_ended":
				traps.erase(key);continue
			if rule(p.move).get("escape_only",false) or d.tick>p.until or (int(d.tick)-int(p.start))%TRAP_INTERVAL!=0 or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap) or absf(float(d.after)-maxf(0.0,float(d.before)-float(d.cap)/8.0))>0.00001:return false
			var pulse_key:String=key+"|"+str(p.attack)
			if int(trap_pulses.get(pulse_key,0))>=d.tick:return false
			trap_pulses[pulse_key]=d.tick
			continue
		if e.kind=="rt_move_released" and d.has("release_stages"):
			var stat:="defense" if d.move=="SKULLBASH" else "special_attack"
			if d.move not in ["SKULLBASH","METEORBEAM"] or d.release_stages.size()!=1 or not valid_delta(d.release_stages.get(stat),1):return false
			var k:String=d.session+"|"+e.uid+"|"+stat
			var old:Dictionary=history.get(k,{})
			var change:Dictionary=d.release_stages[stat]
			if not old.is_empty() and change.before!=(float(old.after) if old.until>d.tick else 0.0):return false
			history[k]={"after":change.after,"until":int(d.tick)+DEFENSE}
		if e.kind=="rt_move_released" and d.has("stock_spent"):
			var k:String=d.session+"|"+e.uid
			for stat in d.stock_spent:
				var h:Dictionary=history.get(k+"|"+stat,{})
				var change:Dictionary=d.stock_spent[stat]
				if not h.is_empty() and absf(float(change.before)-(float(h.after) if h.until>d.tick else 0.0))>0.000001:return false
				history[k+"|"+stat]={"after":change.after,"until":int(d.tick)+DEFENSE}
		if e.kind=="skill_confusion_attempt":
			if not valid_attempt(d): return false
			var key:String=d.session+"|"+e.uid
			if confusion.has(key) and confusion[key]!=d.before: return false
			if duels.has(d.session) and not confusion.has(key): return false
			if int(attempts.get(key,0))>=d.tick: return false
			attempts[key]=d.tick; confusion[key]=int(d.after)
			continue
		if e.kind=="battle_action" and d.has("rt") and not d.rt.get("branch_partial",false):
			if d.rt.has("combo_confusion"):
				var q:Dictionary=d.rt.combo_confusion
				var k:String=d.session+"|"+e.uid
				if d.move not in preload("res://runtime/ecology/ecology_skill_combo.gd").RAMPAGE or not valid_confusion(q) or confusion.get(k,0)!=q.before:return false
				confusion[k]=int(q.after)
			actions[d.session+"|"+e.uid]=d
			var field:Dictionary=d.rt.get("field_condition",{})
			var actor_key:String=d.session+"|"+e.uid
			if d.rt.has("boost"):boosts[actor_key]=d.rt.boost
			elif d.rt.has("payload_fortify"):boosts[actor_key]=d.rt.payload_fortify
			if d.rt.has("sound"):sounds[d.session+"|"+d.target]=d.rt.sound
			if field.get("kind")=="reset_stages":
				for ledger in [boosts,sounds]:
					for k in ledger.keys():
						if k.begins_with(d.session+"|"):ledger.erase(k)
			if field.get("kind") in ["howl","magnetic_flux","charge","curl","acupressure","stockpile","curse","coaching","aromatic_mist","rototiller","autotomize"]:
				if not preload("res://runtime/ecology/ecology_skill_environment.gd").valid_support(field):return false
				for row in field.support:
					if not row.has("changes"):continue
					for stat in row.changes:
						var k:String=d.session+"|"+row.uid+"|"+stat
						var old:Dictionary=history.get(k,{})
						var change:Dictionary=row.changes[stat]
						if not old.is_empty() and change.before!=(float(old.after) if old.until>d.rt.tick else 0.0):return false
						history[k]={"after":change.after,"until":int(d.rt.tick)+DEFENSE}
			if field.get("kind")=="base_self_swap":
				if not remember_base(bases,d.session,e.uid,e.uid,field.support[0].transfer,SELF_SWAP):return false
			if field.get("kind")=="belly_drum":
				var r:Dictionary=field.support[0]
				boosts.erase(actor_key);sounds.erase(actor_key)
				for stat in STATS:history[actor_key+"|"+stat.to_lower()]={"after":-float(r.vector[stat]),"until":int(d.rt.tick)+DEFENSE}
			if d.rt.get("field_condition",{}).get("kind")=="reset_stages":
				for k in history.keys():
					if k.begins_with(d.session+"|"):history.erase(k)
		if e.kind not in ["battle_action","skill_area_contact"] or not d.get("rt",{}).has("secondary"): continue
		var p:Dictionary=d.rt.secondary
		if not valid_action(d):return false
		if d.rt.has("magic_coat"):
			var original:String=e.uid
			e=e.duplicate(false);d=d.duplicate(false)
			e.uid=d.target;d.target=original
		if p.kind=="spite":
			var previous:Dictionary=actions.get(d.session+"|"+d.target,{})
			if p.get("serial",0)!=previous.get("serial",0) or p.get("prior","")!=previous.get("move",""):return false
			continue
		if p.kind=="restriction":
			var mode:String=rule(d.move).mode
			var k:String=d.session+"|"+d.target
			var previous:Dictionary=actions.get(k,{})
			if mode not in FREE_RESTRICTIONS and (p.serial!=int(previous.get("serial",0)) or p.locked!=previous.get("move","")):return false
			if p.applied:
				if not restricted.has(k):restricted[k]={}
				restricted[k][mode]=restriction_state(p)
			continue
		if not p.applied or p.kind in ["item_swap","trait","heal_target","target_condition","force_exit","status_transfer"]: continue
		if p.kind=="base_transfer":
			if p.source!=e.uid or not remember_base(bases,d.session,e.uid,d.target,p.transfer,rule(d.move)):return false
			continue
		if p.kind=="vital_share":continue
		if p.kind=="strength_sap":
			var k:String=d.session+"|"+d.target+"|attack"
			var prior:Dictionary=history.get(k,{})
			if not prior.is_empty() and p.change.before!=(float(prior.after) if prior.until>d.rt.tick else 0.0):return false
			history[k]={"after":p.change.after,"until":p.until}
			continue
		if p.kind=="stage_transfer":
			if p.source!=e.uid:return false
			var spec:=rule(d.move)
			for pair in [[e.uid,p.transfer.own,p.transfer.after],[d.target,p.transfer.other,p.transfer.target_after]]:
				var k:String=d.session+"|"+pair[0]
				for stat in STATS:
					var h:Dictionary=history.get(k+"|"+stat.to_lower(),{})
					var b:Dictionary=boosts.get(k,{})
					var z:Dictionary=sounds.get(k,{})
					var prior:float=-(float(h.get("after",0)) if h.get("until",0)>d.rt.tick else 0.0)+(float(b.get("stages",{}).get(stat,0))/100.0 if b.get("until",0)>d.rt.tick else 0.0)-(float(z.get("stages",{}).get(stat,0))/100.0 if z.get("until",0)>d.rt.tick else 0.0)
					if absf(clampf(prior,-6.0,6.0)-float(pair[1][stat]))>0.000001:return false
				if pair[0]==e.uid or spec.mode=="swap":
					boosts.erase(k);sounds.erase(k)
					for stat in STATS:history[k+"|"+stat.to_lower()]={"after":-float(pair[2][stat]),"until":int(d.rt.tick)+DEFENSE}
			continue
		var key:String=d.session+"|"+(e.uid if on_user(d.move) else d.target)
		if p.has("cleanup"):
			var prior:Dictionary=traps.get(key,{})
			if not same_trap(p.cleanup.trap,prior):return false
			traps.erase(key)
		if p.kind=="reset_stages":
			boosts.erase(key);sounds.erase(key)
			for stat in STATS:history.erase(key+"|"+stat.to_lower())
		elif p.kind=="trap":traps[key]=trap_state(d.move,e.uid,int(d.rt.attack),int(d.rt.tick))
		elif p.kind=="flinch": flinches[key]=p.until
		elif p.kind=="confusion":
			if confusion.has(key) and confusion[key]!=p.before: return false
			confusion[key]=int(p.after)
		else:
			if p.has("confusion"):
				if confusion.has(key) and confusion[key]!=p.confusion.before:return false
				confusion[key]=int(p.confusion.after)
			var changes:Dictionary=p.changes if p.kind=="stages" else {p.kind:{"before":p.before,"after":p.after}}
			for stat in changes:
				var k:String=key+"|"+stat
				var change:Dictionary=changes[stat]
				var old:Dictionary=history.get(k,{})
				if not old.is_empty() and change.before!=(float(old.after) if old.until>d.rt.tick else 0.0):return false
				history[k]={"after":change.after,"until":p.until}
	for s in duels.values():
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]; var key:String=s.id+"|"+uid
			if m.get("base_stats",{})!=bases.get(key,{}):return false
			var sensory:Dictionary=m.get("perception",{})
			var expected_sensory:Dictionary=perceptions.get(key,{})
			var expected_trap:Dictionary=traps.get(key,{})
			var expected_restrictions:Dictionary=restricted.get(key,{})
			var actual_restrictions:Dictionary=m.get("restrictions",{})
			for mode in MODES:
				var want:Dictionary=expected_restrictions.get(mode,{})
				var have:Dictionary=actual_restrictions.get(mode,{})
				if int(want.get("until",0))>s.rt.ticks or int(have.get("until",0))>s.rt.ticks:
					if not same_restriction(want,have):return false
			if (m.has("native_trap") or int(expected_trap.get("until",0))>=s.rt.ticks and not expected_trap.is_empty()) and not same_trap(m.get("native_trap",{}),expected_trap):return false
			if (int(sensory.get("until",0))>s.rt.ticks or int(expected_sensory.get("until",0))>s.rt.ticks) and JSON.stringify(sensory,"",true)!=JSON.stringify(expected_sensory,"",true):return false
			var until:int=int(flinches.get(key,0))
			if int(m.get("flinch_until",0))!=until and (flinching(s,m) or until>s.rt.ticks): return false
			if int(m.get("confusion_remaining",0))!=int(confusion.get(key,0)): return false
			for stat in STATS:
				var p:Dictionary=history.get(key+"|"+stat.to_lower(),{})
				var expected:float=float(p.get("after",0)) if p.get("until",0)>s.rt.ticks else 0.0
				if absf(-stage(s,m,stat)-expected)>0.000001: return false
				if expected!=0 and int(m["secondary_"+stat.to_lower()].until)!=int(p.until): return false
	return true
