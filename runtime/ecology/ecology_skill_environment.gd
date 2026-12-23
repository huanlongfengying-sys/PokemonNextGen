extends RefCounted
## One finite combat environment, independent of frame rendering and daily climate.
## Scope ownership: weather, terrain and room are shared; screen is source-side.
const Rules=preload("res://runtime/ecology/ecology_skill_registry.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const AbilityEffects=preload("res://runtime/ecology/ecology_ability_effects.gd")
const DURATION=300
const INTERVAL=60
const WEATHER=["","sun","rain","sand","hail","snow"]
const GMAX_RESIDUAL={"gmaxvinelash":"GRASS","gmaxwildfire":"FIRE","gmaxcannonade":"WATER"}
const SUPPORT=["chi_strike","heal_side","cure_side","howl","magnetic_flux","charge","curl","acupressure","belly_drum","stockpile","swallow","curse","perish","helping_hand","conversion","uproar","accelerate_ally","swap_positions","delayed_impact","switch_pass","switch_heal","switch_hit","refresh","wish","coaching","aromatic_mist","rototiller","base_self_swap","autotomize","substitute"]
const HAZARDS={"spikes":3,"stealth_rock":1,"toxic_spikes":2}
const HAZARD_RADIUS=24.0
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Coordinates=preload("res://runtime/ecology/ecology_coordinate_limits.gd")
const NEXT_CAST=["laser_focus","charge","stockpile","lockon","helping_hand","accelerate_ally"]
static func duration(spec:Dictionary)->int:
	return 900 if spec.scope=="hazard" else 1 if spec.scope=="instant" else 60 if spec.kind in ["endure","quick_guard","wide_guard","lure"] else 180 if spec.kind in ["perish","uproar"] else 240 if spec.kind in ["stockpile","curse"] else 180 if spec.kind=="magic_coat" else 120 if spec.kind in ["destiny","grudge","delayed_impact","wish"] else DURATION
static func has(move:String)->bool:return Rules.FIELD_RULES.has(move)
static func key(scope:String,kind:String,source:String)->String:return scope+":"+kind+":"+source if scope in ["screen","self","side","hazard"] else scope
static func state(move:String,source:String,attack:int,tick:int)->Dictionary:
	var spec:Dictionary=Rules.FIELD_RULES[move]
	return {"move":move,"scope":spec.scope,"kind":spec.kind,"source":source,"attack":attack,"start":tick,"until":tick+duration(spec)}
static func condition_key(p:Dictionary)->String:
	return "target:"+p.kind+":"+p.target if p.get("scope")=="target" else key(p.scope,p.kind,p.source)
static func target_state(move:String,source:String,target:String,attack:int,tick:int)->Dictionary:
	var spec:Dictionary=Rules.DEBUFFS.get(move,Rules.EXTRA_SECONDARIES.get(move,{}))
	return {"move":move,"scope":"target","kind":spec.condition,"source":source,"target":target,"attack":attack,"start":tick,"until":tick+(INTERVAL if spec.condition=="drowsy" else DURATION)}
static func valid_target_state(p:Variant)->bool:
	if not p is Dictionary or p.size()!=8 or p.get("scope")!="target" or not p.get("source") is String or not p.get("target") is String or p.source=="" or p.target=="" or p.source==p.target:return false
	var spec:Dictionary=Rules.DEBUFFS.get(str(p.get("move","")),Rules.EXTRA_SECONDARIES.get(str(p.get("move","")),{}))
	return spec.get("effect")=="target_condition" and p.get("kind")==spec.condition and Stamina.integer(p.get("attack")) and p.attack>0 and Stamina.integer(p.get("start")) and p.start>0 and p.get("until")==p.start+(INTERVAL if p.kind=="drowsy" else DURATION)
static func target_offer(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String,attack:int)->Dictionary:
	var p:=target_state(move,a.uid,b.uid,attack,int(s.rt.ticks))
	var previous:=active(s,condition_key(p))
	var immune:bool="GRASS" in w.Realtime.TransformSkill.types(w,b) if p.kind=="leech" else b.status!="NONE" if p.kind=="drowsy" else false
	if not previous.is_empty() or immune or p.kind=="corrode" and b.held_item=="" or p.kind=="attract" and not w.Realtime.Secondary.can_attract(w,a,b) or p.kind=="nightmare" and b.status!="SLEEP":return {}
	if not s.rt.has("conditions"):s.rt.conditions={}
	s.rt.conditions[condition_key(p)]=p
	return p
static func valid_state(p:Variant)->bool:
	if p is Dictionary and p.get("scope")=="target":return valid_target_state(p)
	if p is Dictionary and p.get("attack")==0:
		return p.size()==7 and p.get("move")=="SUNNYDAY" and p.get("scope")=="weather" and p.get("kind")=="sun" and p.get("source") is String and p.source!="" and Stamina.integer(p.get("start")) and p.start>=0 and p.get("until")==p.start+DURATION
	if not p is Dictionary or p.size()!=7+int(p.has("support")) or not has(str(p.get("move",""))) or not p.get("source") is String or p.source=="" or not Stamina.integer(p.get("attack")) or p.attack<1 or not Stamina.integer(p.get("start")) or p.start<1 or p.get("until")!=p.start+duration(Rules.FIELD_RULES[p.move]):return false
	var spec:Dictionary=Rules.FIELD_RULES[p.move]
	if p.scope=="hazard":return spec.scope=="hazard" and p.kind==spec.kind and valid_hazard(p)
	return p.scope==spec.scope and p.kind==spec.kind and (valid_support(p) if p.kind in SUPPORT else not p.has("support"))
static func support_deltas(kind:String)->Dictionary:
	if kind=="autotomize":return {"speed":2}
	if kind=="coaching":return {"attack":1,"defense":1}
	if kind=="aromatic_mist":return {"special_defense":1}
	if kind=="rototiller":return {"attack":1,"special_attack":1}
	return {"attack":1} if kind=="howl" else {"defense":1,"special_defense":1} if kind=="magnetic_flux" else {"special_defense":1} if kind=="charge" else {"defense":1} if kind=="curl" else {"defense":1,"special_defense":1} if kind=="stockpile" else {}
static func stock(w,s:Dictionary,a:Dictionary)->Dictionary:
	return active(s,key("self","stockpile",a.uid))
static func count_stock(p:Dictionary)->int:
	return int(p.get("support",[{}])[0].get("count",0)) if not p.get("support",[]).is_empty() else 0
static func stock_bonuses(p:Dictionary)->Dictionary:
	return p.support[0].bonuses if count_stock(p)>0 else {"defense":0.0,"special_defense":0.0}
static func ally(w,s:Dictionary,a:Dictionary)->String:
	var nearest:="";var distance:=INF
	for uid in s.ids:
		if uid==a.uid or w.Realtime.Group.opposing(s,a.uid,uid) or not w.Realtime.Group.available_target(w,s,uid):continue
		var d:float=w.Motor.point(a).distance_to(w.Motor.point(w.animals[uid]))
		if d<distance and d<=128.0 and w.Realtime.Cognition.visible(w,a,w.animals[uid]):distance=d;nearest=uid
	return nearest
static func apply_support(w,s:Dictionary,a:Dictionary,p:Dictionary,attack:Dictionary={})->Array:
	var rows:Array=[]
	if p.kind=="substitute":
		var cap:=Vitals.maximum(a);var before:float=float(a.hp)+a.hp_residual;var amount:=maxi(1,floori(float(cap)/4.0))
		if before<=amount:return []
		Vitals.harm(w,a,100.0*float(amount)/float(cap))
		return [{"uid":a.uid,"cap":cap,"before":before,"after":float(a.hp)+a.hp_residual,"shield":amount}]
	if p.kind=="base_self_swap":return [{"uid":a.uid,"transfer":w.Realtime.Secondary.base_transfer(w,s,a,a,w.Realtime.Secondary.SELF_SWAP)}]
	if p.kind=="refresh":
		if a.status not in ["BURN","POISON","TOXIC","PARALYSIS"]:return []
		rows.append({"uid":a.uid,"before":a.status,"turns":int(a.status_turns)})
		a.status="NONE";a.status_turns=0
		return rows
	if p.kind=="wish":return [{"uid":a.uid,"cap":Vitals.maximum(a),"center":Motor.pack(Motor.point(a))}]
	if p.kind in ["coaching","aromatic_mist","rototiller"]:
		var selected:=ally(w,s,a) if p.kind=="aromatic_mist" else ""
		for uid in s.ids:
			if not w.Realtime.Group.available_target(w,s,uid):continue
			var b:Dictionary=w.animals[uid]
			if p.kind=="aromatic_mist" and uid!=selected or p.kind=="coaching" and (uid==a.uid or w.Realtime.Group.opposing(s,a.uid,uid)):continue
			if p.kind=="rototiller" and (not grounded(w,b) or "GRASS" not in w.Realtime.TransformSkill.types(w,b)):continue
			if Motor.point(a).distance_to(Motor.point(b))>128.0 or (uid!=a.uid and not w.Realtime.Cognition.visible(w,a,b)):continue
			var row:Dictionary={"uid":uid,"changes":{}}
			for stat in support_deltas(p.kind):row.changes[stat]=w.Realtime.Secondary.adjust(s,s.rt.motors[uid],stat,int(support_deltas(p.kind)[stat]))
			rows.append(row)
		return rows
	if p.kind in ["switch_pass","switch_heal","switch_hit"]:
		var row:Dictionary=w.Trainer.switch_offer(w,s,a,p.move)
		if row.is_empty():return []
		if p.kind=="switch_heal":
			var cap:=Vitals.maximum(a);var before:float=float(a.hp)+float(a.hp_residual)
			w.Realtime.Items.damage_exact(w,a,a.hp)
			row.hp={"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap}
		return [row]
	if p.kind=="delayed_impact":
		var uid:String=w.Realtime.Group.opponent(s,a.uid)
		if not w.animals.has(uid) or not w.Realtime.Group.available_target(w,s,uid):return []
		var b:Dictionary=w.animals[uid];var at:=Motor.point(b)
		if Motor.point(a).distance_to(at)>144.0 or not w.Habitat.sight_clear(w,Motor.point3(w,a),Vector3(at.x,at.y,0)):return []
		return [{"uid":a.uid,"target":uid,"center":Motor.pack(at)}]
	if p.kind=="conversion":
		var other:String=w.Realtime.Group.opponent(s,a.uid)
		if not w.animals.has(other):return []
		var row:Dictionary=w.Realtime.TransformSkill.conversion(w,s,a,w.animals[other],p.move,int(p.attack))
		return [row] if not row.is_empty() else []
	if p.kind=="swap_positions":
		var uid:=ally(w,s,a)
		if uid=="":return []
		var b:Dictionary=w.animals[uid];var m:Dictionary=s.rt.motors[uid]
		if not w.Realtime.active_actor(w,s,b) or w.Realtime.StatusSkill.immobile(b) or m.stun>0 or w.Realtime.Secondary.flinching(s,m) or w.Realtime.Grip.caught(s,uid) or w.Realtime.Grip.holding(s,uid):return []
		var row:Dictionary=w.Realtime.SpaceSkill.swap_ground(w,s,a,b)
		return [row] if not row.is_empty() else []
	if p.kind=="accelerate_ally":
		var uid:=ally(w,s,a)
		return [{"uid":uid}] if uid!="" else []
	if p.kind=="helping_hand":
		var uid:=ally(w,s,a)
		return [{"uid":uid}] if uid!="" else []
	if p.kind=="perish":
		for uid in s.ids:
			var b:Dictionary=w.animals[uid]
			if b.hp>0 and b.alive and not s.rt.get("retired",{}).has(uid) and w.Realtime.TransformSkill.ability(b,w)!="SOUNDPROOF" and w.Realtime.Sound.can_hear(w,a,b):rows.append({"uid":uid})
		return rows
	if p.kind=="curse":
		if "GHOST" in w.Realtime.TransformSkill.types(w,a):
			var uid:String=w.Realtime.Group.opponent(s,a.uid)
			if not w.animals.has(uid) or w.animals[uid].hp<=0 or not w.Realtime.Cognition.visible(w,a,w.animals[uid]):return []
			var cap:=Vitals.maximum(a);var before:float=float(a.hp)+float(a.hp_residual)
			Vitals.harm(w,a,50.0)
			rows.append({"uid":a.uid,"hp":{"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap},"target":uid})
		else:
			var changes:Dictionary={}
			for stat in {"attack":1,"defense":1,"speed":-1}:
				changes[stat]=w.Realtime.Secondary.adjust(s,s.rt.motors[a.uid],stat,int({"attack":1,"defense":1,"speed":-1}[stat]))
			rows.append({"uid":a.uid,"changes":changes})
		return rows
	for uid in s.ids:
		if uid!=a.uid and (p.kind in ["autotomize","charge","curl","acupressure","belly_drum","stockpile","swallow"] or w.Realtime.Group.opposing(s,a.uid,uid)):continue
		var b:Dictionary=w.animals[uid]
		if not b.alive or b.hp<=0 or s.rt.get("retired",{}).has(uid):continue
		var row:Dictionary={"uid":uid}
		match p.kind:
			"heal_side":row.healing=w.Realtime.Recovery.support(b,0.25)
			"cure_side":
				row.before=b.status;row.turns=int(b.status_turns);b.status="NONE";b.status_turns=0
			"acupressure":
				var m:Dictionary=s.rt.motors[uid]
				var v:Dictionary=w.Realtime.Secondary.stage_vector(s,m)
				var options:Array=w.Realtime.Secondary.STATS.filter(func(stat):return v[stat]<6.0)
				if options.is_empty():continue
				row.stat=options[w.rng.randi_range(0,options.size()-1)].to_lower()
				row.changes={row.stat:w.Realtime.Secondary.adjust(s,m,row.stat,2)}
			"stockpile":
				var prior:=stock(w,s,a)
				row.count=count_stock(prior)+1
				row.bonuses=stock_bonuses(prior).duplicate()
				row.changes={}
				for stat in support_deltas(p.kind):
					var change:Dictionary=w.Realtime.Secondary.adjust(s,s.rt.motors[uid],stat,1)
					row.changes[stat]=change
					row.bonuses[stat]+=float(change.before)-float(change.after)
			"swallow":
				var grants:Array=attack.get("field_grants",[]).filter(func(g):return g.kind=="stockpile")
				if grants.is_empty():continue
				row.count=count_stock(grants[0])
				row.healing=w.Realtime.Recovery.support(b,[0.0,0.25,0.5,1.0][row.count])
			"belly_drum":
				var m:Dictionary=s.rt.motors[uid]
				var v:Dictionary=w.Realtime.Secondary.stage_vector(s,m)
				var cap:=Vitals.maximum(b);var before:float=float(b.hp)+float(b.hp_residual)
				if before<=floorf(float(cap)/2.0) or v.ATTACK>=6.0:continue
				Vitals.harm(w,b,floorf(float(cap)/2.0)*100.0/float(cap))
				row.hp={"before":before,"after":float(b.hp)+float(b.hp_residual),"cap":cap}
				row.prior=v.duplicate();v.ATTACK=6.0;row.vector=v
				w.Realtime.Secondary.write_vector(s,m,v)
			_:
				if p.kind=="magnetic_flux" and w.Realtime.TransformSkill.ability(b,w) not in ["PLUS","MINUS"]:continue
				row.changes={}
				for stat in support_deltas(p.kind):row.changes[stat]=w.Realtime.Secondary.adjust(s,s.rt.motors[uid],stat,int(support_deltas(p.kind)[stat]))
		rows.append(row)
	return rows
static func valid_support(p:Dictionary)->bool:
	if not p.get("support") is Array:return false
	var seen:Dictionary={}
	for r in p.support:
		if not r is Dictionary or not r.get("uid") is String or r.uid=="" or seen.has(r.uid):return false
		seen[r.uid]=true
		match p.kind:
			"chi_strike":
				if p.support.size()!=1 or r.uid!=p.source or r.size()!=2 or r.get("stages") not in [1,2,3]:return false
			"substitute":
				if p.support.size()!=1 or r.uid!=p.source or r.size()!=5 or not Stamina.integer(r.get("cap")) or r.cap<1 or not Stamina.integer(r.get("shield")) or r.shield<1 or r.shield>maxi(1,floori(float(r.cap)/4.0)) or not Vitals.bounded(r.get("before"),0.001,r.cap) or not Vitals.bounded(r.get("after"),0.001,r.cap) or absf(float(r.before)-float(r.after)-maxi(1,floori(float(r.cap)/4.0)))>0.00001:return false
			"base_self_swap":
				var sec=preload("res://runtime/ecology/ecology_skill_secondary.gd")
				if p.support.size()!=1 or r.uid!=p.source or r.size()!=2 or not sec.valid_base_transfer(r.get("transfer"),sec.SELF_SWAP):return false
			"refresh":
				if p.support.size()!=1 or r.uid!=p.source or r.size()!=3 or r.get("before") not in ["BURN","POISON","TOXIC","PARALYSIS"] or not Stamina.integer(r.get("turns")) or r.turns<1 or r.turns>12:return false
			"wish":
				if p.support.size()!=1 or r.uid!=p.source or r.size()!=3 or not Stamina.integer(r.get("cap")) or r.cap<1 or not Motor.valid_pair(r.get("center"),Coordinates.MAX_COORD):return false
			"switch_pass","switch_heal","switch_hit":
				if p.support.size()!=1 or r.uid!=p.source or not r.get("replacement") is String or r.replacement==r.uid or not r.get("trainer") is String or not r.get("vector") is Dictionary or r.vector.size()!=7:return false
				for stat in preload("res://runtime/ecology/ecology_skill_secondary.gd").STATS:
					if not Vitals.bounded(r.vector.get(stat),-6,6):return false
				for loc in ["at","cell"]:
					if not r.get(loc) is Array or r[loc].size()!=2 or not r[loc].all(func(v):return Stamina.integer(v)):return false
				if p.kind=="switch_heal":
					if not r.get("hp") is Dictionary or r.hp.after!=0 or not Vitals.bounded(r.hp.before,0.000001,r.hp.cap):return false
			"delayed_impact":
				if p.support.size()!=1 or r.size()!=3 or r.uid!=p.source or not r.get("target") is String or r.target==r.uid or r.target=="" or not Motor.valid_pair(r.get("center"),Coordinates.MAX_COORD):return false
			"accelerate_ally":
				if p.support.size()!=1 or r.size()!=1 or r.uid==p.source:return false
			"swap_positions":
				if p.support.size()!=1 or r.uid==p.source or not preload("res://runtime/ecology/ecology_skill_space.gd").valid_swap(r):return false
			"uproar":
				if r.size()!=2 or r.get("before")!="SLEEP":return false
			"conversion":
				if p.support.size()!=1 or r.uid!=p.source or not preload("res://runtime/ecology/ecology_skill_transform.gd").valid_conversion_shape(r,p.move):return false
			"helping_hand":
				if p.support.size()!=1 or r.size()!=1 or r.uid==p.source:return false
			"perish":
				if r.size()!=1:return false
			"curse":
				if p.support.size()!=1 or r.uid!=p.source:return false
				if r.has("hp"):
					var h:Dictionary=r.hp
					if r.size()!=3 or not r.get("target") is String or r.target==r.uid or h.size()!=3 or not Stamina.integer(h.get("cap")) or h.cap<1 or not Vitals.bounded(h.get("before"),0,h.cap) or not Vitals.bounded(h.get("after"),0,h.cap) or absf(float(h.after)-maxf(0.0,float(h.before)-float(h.cap)*0.5))>0.000001:return false
				else:
					if r.size()!=2 or not r.get("changes") is Dictionary or r.changes.size()!=3:return false
					for stat in {"attack":1,"defense":1,"speed":-1}:
						if not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_delta(r.changes.get(stat),int({"attack":1,"defense":1,"speed":-1}[stat])):return false
			"heal_side":
				if r.size()!=2 or not preload("res://runtime/ecology/ecology_skill_recovery.gd").valid_support(r.get("healing"),0.25):return false
			"cure_side":
				if r.size()!=3 or r.get("before") not in ["NONE","SLEEP","BURN","POISON","TOXIC","PARALYSIS","FROZEN"] or not Stamina.integer(r.get("turns")) or r.turns<0 or r.turns>12 or (r.before=="NONE")!=(r.turns==0):return false
			"stockpile":
				if r.size()!=4 or not Stamina.integer(r.get("count")) or r.count<1 or r.count>3 or not r.get("changes") is Dictionary or r.changes.size()!=2 or not r.get("bonuses") is Dictionary or r.bonuses.size()!=2:return false
				for stat in support_deltas(p.kind):
					if not Vitals.bounded(r.bonuses.get(stat),0,r.count) or not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_delta(r.changes.get(stat),1):return false
			"swallow":
				if r.size()!=3 or not Stamina.integer(r.get("count")) or r.count<1 or r.count>3 or not preload("res://runtime/ecology/ecology_skill_recovery.gd").valid_support(r.get("healing"),[0.0,0.25,0.5,1.0][int(r.count)]):return false
			"acupressure":
				if r.size()!=3 or not r.get("stat") is String or r.stat.to_upper() not in preload("res://runtime/ecology/ecology_skill_secondary.gd").STATS or not r.get("changes") is Dictionary or r.changes.size()!=1 or not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_delta(r.changes.get(r.stat),2):return false
			"belly_drum":
				if r.size()!=4 or not r.get("hp") is Dictionary or not r.get("prior") is Dictionary or not r.get("vector") is Dictionary:return false
				var h:Dictionary=r.hp
				if h.size()!=3 or not Stamina.integer(h.get("cap")) or h.cap<1 or not Vitals.bounded(h.get("before"),0,h.cap) or not Vitals.bounded(h.get("after"),0,h.cap) or h.after<=0 or absf(float(h.after)-float(h.before)+floorf(float(h.cap)/2.0))>0.000001:return false
				for stat in preload("res://runtime/ecology/ecology_skill_secondary.gd").STATS:
					if not preload("res://runtime/ecology/ecology_skill_secondary.gd").stage_number(r.prior.get(stat)) or r.vector.get(stat)!=(6.0 if stat=="ATTACK" else r.prior[stat]):return false
			_:
				var deltas:=support_deltas(p.kind)
				if r.size()!=2 or not r.get("changes") is Dictionary or r.changes.size()!=deltas.size():return false
				for stat in deltas:
					if not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_delta(r.changes.get(stat),int(deltas[stat])):return false
	return p.kind in ["magnetic_flux","perish","helping_hand","uproar","accelerate_ally","swap_positions","coaching","aromatic_mist","rototiller"] or seen.has(p.source)
static func same(a:Dictionary,b:Dictionary)->bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(a)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(b)),"",true)
static func active(s:Dictionary,scope:String)->Dictionary:
	var p:Dictionary=s.get("rt",{}).get("conditions",{}).get(scope,{})
	return p if int(p.get("until",0))>int(s.get("rt",{}).get("ticks",0)) else {}
static func weather_nullifier(w,s:Dictionary)->String:
	if w==null or active(s,"weather").is_empty():return ""
	for uid in s.get("ids",[]):
		var a:Dictionary=w.animals.get(uid,{})
		if a.get("alive",false) and a.get("hp",0)>0 and not s.get("rt",{}).get("retired",{}).has(uid) and w.Realtime.TransformSkill.ability(a,w) in ["CLOUDNINE","AIRLOCK"]:return uid
	return ""
static func weather(s:Dictionary,w=null)->String:return str(active(s,"weather").get("kind","")) if weather_nullifier(w,s)=="" else ""
static func entry_weather(w,s:Dictionary,a:Dictionary)->void:
	if w.Realtime.TransformSkill.ability(a,w)!="DROUGHT" or a.hp<=0:return
	if not s.rt.has("conditions"):s.rt.conditions={}
	var p:=state("SUNNYDAY",a.uid,0,int(s.rt.ticks))
	s.rt.conditions.weather=p
	w.event("ability_weather_started",a.uid,{"session":s.id,"ability":"DROUGHT","field":p.duplicate(true)})
static func current(w,a:Dictionary)->Dictionary:return w.duels.get(w.duel_of(a.uid),{})
static func ready(s:Dictionary,a:Dictionary,move:String)->bool:
	var spec:Dictionary=Rules.FIELD_RULES[move]
	var old:=active(s,key(spec.scope,spec.kind,a.uid))
	if spec.kind in ["delayed_impact","wish","substitute"]:return old.is_empty()
	if spec.kind=="stockpile":return count_stock(old)<3
	if spec.scope=="hazard":return old.is_empty() or int(old.support[0].layers)<int(HAZARDS[spec.kind])
	return old.is_empty() or old.kind!=spec.kind or int(old.until)-int(s.rt.ticks)<=60
static func apply(w,s:Dictionary,a:Dictionary,attack:Dictionary)->Dictionary:
	var move:String=attack.program.base
	if not has(move) or not Stamina.valid_cost(attack,move) or not ready(s,a,move):return {}
	var spec:Dictionary=Rules.FIELD_RULES[move]
	if attack.program.mix!={spec.type:100}:return {}
	if spec.kind=="noop":return {}
	if spec.kind=="hold_hands" and ally(w,s,a)=="":return {}
	if spec.kind=="recycle" and not w.Realtime.Items.recycle(w,s,a,attack):return {}
	if not s.rt.has("conditions"):s.rt.conditions={}
	var p:=state(move,a.uid,int(attack.id),int(s.rt.ticks))
	if p.scope=="hazard":
		p.support=hazard_offer(w,s,a,p)
		if p.support.is_empty():return {}
	elif p.kind in SUPPORT:
		p.support=apply_support(w,s,a,p,attack)
		if p.support.is_empty() and p.kind!="magnetic_flux":return {}
	s.rt.conditions[key(p.scope,p.kind,p.source)]=p
	if p.kind=="reset_stages":
		for uid in s.ids:preload("res://runtime/ecology/ecology_skill_secondary.gd").reset_stages(s.rt.motors[uid])
	return p
static func hazard_inside(p:Dictionary,at:Vector2)->bool:
	return at.distance_to(Motor.unpack(p.support[0].center))<=HAZARD_RADIUS
static func hazard_offer(w,s:Dictionary,a:Dictionary,p:Dictionary)->Array:
	var uid:String=w.Realtime.Group.opponent(s,a.uid)
	if not w.animals.has(uid):return []
	var b:Dictionary=w.animals[uid]
	var old:=active(s,condition_key(p))
	var center:=Motor.unpack(old.support[0].center) if not old.is_empty() else Motor.point(b)
	if Motor.point(a).distance_to(center)>144.0 or not w.Habitat.sight_clear(w,Motor.point3(w,a),Vector3(center.x,center.y,0)):return []
	var inside:Array=[]
	for target in s.ids:
		if w.Realtime.Group.opposing(s,a.uid,target) and w.Realtime.Group.available_target(w,s,target) and Motor.point(w.animals[target]).distance_to(center)<=HAZARD_RADIUS:inside.append(target)
	inside.sort()
	return [{"uid":a.uid,"center":Motor.pack(center),"layers":1 if old.is_empty() else int(old.support[0].layers)+1,"inside":inside}]
static func valid_hazard(p:Dictionary)->bool:
	if not HAZARDS.has(p.kind) or not p.get("support") is Array or p.support.size()!=1:return false
	var r:Variant=p.support[0]
	return r is Dictionary and r.size()==4 and r.get("uid")==p.source and Motor.valid_pair(r.get("center"),Coordinates.MAX_COORD) and Stamina.integer(r.get("layers")) and r.layers>=1 and r.layers<=HAZARDS[p.kind] and r.get("inside") is Array and r.inside.all(func(uid):return uid is String and uid!="" and uid!=p.source and r.inside.count(uid)==1)
static func hazard_step(w,s:Dictionary,p:Dictionary)->bool:
	var row:Dictionary=p.support[0]
	for uid in s.ids:
		if not w.Realtime.Group.opposing(s,p.source,uid) or not w.Realtime.Group.available_target(w,s,uid):continue
		var b:Dictionary=w.animals[uid];var at:=Motor.point(b);var inside:=hazard_inside(p,at)
		if inside==(uid in row.inside):continue
		var receipt:Dictionary={"session":s.id,"tick":s.rt.ticks,"field":p.duplicate(true),"at":Motor.pack(at),"inside":inside}
		if inside:
			row.inside.append(uid);row.inside.sort()
			var types:Array=w.Realtime.TransformSkill.types(w,b)
			var ground:=grounded(w,b)
			var ability:String=w.Realtime.TransformSkill.ability(b,w)
			var item:String=w.Realtime.Items.active_item(w,b)
			var before:float=float(b.hp)+float(b.hp_residual);var cap:=Vitals.maximum(b)
			var status:String=b.status;var guard:Dictionary=status_guard(w,b,"TOXIC" if row.layers>=2 else "POISON")
			var absorb:bool=p.kind=="toxic_spikes" and ground and "POISON" in types
			var next_status:String=status
			var percent:=0.0
			if ability!="MAGICGUARD" and item!="HEAVYDUTYBOOTS":
				if p.kind=="stealth_rock":percent=12.5*w.Combat.effectiveness_types(types,"ROCK")
				elif p.kind=="spikes" and ground:percent=[0.0,12.5,100.0/6.0,25.0][int(row.layers)]
			if p.kind=="toxic_spikes" and ground and not absorb and item!="HEAVYDUTYBOOTS" and status=="NONE" and guard.is_empty():
				var candidate:="TOXIC" if row.layers>=2 else "POISON"
				if not w.Realtime.StatusSkill.immune(candidate,p.move,types,ability,item):
					b.status=candidate;b.status_turns=w.Realtime.StatusSkill.DURATIONS[candidate];next_status=candidate
			if percent>0:Vitals.harm(w,b,percent)
			receipt.effect={"types":types.duplicate(),"grounded":ground,"ability":ability,"item":item,"cap":cap,"before":before,"after":float(b.hp)+float(b.hp_residual),"status_before":status,"status_after":next_status,"guard":guard,"absorb":absorb}
			w.event("skill_hazard_transition",uid,receipt)
			if b.hp==0:w.Motor.knockout_air(w,b);w.Realtime.note_knockout(s)
			if absorb:return true
		else:
			row.inside.erase(uid)
			w.event("skill_hazard_transition",uid,receipt)
	return false
static func valid_receipt(p:Variant,d:Dictionary)->bool:
	return valid_state(p) and p.move==d.move and p.attack==d.rt.attack and p.start==d.rt.tick and d.get("program",{}).get("mix",{}).size()==1 and d.program.mix.get(Rules.FIELD_RULES[p.move].type)==100
static func magnetic(s:Dictionary,uid:String)->Dictionary:
	return active(s,key("self","magnet_rise",uid)) if not forced_ground(s,uid) else {}
static func gravity(s:Dictionary)->bool:return not active(s,"gravity").is_empty()
static func forced_ground(s:Dictionary,uid:String)->bool:
	return gravity(s) or not active(s,"target:grounded:"+uid).is_empty()
static func grounded(w,a:Dictionary)->bool:
	if w.Motor.point3(w,a).z>0.001:return false
	return forced_ground(current(w,a),a.uid) or ("FLYING" not in w.Realtime.TransformSkill.types(w,a) and w.Realtime.TransformSkill.ability(a,w)!="LEVITATE")
static func element_factor(w,a:Dictionary,b:Dictionary,t:String,move:String)->float:
	var s:=current(w,a)
	if s.is_empty():return 1.0
	var f:=2.0 if t=="ELECTRIC" and cast_grant(s,a,"charge") else 1.0
	if cast_grant(s,a,"helping_hand"):f*=1.5
	var kind:=weather(s,w)
	if kind=="sun":f*=1.5 if t=="FIRE" else 0.5 if t=="WATER" else 1.0
	if kind=="rain":f*=1.5 if t=="WATER" else 0.5 if t=="FIRE" else 1.0
	if active(s,"terrain").get("kind")=="electric" and t=="ELECTRIC" and grounded(w,a):f*=1.3
	if active(s,"terrain").get("kind")=="psychic" and t=="PSYCHIC" and grounded(w,a):f*=1.3
	if active(s,"terrain").get("kind")=="misty" and t=="DRAGON" and grounded(w,b):f*=0.5
	if t=="ELECTRIC" and not active(s,"sport_electric").is_empty():f/=3.0
	if t=="FIRE" and not active(s,"sport_fire").is_empty():f/=3.0
	if active(s,"terrain").get("kind")=="grass":
		if t=="GRASS" and grounded(w,a):f*=1.3
		if move in ["EARTHQUAKE","BULLDOZE","MAGNITUDE"] and grounded(w,b):f*=0.5
	return f
static func side_witness(w,s:Dictionary,uid:String,kind:String)->Dictionary:
	for p in s.get("rt",{}).get("conditions",{}).values():
		if p.scope=="side" and p.kind==kind and p.until>s.rt.ticks and (p.source==uid or p.source in s.ids and not w.Realtime.Group.opposing(s,p.source,uid)):return p.duplicate(true)
	return {}
static func side_condition(w,s:Dictionary,uid:String,kind:String)->bool:
	return not side_witness(w,s,uid,kind).is_empty()
static func start_uproar(w,s:Dictionary,a:Dictionary,attack:Dictionary)->Dictionary:
	var p:=state("UPROAR",a.uid,int(attack.id),int(s.rt.ticks))
	var rows:Array=[]
	for uid in s.ids:
		var b:Dictionary=w.animals[uid]
		if b.hp>0 and b.alive and b.status=="SLEEP" and w.Realtime.TransformSkill.ability(b,w)!="SOUNDPROOF" and w.Realtime.Sound.can_hear(w,a,b):
			rows.append({"uid":uid,"before":"SLEEP"})
			b.status="NONE";b.status_turns=0
	p.support=rows
	if not s.rt.has("conditions"):s.rt.conditions={}
	s.rt.conditions[condition_key(p)]=p
	return p
static func end_uproar(s:Dictionary,a:Dictionary)->void:
	s.rt.get("conditions",{}).erase(key("self","uproar",a.uid))
	if s.rt.get("conditions",{}).is_empty():s.rt.erase("conditions")
static func status_guard(w,a:Dictionary,status:String,source:Dictionary={})->Dictionary:
	var s:=current(w,a)
	if s.is_empty():return {}
	var shield:=side_witness(w,s,a.uid,"safeguard")
	if not shield.is_empty():return shield
	if w.Realtime.TransformSkill.ability(a,w)=="LEAFGUARD" and (source.is_empty() or not w.Realtime.Program.AbilityEffects.bypasses(w,source)) and weather(s,w)=="sun":return active(s,"weather").duplicate(true)
	if status=="SLEEP" and w.Realtime.TransformSkill.ability(a,w)!="SOUNDPROOF":
		for p in s.rt.get("conditions",{}).values():
			if p.kind=="uproar" and p.until>s.rt.ticks and w.animals.has(p.source) and w.Realtime.Sound.can_hear(w,w.animals[p.source],a):return p.duplicate(true)
	var terrain:=active(s,"terrain")
	return terrain.duplicate(true) if grounded(w,a) and (terrain.get("kind")=="misty" or status=="SLEEP" and terrain.get("kind")=="electric") else {}
static func valid_guard(p:Variant,kind:String)->bool:
	return valid_state(p) and (p.kind in ["safeguard","misty","sun"] or p.kind in ["electric","uproar"] and kind=="SLEEP" if kind!="mist" else p.kind=="mist")
static func history_guard(history:Dictionary,duels:Dictionary,p:Dictionary,session:String,target:String,tick:int)->bool:
	if p.start>tick or p.until<=tick:return false
	var k:=session+"|"+key(p.scope,p.kind,p.source)
	if not history.has(k) or not same(history[k],p):return false
	var s:Dictionary=duels.get(session,{})
	return p.scope!="side" or p.source==target or (s.get("group",false) and p.source in s.ids and target in s.ids and not preload("res://runtime/ecology/ecology_skill_group.gd").opposing(s,p.source,target)) or s.is_empty()

static func eligible_cast(kind:String,program:Dictionary,damaging:bool)->bool:
	if kind in ["lockon","helping_hand"]:return damaging
	if kind=="accelerate_ally":return not program.is_empty() and Rules.ACTION_RULES.get(program.get("base",""),"") not in ["charge","charge_defense","charge_special","solar","unhurt_windup"]
	if kind=="stockpile":return program.get("base") in ["SPITUP","SWALLOW"]
	return damaging and (kind=="laser_focus" or kind=="charge" and float(program.get("mix",{}).get("ELECTRIC",0))>0.0)
static func accelerated(s:Dictionary,a:Dictionary,program:Dictionary)->bool:
	if not eligible_cast("accelerate_ally",program,true):return false
	for p in s.get("rt",{}).get("conditions",{}).values():
		if p.kind=="accelerate_ally" and p.until>s.rt.ticks and p.support[0].uid==a.uid:return true
	return false
static func lock_grant(s:Dictionary,source:String,target:String)->Dictionary:
	var p:=active(s,"target:lockon:"+target)
	return p if p.get("source")==source else {}
static func take_cast(s:Dictionary,a:Dictionary,program:Dictionary,damaging:bool,target:String="")->Array:
	var out:Array=[]
	for kind in NEXT_CAST:
		if kind in ["helping_hand","accelerate_ally"]:
			if not eligible_cast(kind,program,damaging):continue
			for k in s.rt.get("conditions",{}).keys():
				var p:=active(s,k)
				if p.get("kind")==kind and p.support[0].uid==a.uid:
					out.append(p.duplicate(true));s.rt.conditions.erase(k);break
			continue
		if kind=="lockon":
			var lock:=lock_grant(s,a.uid,target)
			if not lock.is_empty() and damaging:
				out.append(lock.duplicate(true));s.rt.conditions.erase(condition_key(lock))
			continue
		var k:=key("self",kind,a.uid)
		var p:=active(s,k)
		if not p.is_empty() and eligible_cast(kind,program,damaging):
			out.append(p.duplicate(true));s.rt.conditions.erase(k)
	if s.rt.get("conditions",{}).is_empty():s.rt.erase("conditions")
	return out
static func spend_stock(s:Dictionary,a:Dictionary,grants:Array)->Dictionary:
	for p in grants:
		if p.kind!="stockpile":continue
		var out:Dictionary={}
		for stat in stock_bonuses(p):
			out[stat]=preload("res://runtime/ecology/ecology_skill_secondary.gd").adjust(s,s.rt.motors[a.uid],stat,-float(stock_bonuses(p)[stat]))
		return out
	return {}
static func stock_power(s:Dictionary,a:Dictionary)->int:
	var grants:Array=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).get("field_grants",[])
	for p in grants:
		if p.kind=="stockpile":return count_stock(p)*100
	return count_stock(stock(null,s,a))*100
static func cast_grant(s:Dictionary,a:Dictionary,kind:String)->bool:
	return s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{}).get("field_grants",[]).any(func(p):return p.kind==kind)
static func critical_rate(s:Dictionary,a:Dictionary,rate:int,w=null)->int:
	if w!=null:
		for p in s.get("rt",{}).get("conditions",{}).values():
			if p.kind=="dragon_cheer" and p.until>s.rt.ticks and p.source!=a.uid and not w.Realtime.Group.opposing(s,p.source,a.uid):
				rate=maxi(rate,50 if "DRAGON" in w.Realtime.TransformSkill.types(w,a) else 13)
	if cast_grant(s,a,"laser_focus"):return 100
	var chi:=active(s,key("self","chi_strike",a.uid))
	var stage:int=0 if rate<13 else 1 if rate<50 else 2 if rate<100 else 3
	if not active(s,key("self","focus_energy",a.uid)).is_empty():stage+=2
	if not chi.is_empty():stage+=int(chi.support[0].stages)
	return maxi(rate,[rate,13,50,100][clampi(stage,0,3)])
static func speed_factor(w,a:Dictionary)->float:
	var s:=current(w,a)
	var factor:=AbilityEffects.speed(w,a)
	if AbilityEffects.ability(w,a)=="QUICKFEET" and a.status=="PARALYSIS":factor*=2.0
	return factor*(2.0 if side_condition(w,s,a.uid,"tailwind") else 1.0)
static func stat_factor(w,a:Dictionary,s:Dictionary,stat:String)->float:
	if stat=="SPEED" and side_condition(w,s,a.uid,"tailwind"):return 2.0
	var kind:=weather(s,w);var types:Array=w.Realtime.TransformSkill.types(w,a)
	return 1.5 if kind=="sand" and stat=="SPECIAL_DEFENSE" and "ROCK" in types or kind=="snow" and stat=="DEFENSE" and "ICE" in types else 1.0
static func stat_name(s:Dictionary,stat:String)->String:
	if active(s,"room").get("kind")=="wonder":
		if stat=="DEFENSE":return "SPECIAL_DEFENSE"
		if stat=="SPECIAL_DEFENSE":return "DEFENSE"
	return stat
static func removable(w,s:Dictionary,a:Dictionary,p:Dictionary)->bool:
	return p.get("kind")=="leech" and p.get("target")==a.uid or p.get("kind") in ["spikes","stealth_rock","toxic_spikes"] and w.Realtime.Group.opposing(s,p.source,a.uid)
static func clear_bindings(w,s:Dictionary,a:Dictionary)->Array:
	var out:Array=[]
	for k in s.rt.get("conditions",{}).keys():
		var p:Dictionary=s.rt.conditions[k]
		if removable(w,s,a,p) and p.until>s.rt.ticks:
			out.append(p.duplicate(true));s.rt.conditions.erase(k)
	if s.rt.get("conditions",{}).is_empty():s.rt.erase("conditions")
	return out
static func defog(w,s:Dictionary,b:Dictionary)->Array:
	var out:Array=[]
	for k in s.rt.get("conditions",{}).keys():
		var p:Dictionary=s.rt.conditions[k]
		if p.until>s.rt.ticks and (p.scope in ["terrain","hazard"] or (p.scope=="screen" or p.kind in ["safeguard","mist"]) and not w.Realtime.Group.opposing(s,p.source,b.uid)):
			out.append(p.duplicate(true));s.rt.conditions.erase(k)
	return out
static func break_protections(w,s:Dictionary,b:Dictionary)->Array:
	var out:Array=[]
	var fields:Dictionary=s.rt.get("conditions",{})
	for k in fields.keys():
		var p:Dictionary=fields[k]
		if p.kind in ["quick_guard","wide_guard"] and p.until>s.rt.ticks and (p.source==b.uid or p.source in s.ids and not w.Realtime.Group.opposing(s,p.source,b.uid)):
			out.append(p.duplicate(true));fields.erase(k)
	if fields.is_empty():s.rt.erase("conditions")
	return out
static func break_screens(w,s:Dictionary,b:Dictionary)->Array:
	var out:Array=[]
	var fields:Dictionary=s.rt.get("conditions",{})
	for k in fields.keys():
		var p:Dictionary=fields[k]
		if p.scope=="screen" and p.until>s.rt.ticks and (p.source==b.uid or p.source in s.ids and not w.Realtime.Group.opposing(s,p.source,b.uid)):
			out.append(p.duplicate(true));fields.erase(k)
	if fields.is_empty():s.rt.erase("conditions")
	return out
static func lure_target(w,s:Dictionary,a:Dictionary,candidates:Array,original:String)->String:
	if not s.get("group",false):return original
	var chosen:="";var latest:=-1
	for p in s.rt.get("conditions",{}).values():
		if p.kind not in ["lure","spotlight"] or p.until<=s.rt.ticks:continue
		var uid:String=p.get("target",p.source)
		if uid not in candidates or not w.Realtime.Group.available_target(w,s,uid):continue
		if p.move=="RAGEPOWDER" and ("GRASS" in w.Realtime.TransformSkill.types(w,a) or w.Realtime.TransformSkill.ability(a,w)=="OVERCOAT" or w.Realtime.Items.active_item(w,a)=="SAFETYGOGGLES"):continue
		if not w.Realtime.Cognition.visible(w,a,w.animals[p.source]):continue
		if int(p.start)>latest:latest=int(p.start);chosen=uid
	return chosen if chosen!="" else original
static func priority(w,s:Dictionary,a:Dictionary,move:String)->int:
	var special=w.Realtime.TransformSkill.SpecialBattle
	var paid:Dictionary=special.paid_conversion(w,s,a,move)
	if paid.get("base","")==move:return 0
	if special.state(w,a).get("kind")=="dynamax":
		var converted:Dictionary=special.max_move(w,a,w.Realtime.Program.native_recipe(w,move))
		if not converted.is_empty():return 4 if converted.move=="MAXGUARD" else 0
	if move=="GRASSYGLIDE" and active(s,"terrain").get("kind")=="grass" and grounded(w,a):return 1
	return int(w.individual.catalog.get_record("moves",move).get("priority",0))
static func guard_kind(w,move:String)->String:
	var r:Dictionary=w.individual.catalog.get_record("moves",move)
	if int(r.get("priority",0))>0:return "quick_guard"
	if w.Realtime.Program.area(move) and int(r.get("category",2)) in [0,1]:return "wide_guard"
	return ""
static func reflectable(move:String)->bool:
	if move not in Rules.REFLECTABLE:return false
	if move in Rules.STATUS_CONTACT:return true
	var rule:Dictionary=Rules.DEBUFFS.get(move,{})
	return rule.get("effect") in ["attack","defense","special_attack","special_defense","speed","accuracy","evasion","confusion","stages","restriction","trap","target_condition"] and rule.get("recipient","target")=="target"
static func reflection(s:Dictionary,b:Dictionary,move:String)->Dictionary:
	return active(s,key("self","magic_coat",b.uid)) if reflectable(move) else {}
static func valid_reflection(d:Dictionary)->bool:
	var p:Variant=d.rt.get("magic_coat")
	return valid_state(p) and p.kind=="magic_coat" and p.source==d.target and p.start<=d.rt.tick and p.until>d.rt.tick and reflectable(d.move) and d.damage==0 and d.rt.reason=="contact" and (d.rt.has("status_effect") or d.rt.has("secondary"))
static func substitute_guard(w,s:Dictionary,a:Dictionary,b:Dictionary,program:Dictionary,share:int)->Dictionary:
	var move:String=program.base
	var p:=active(s,key("self","substitute",b.uid))
	if p.is_empty() or w.Realtime.TransformSkill.ability(a,w)=="INFILTRATOR":return {}
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	if "Sound" in row.get("flags",[]) or "IgnoresSubstitute" in row.get("flags",[]):return {}
	var amount:=0 if int(row.get("category",2))==2 else floori(float(w.Realtime.damage(w,a,b,program))*share/100.0)
	var before:int=p.support[0].shield;var after:=maxi(0,before-amount)
	var out:Dictionary={"field":p.duplicate(true),"amount":amount,"after":after}
	if after==0:s.rt.conditions.erase(condition_key(p))
	else:p.support[0].shield=after
	return out
static func valid_substitute(d:Dictionary)->bool:
	var q:Variant=d.get("rt",{}).get("substitute")
	if not q is Dictionary or q.size()!=3 or not valid_state(q.get("field")) or q.field.kind!="substitute" or q.field.source!=d.target or q.field.until<=d.rt.tick or q.field.start>=d.rt.tick or not Stamina.integer(q.get("amount")) or q.amount<0 or not Stamina.integer(q.get("after")) or q.after!=maxi(0,int(q.field.support[0].shield)-int(q.amount)):return false
	return d.damage==0 and d.hp_before==d.hp_after and d.effect=="miss"
static func contact_guard(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	if not w.Realtime.Group.opposing(s,a.uid,b.uid) or move=="FEINT":return {}
	# Damaging Max/Z moves have their own priority and target flags;
	# the physical carrier is retained, not the original side-guard flags.
	var converted:Dictionary=w.Realtime.TransformSkill.SpecialBattle.paid_conversion(w,s,a,move)
	if converted.get("base","")==move:return {}
	var kind:= "quick_guard" if priority(w,s,a,move)>0 else guard_kind(w,move)
	var terrain:=active(s,"terrain")
	if kind=="quick_guard" and terrain.get("kind")=="psychic" and grounded(w,b):return terrain.duplicate(true)
	return side_witness(w,s,b.uid,kind) if kind!="" else {}
static func valid_contact_guard(w,d:Dictionary)->bool:
	var p:Variant=d.get("rt",{}).get("field_block")
	return valid_state(p) and ((p.kind==guard_kind(w,d.move) or p.kind=="quick_guard" and d.move=="GRASSYGLIDE") and p.scope=="side" or p.kind=="psychic" and p.scope=="terrain" and guard_kind(w,d.move)=="quick_guard") and p.start<=d.rt.tick and p.until>d.rt.tick and d.get("damage",0)==0 and d.hp_after==d.hp_before and d.get("effect")=="miss"
static func screen(w,a:Dictionary,b:Dictionary,special:bool)->float:
	var s:=current(w,a)
	var desired:="special" if special else "physical"
	for p in s.get("rt",{}).get("conditions",{}).values():
		if p.scope!="screen" or p.kind not in [desired,"veil"] or p.until<=s.rt.ticks:continue
		if p.source==b.uid or p.source in s.ids and not w.Realtime.Group.opposing(s,p.source,b.uid):return 2.0/3.0 if s.get("group",false) else 0.5
	return 1.0
static func pulse_kind(p:Dictionary,types:Array,ground:bool)->float:
	if GMAX_RESIDUAL.has(p.kind):return 0.0 if GMAX_RESIDUAL[p.kind] in types else -100.0/6.0
	if p.kind=="sand" and not types.any(func(t):return t in ["ROCK","GROUND","STEEL"]):return -6.25
	if p.kind=="hail" and "ICE" not in types:return -6.25
	if p.kind=="grass" and ground or p.kind in ["aqua_ring","ingrain"]:return 6.25
	return 0.0
static func target_step(w,s:Dictionary,p:Dictionary)->bool:
	var tick:int=s.rt.ticks
	var b:Dictionary=w.animals[p.target];var a:Dictionary=w.animals[p.source]
	if b.hp<=0 or a.hp<=0 or s.rt.get("retired",{}).has(p.target) or s.rt.get("retired",{}).has(p.source):
		w.event("skill_target_condition_end",p.target,{"session":s.id,"tick":tick,"condition":p,"reason":"unavailable"})
		return true
	if p.kind in ["lockon","grounded","identified_ghost","identified_dark","embargo","corrode","quash","attract","spotlight"]:return tick>=p.until
	if p.kind=="drowsy":
		if tick<p.until:return false
		var before:String=b.status;var ability:String=w.Realtime.TransformSkill.ability(b,w)
		var guard:=status_guard(w,b,"SLEEP")
		var applied:bool=before=="NONE" and ability not in ["INSOMNIA","VITALSPIRIT","SWEETVEIL"] and guard.is_empty()
		if applied:b.status="SLEEP";b.status_turns=3
		w.event("skill_target_condition_pulse",p.target,{"session":s.id,"tick":tick,"condition":p,"before":before,"ability":ability,"guard":guard,"applied":applied})
		return true
	if tick>=p.until:return true
	if p.kind=="nightmare" and b.status!="SLEEP":
		w.event("skill_target_condition_end",p.target,{"session":s.id,"tick":tick,"condition":p,"reason":"awake"});return true
	if tick>p.start and (tick-int(p.start))%INTERVAL==0:
		var before:float=float(b.hp)+float(b.hp_residual)
		var cap:=Vitals.maximum(b)
		var target_guard:bool=not w.Realtime.Program.AbilityEffects.indirect_allowed(w,b)
		if not target_guard:Vitals.harm(w,b,25.0 if p.kind=="nightmare" else 12.5)
		var loss:=maxf(0.0,before-float(b.hp)-float(b.hp_residual))
		var policy:Dictionary=w.Realtime.Program.AbilityEffects.drain_policy(w,a,b)
		var ooze:bool=p.kind=="leech" and policy.mode=="harm"
		var gain:Dictionary=w.Realtime.Recovery.support(a,0.0 if ooze or p.kind=="nightmare" or not policy.allowed else loss/float(Vitals.maximum(a)))
		var source_guard:bool=ooze and not policy.allowed
		if ooze and not source_guard:
			Vitals.harm(w,a,100.0*loss/float(gain.cap))
			gain.after=float(a.hp)+float(a.hp_residual)
		var receipt:Dictionary={"session":s.id,"tick":tick,"condition":p,"before":before,"after":float(b.hp)+float(b.hp_residual),"cap":cap,"gain":gain}
		if ooze:receipt.liquid_ooze=true
		if target_guard:receipt.target_magic_guard=true
		if source_guard:receipt.source_magic_guard=true
		w.event("skill_target_condition_pulse",p.target,receipt)
		if p.kind=="leech" and not ooze and float(gain.after)>float(gain.before):
			w.Realtime.Program.Partner.cue(w,s,a,"seed",b.uid,int(p.attack),p.move)
		if a.hp==0:w.Motor.knockout_air(w,a);w.Realtime.note_knockout(s)
		if b.hp==0:w.Motor.knockout_air(w,b);w.Realtime.note_knockout(s)
	return false
static func debit(w,s:Dictionary,a:Dictionary,p:Dictionary,percent:float,hit:int=0)->void:
	if a.hp<=0 or not a.alive:return
	var cap:=Vitals.maximum(a);var before:float=float(a.hp)+float(a.hp_residual)
	Vitals.harm(w,a,percent)
	w.event("skill_condition_hp",a.uid,{"session":s.id,"tick":s.rt.ticks,"field":p.duplicate(true),"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap,"hit":hit})
	if a.hp==0:w.Motor.knockout_air(w,a);w.Realtime.note_knockout(s)
static func delayed_impact(w,s:Dictionary,p:Dictionary)->void:
	var r:Dictionary=p.support[0]
	if not w.animals.has(r.target) or not w.animals.has(p.source):return
	var b:Dictionary=w.animals[r.target];var a:Dictionary=w.animals[p.source]
	if not w.Realtime.Group.available_target(w,s,b.uid):return
	var at:=Motor.point(b);var center:=Motor.unpack(r.center)
	var contact:bool=at.distance_to(center)<=32.0 and w.Habitat.sight_clear(w,Vector3(center.x,center.y,0),Motor.point3(w,b))
	var cap:=Vitals.maximum(b);var before:float=float(b.hp)+float(b.hp_residual)
	var amount:int=w.Realtime.damage(w,a,b,{"base":p.move,"carrier":"self_boost","mix":{Rules.FIELD_RULES[p.move].type:100}}) if contact else 0
	if amount>0:w.Realtime.Items.damage_exact(w,b,amount)
	w.event("skill_delayed_impact",b.uid,{"session":s.id,"tick":s.rt.ticks,"field":p.duplicate(true),"at":Motor.pack(at),"contact":contact,"amount":amount,"cap":cap,"before":before,"after":float(b.hp)+float(b.hp_residual)})
	if b.hp==0:w.Realtime.note_knockout(s)
static func volatile_step(w,s:Dictionary,p:Dictionary)->void:
	var tick:int=s.rt.ticks
	if p.kind=="perish" and tick==p.until:
		for r in p.support:
			if not s.rt.get("retired",{}).has(r.uid):debit(w,s,w.animals[r.uid],p,100.0)
	elif p.kind=="curse" and p.support[0].has("target") and tick<=p.until and tick>p.start and (tick-int(p.start))%INTERVAL==0:
		var uid:String=p.support[0].target
		if not s.rt.get("retired",{}).has(uid):debit(w,s,w.animals[uid],p,25.0)
static func on_direct_ko(w,s:Dictionary,a:Dictionary,b:Dictionary,hit:int)->void:
	if b.hp>0 or a.hp<=0:return
	var grudge:=active(s,key("self","grudge",b.uid))
	if not grudge.is_empty():
		var before:float=a.energy
		preload("res://runtime/ecology/ecology_size.gd").pay_energy(a,0.0)
		w.event("skill_grudge_spent",a.uid,{"session":s.id,"tick":s.rt.ticks,"field":grudge,"hit":hit,"before":before,"after":a.energy})
		s.rt.conditions.erase(condition_key(grudge))
	var k:=key("self","destiny",b.uid)
	var p:=active(s,k)
	if p.is_empty():return
	debit(w,s,a,p,100.0,hit)
	s.rt.conditions.erase(k)
static func clear_bond(w,s:Dictionary,a:Dictionary,move:String)->void:
	var k:=key("self","destiny",a.uid)
	var p:=active(s,k)
	if p.is_empty():return
	w.event("skill_condition_spent",a.uid,{"session":s.id,"tick":s.rt.ticks,"field":p,"move":move})
	s.rt.conditions.erase(k)
static func step(w,s:Dictionary)->void:
	if int(s.rt.ticks)>0 and int(s.rt.ticks)%INTERVAL==0:AbilityEffects.healer_pulse(w,s)
	if not s.rt.has("conditions"):return
	for k in s.rt.conditions.keys():
		var p:Dictionary=s.rt.conditions[k];var tick:int=s.rt.ticks
		if p.kind in ["perish","curse"]:volatile_step(w,s,p)
		if p.scope=="target":
			if target_step(w,s,p):s.rt.conditions.erase(k)
			continue
		if p.kind=="magnet_rise" and tick<p.until and not forced_ground(s,p.source):
			var a:Dictionary=w.animals[p.source]
			if a.hp>0 and not a.has("rt_air") and not a.has("rt_jump"):Motor.Jump.begin_magnetic(w,s,a,p)
		if tick>=p.until:
			if p.kind=="delayed_impact":delayed_impact(w,s,p)
			if p.kind=="wish":
				var row:Dictionary=p.support[0]
				var candidates:Array=s.ids.filter(func(uid):return not w.Realtime.Group.opposing(s,p.source,uid) and w.Realtime.Group.available_target(w,s,uid))
				var closest:="";var distance:=32.001
				for uid in candidates:
					var d:=Motor.point(w.animals[uid]).distance_to(Motor.unpack(row.center))
					if d<distance:closest=uid;distance=d
				if closest!="" and not w.Realtime.Secondary.heal_blocked(w,w.animals[closest]):
					var b:Dictionary=w.animals[closest];var cap:=Vitals.maximum(b);var before:float=float(b.hp)+float(b.hp_residual)
					Vitals.change(b,float(row.cap)*50.0/float(cap))
					w.event("skill_wish_healed",closest,{"session":s.id,"tick":tick,"field":p.duplicate(true),"at":Motor.pack(Motor.point(b)),"cap":cap,"before":before,"after":float(b.hp)+float(b.hp_residual)})
			s.rt.conditions.erase(k);continue
		if p.scope=="hazard":
			if hazard_step(w,s,p):s.rt.conditions.erase(k)
			continue
		if tick<=p.start or (tick-int(p.start))%INTERVAL!=0 or p.kind not in ["sun","rain","snow","sand","hail","grass","aqua_ring","ingrain"] and not GMAX_RESIDUAL.has(p.kind):continue
		if p.scope=="weather" and weather_nullifier(w,s)!="":continue
		for uid in s.ids:
			if p.scope=="self" and uid!=p.source:continue
			if GMAX_RESIDUAL.has(p.kind) and not w.Realtime.Group.opposing(s,p.source,uid):continue
			var a:Dictionary=w.animals[uid]
			if a.hp<=0 or not a.alive or s.rt.get("retired",{}).has(uid):continue
			var types:Array=w.Realtime.TransformSkill.types(w,a);var ground:=grounded(w,a)
			var ability:String=w.Realtime.TransformSkill.ability(a,w)
			var delta:=pulse_kind(p,types,ground)
			if GMAX_RESIDUAL.has(p.kind) and not AbilityEffects.indirect_allowed(w,a):continue
			if p.kind in WEATHER:
				delta=AbilityEffects.weather_delta(ability,p.kind,delta)
				if ability=="HYDRATION" and p.kind=="rain" and a.status!="NONE":
					var before_status:String=a.status
					a.status="NONE";a.status_turns=0
					w.event("ability_weather_cure",uid,{"session":s.id,"tick":tick,"ability":ability,"status":before_status})
			if delta==0 or delta>0 and w.Realtime.Secondary.heal_blocked(w,a):continue
			var before:float=float(a.hp)+float(a.hp_residual)
			if delta>0:Vitals.change(a,delta)
			else:Vitals.harm(w,a,-delta)
			var receipt:Dictionary={"session":s.id,"tick":tick,"field":p,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":Vitals.maximum(a),"types":types,"grounded":ground}
			if p.kind in WEATHER:receipt.ability=ability
			w.event("skill_environment_pulse",uid,receipt)
			if a.hp==0:w.Motor.knockout_air(w,a);w.Realtime.note_knockout(s)
	if s.rt.conditions.is_empty():s.rt.erase("conditions")
static func valid_magnets(actors:Dictionary,events:Array)->bool:
	var grants:Dictionary={}
	for e in events:
		if e.kind!="battle_action":continue
		var p:Dictionary=e.data.get("rt",{}).get("field_condition",{})
		if p.get("kind")=="magnet_rise" and valid_receipt(p,e.data):
			grants[e.data.session+"|"+e.uid+"|"+str(int(p.attack))]=p
	for uid in actors:
		var a:Dictionary=actors[uid];var j:Dictionary=a.get("rt_jump",{})
		if not j.has("magnet"):continue
		var p:Dictionary=j.magnet
		if not valid_state(p) or p.kind!="magnet_rise" or p.source!=uid or not same(grants.get(j.session+"|"+uid+"|"+str(int(p.attack)),{}),p):return false
	return true
static func valid_active(duels:Dictionary,events:Array)->bool:
	var history:Dictionary={};var seen:Dictionary={};var cast_grants:Dictionary={};var hit_history:Dictionary={};var releases:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		var magnetic_proof:Dictionary=d.get("rt",{})
		if e.kind=="z_power_settled" and d.has("field"):
			var p:Variant=d.field
			if not valid_state(p) or p.move!="PSYCHICTERRAIN" or p.source!=e.uid or p.attack!=d.attack or d.get("conversion",{}).get("move")!="GENESISSUPERNOVA" or d.get("damage",0)<=0:return false
			history[d.session+"|"+condition_key(p)]=p.duplicate(true)
		if e.kind=="z_power_released" and d.has("field"):
			var p:Variant=d.field
			var expected:String={"crit2":"FOCUSENERGY","redirect":"FOLLOWME"}.get(d.get("conversion",{}).get("effect",""),"")
			if expected=="" or not valid_state(p) or p.move!=expected or p.source!=e.uid or p.attack!=d.attack or p.start!=d.tick:return false
			history[d.session+"|"+condition_key(p)]=p.duplicate(true)
		if e.kind=="dynamax_effect_applied" and d.get("move") in ["GMAXCUDDLE","GMAXCHISTRIKE"]:
			if not load("res://runtime/ecology/ecology_special_battle.gd").valid_max_effect(d):return false
			for row in d.special:
				var p:Dictionary=row.field
				if p.kind=="attract" and p.source!=e.uid:return false
				if duels.has(d.session):
					var s:Dictionary=duels[d.session]
					if row.uid not in s.ids or preload("res://runtime/ecology/ecology_skill_group.gd").opposing(s,e.uid,row.uid)!=(p.kind=="attract"):return false
				var k:String=d.session+"|"+condition_key(p)
				if p.kind=="chi_strike":
					var old:Dictionary=history.get(k,{})
					var before:int=int(old.get("support",[{"stages":0}])[0].stages) if old.get("until",0)>p.start else 0
					if row.before!=before:return false
				history[k]=p.duplicate(true)
		if e.kind=="dynamax_effect_applied" and d.has("field"):
			var p:Variant=d.field
			if not preload("res://runtime/ecology/ecology_special_battle.gd").valid_max_effect(d) or not valid_state(p) or p.source!=e.uid or p.attack!=d.attack or p.start!=d.tick:return false
			history[d.session+"|"+condition_key(p)]=p.duplicate(true)
		if e.kind=="ability_weather_started":
			var p:Variant=d.get("field")
			if d.get("ability")!="DROUGHT" or not d.get("session") is String or not valid_state(p) or p.attack!=0 or p.source!=e.uid:return false
			history[d.session+"|weather"]=p.duplicate(true)
		if e.kind in ["hit","battle_action","skill_area_contact"]:
			for side in ["source","target"]:
				var witness:Variant=magnetic_proof.get("magnet_"+side)
				if witness==null:continue
				var uid:String=(d.attacker if side=="source" else e.uid) if e.kind=="hit" else (e.uid if side=="source" else d.target)
				if not valid_state(witness) or witness.kind!="magnet_rise" or witness.source!=uid or witness.start>magnetic_proof.tick or not same(history.get(d.session+"|"+condition_key(witness),{}),witness):return false
		if e.kind=="hit":hit_history[int(d.serial)]=e
		if e.kind=="ability_cute_charm":
			var p:Dictionary=d.get("condition",{});var h:Dictionary=hit_history.get(int(d.get("hit",0)),{})
			if not d.get("session") is String or not Stamina.integer(d.get("roll")) or d.roll<1 or d.roll>30 or not valid_target_state(p) or p.move!="ATTRACT" or p.target!=e.uid:return false
			if h.is_empty() and events.size()<500 or not h.is_empty() and (h.uid!=p.source or h.data.attacker!=e.uid or h.data.session!=d.session or h.data.rt.attack!=p.attack or h.data.rt.tick!=p.start):return false
			var k:String=d.session+"|"+condition_key(p)
			if history.get(k,{}).get("until",0)>p.start:return false
			history[k]=p
		if e.kind=="rt_move_released":
			releases[d.session+"|"+e.uid+"|"+str(int(d.tick))]=d
			if d.move=="UPROAR":
				var p:Variant=d.get("uproar")
				if not valid_state(p) or p.kind!="uproar" or p.source!=e.uid or p.attack!=d.attack or p.start!=d.tick:return false
				history[d.session+"|"+condition_key(p)]=p
			elif d.has("uproar"):return false
		if e.kind=="battle_action" and d.move=="UPROAR":
			history.erase(d.session+"|"+key("self","uproar",e.uid))
		if e.kind=="skill_grudge_spent":
			var p:Variant=d.get("field")
			if not valid_state(p) or p.kind!="grudge" or p.until<=d.tick or not Vitals.bounded(d.get("before"),0,100) or d.get("after")!=0:return false
			var k:String=d.session+"|"+condition_key(p)
			var h:Dictionary=hit_history.get(int(d.hit),{})
			if not same(history.get(k,{}),p) or h.is_empty() or h.uid!=p.source or h.data.attacker!=e.uid or h.data.hp_after!=0 or h.data.session!=d.session or h.data.rt.tick!=d.tick:return false
			history.erase(k)
		elif e.kind=="skill_condition_spent":
			var p:Variant=d.get("field")
			if not valid_state(p) or p.kind!="destiny" or p.source!=e.uid or p.start>d.tick or p.until<=d.tick:return false
			var k:String=d.session+"|"+condition_key(p)
			if not same(history.get(k,{}),p) or releases.get(d.session+"|"+e.uid+"|"+str(int(d.tick)),{}).get("move")!=d.move:return false
			history.erase(k)
		elif e.kind=="skill_condition_hp":
			var p:Variant=d.get("field")
			if not valid_state(p) or not d.get("session") is String or not Stamina.integer(d.get("tick")) or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap) or d.before<=0 or not Stamina.integer(d.get("hit")):return false
			var k:String=d.session+"|"+condition_key(p)
			if not same(history.get(k,{}),p):return false
			var serial:String=k+"|"+e.uid+"|"+str(int(d.tick))
			if seen.has(serial):return false
			seen[serial]=true
			var percent:=100.0
			match p.kind:
				"perish":
					if d.tick!=p.until or d.hit!=0 or not p.support.any(func(r):return r.uid==e.uid):return false
				"curse":
					if not p.support[0].has("target") or p.support[0].target!=e.uid or d.hit!=0 or d.tick<=p.start or d.tick>p.until or (int(d.tick)-int(p.start))%INTERVAL!=0:return false
					percent=25.0
				"destiny":
					var h:Dictionary=hit_history.get(int(d.hit),{})
					if h.is_empty() or h.uid!=p.source or h.data.attacker!=e.uid or h.data.hp_after!=0 or h.data.session!=d.session or h.data.rt.tick!=d.tick or p.until<=d.tick:return false
					history.erase(k)
				_:return false
			if absf(float(d.after)-maxf(0.0,float(d.before)-float(d.cap)*percent/100.0))>0.00001:return false
		elif e.kind=="rt_move_released" and d.has("field_grants"):
			if not d.field_grants is Array or d.field_grants.is_empty() or d.field_grants.size()>NEXT_CAST.size():return false
			var prior_kinds:Array=[]
			for p in d.field_grants:
				if not valid_state(p) or p.kind not in NEXT_CAST or (p.support[0].uid!=e.uid if p.kind in ["helping_hand","accelerate_ally"] else p.source!=e.uid) or p.kind in prior_kinds or p.start>d.tick or p.until<=d.tick or not eligible_cast(p.kind,d.get("program",{}),true):return false
				var k:String=d.session+"|"+condition_key(p)
				if not same(history.get(k,{}),p):return false
				prior_kinds.append(p.kind);history.erase(k)
			var stock_grants:Array=d.field_grants.filter(func(p):return p.kind=="stockpile")
			if not stock_grants.is_empty():
				if not d.get("stock_spent") is Dictionary or d.stock_spent.size()!=2:return false
				for stat in stock_bonuses(stock_grants[0]):
					if not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_delta(d.stock_spent.get(stat),-float(stock_bonuses(stock_grants[0])[stat])):return false
			elif d.has("stock_spent"):return false
			cast_grants[d.session+"|"+str(int(d.attack))]=d.field_grants
		elif e.kind=="hit" and d.get("rt",{}).has("endure"):
			var p:Dictionary=d.rt.endure
			if not valid_state(p) or p.kind!="endure" or p.source!=e.uid or p.start>d.rt.tick or p.until<=d.rt.tick or d.hp_after!=1 or not same(history.get(d.session+"|"+condition_key(p),{}),p):return false
		elif e.kind=="battle_action" and d.get("rt",{}).has("field_condition"):
			var p:Dictionary=d.rt.field_condition
			if not valid_receipt(p,d) or p.source!=e.uid:return false
			if p.has("support") and duels.has(d.session):
				var s:Dictionary=duels[d.session]
				for row in p.support:
					if row.uid not in s.ids or p.kind not in ["perish","rototiller"] and preload("res://runtime/ecology/ecology_skill_group.gd").opposing(s,e.uid,row.uid):return false
			if p.scope=="hazard":
				var prior:Dictionary=history.get(d.session+"|"+condition_key(p),{})
				if int(prior.get("until",0))<=p.start:prior={}
				if int(p.support[0].layers)!=(1 if prior.is_empty() else int(prior.support[0].layers)+1) or not prior.is_empty() and p.support[0].center!=prior.support[0].center:return false
				if duels.has(d.session):
					var s:Dictionary=duels[d.session]
					for uid in p.support[0].inside:
						if uid not in s.ids or not preload("res://runtime/ecology/ecology_skill_group.gd").opposing(s,p.source,uid):return false
			elif p.kind=="stockpile":
				var prior:Dictionary=history.get(d.session+"|"+condition_key(p),{})
				if int(prior.get("until",0))<=p.start:prior={}
				if count_stock(p)!=count_stock(prior)+1:return false
				for stat in stock_bonuses(p):
					var change:Dictionary=p.support[0].changes[stat]
					if absf(float(stock_bonuses(p)[stat])-float(stock_bonuses(prior)[stat])-float(change.before)+float(change.after))>0.000001:return false
			elif p.kind=="swallow":
				var grants:Array=cast_grants.get(d.session+"|"+str(int(d.rt.attack)),[]).filter(func(g):return g.kind=="stockpile")
				if grants.is_empty() or count_stock(grants[0])!=p.support[0].count:return false
			history[d.session+"|"+condition_key(p)]=p.duplicate(true)
		elif e.kind=="battle_action" and d.move=="GROWTH" and d.get("rt",{}).has("boost"):
			var p:Dictionary=history.get(d.session+"|weather",{})
			var sunny:bool=p.get("kind","")=="sun" and int(p.get("until",0))>d.rt.tick and not d.rt.has("weather_nullifier")
			if d.rt.boost.get("scale",10000)!=(10000 if sunny else 5000):return false
		elif e.kind=="battle_action" and d.move in ["MOONLIGHT","SYNTHESIS","MORNINGSUN"] and d.get("rt",{}).has("heal"):
			var p:Dictionary=history.get(d.session+"|weather",{})
			var expected:String=p.get("kind","") if int(p.get("until",0))>d.rt.tick and not d.rt.has("weather_nullifier") else ""
			if d.rt.heal.get("weather","")!=expected:return false
		elif e.kind in ["battle_action","skill_area_contact","skill_paralysis","skill_combo_status"]:
			var r:Dictionary=d.get("rt",{})
			if r.has("screens_broken") or r.has("protections_broken"):
				var shields:Variant=r.get("screens_broken",r.get("protections_broken"))
				var screen_mode:bool=r.has("screens_broken")
				if (d.move not in ["BRICKBREAK","RAGINGBULL"] if screen_mode else d.move!="FEINT") or r.reason!="contact" or not shields is Array or shields.size()>8:return false
				for p in shields:
					if not valid_state(p) or (p.scope!="screen" if screen_mode else p.kind not in ["quick_guard","wide_guard"]) or p.until<=r.tick or p.start>r.tick:return false
					var k:String=d.session+"|"+key(p.scope,p.kind,p.source)
					if not history.has(k) or not same(history[k],p):return false
					var s:Dictionary=duels.get(d.session,{})
					if p.source!=d.target and not s.is_empty() and (not s.get("group",false) or p.source not in s.ids or preload("res://runtime/ecology/ecology_skill_group.gd").opposing(s,p.source,d.target)):return false
					history.erase(k)
			if r.has("substitute"):
				if not valid_substitute(d):return false
				var q:Dictionary=r.substitute;var p:Dictionary=q.field
				var k:String=d.session+"|"+condition_key(p)
				if not same(history.get(k,{}),p):return false
				if q.after==0:history.erase(k)
				else:history[k].support[0].shield=q.after
			if r.has("field_block"):
				var p:Dictionary=r.field_block
				if not valid_state(p) or p.kind not in ["quick_guard","wide_guard","psychic"] or not history_guard(history,duels,p,d.session,d.target,int(r.tick)):return false
			if r.has("magic_coat"):
				if not valid_reflection(d) or not same(history.get(d.session+"|"+condition_key(r.magic_coat),{}),r.magic_coat):return false
			var secondary:Dictionary=r.get("secondary",{})
			if secondary.has("cleanup"):
				for p in secondary.cleanup.fields:
					if not valid_state(p) or p.until<=r.tick or p.start>r.tick:return false
					if p.kind=="leech" and p.target!=e.uid or p.kind not in ["leech","spikes","stealth_rock","toxic_spikes"]:return false
					var k:String=d.session+"|"+condition_key(p)
					if not same(history.get(k,{}),p):return false
					history.erase(k)
			if secondary.get("kind")=="target_condition" and secondary.get("applied",false):
				var p:Dictionary=secondary.condition
				if not valid_target_state(p) or p.source!=(d.target if r.has("magic_coat") else e.uid) or p.target!=(e.uid if r.has("magic_coat") else d.target) or p.start!=r.tick or p.attack!=r.attack:return false
				history[d.session+"|"+condition_key(p)]=p
			var attempts:Array=r.get("payload_status_attempts",[])
			if r.has("payload_status") and attempts.is_empty():attempts=[r.payload_status]
			for p in attempts+[r.get("status_effect",{}),r.get("secondary",{}),d if e.kind=="skill_paralysis" else {}]:
				if not p.has("field_guard"):continue
				var target:String=e.uid if e.kind=="skill_paralysis" or r.has("magic_coat") else d.target
				var tick:int=r.get("tick",d.get("tick",-1))
				if not valid_guard(p.field_guard,"mist" if p==r.get("secondary",{}) else str(p.get("status","PARALYSIS"))) or not history_guard(history,duels,p.field_guard,d.session,target,tick):return false
		elif e.kind=="battle_action" and d.move=="DEFOG" and d.get("rt",{}).has("fields_cleared"):
			if d.rt.reason!="contact" or not d.rt.fields_cleared is Array:return false
			for p in d.rt.fields_cleared:
				if not valid_state(p) or p.until<=d.rt.tick or not (p.scope in ["terrain","hazard","screen"] or p.kind in ["safeguard","mist"]):return false
				var k:String=d.session+"|"+condition_key(p)
				if not same(history.get(k,{}),p):return false
				history.erase(k)
		elif e.kind=="skill_terrain_cleared":
			var p:Variant=d.get("field")
			if not valid_state(p) or p.scope!="terrain" or d.move not in ["ICESPINNER","STEELROLLER"] or p.until<=d.tick or not same(history.get(d.session+"|terrain",{}),p):return false
			history.erase(d.session+"|terrain")
		elif e.kind=="skill_wish_healed":
			var p:Variant=d.get("field")
			if not valid_state(p) or p.kind!="wish" or d.get("tick")!=p.until or not Motor.valid_pair(d.get("at"),Coordinates.MAX_COORD) or Motor.unpack(d.at).distance_to(Motor.unpack(p.support[0].center))>32.001 or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or d.before<=0 or not Vitals.bounded(d.get("after"),0,d.cap):return false
			var k:String=d.session+"|"+condition_key(p)
			if not same(history.get(k,{}),p) or absf(float(d.after)-minf(float(d.cap),float(d.before)+float(p.support[0].cap)*0.5))>0.00001:return false
			if duels.has(d.session) and preload("res://runtime/ecology/ecology_skill_group.gd").opposing(duels[d.session],p.source,e.uid):return false
			history.erase(k)
		elif e.kind=="skill_delayed_impact":
			var p:Variant=d.get("field")
			if not valid_state(p) or p.kind!="delayed_impact" or not d.get("session") is String or d.get("tick")!=p.until or e.uid!=p.support[0].target or not Motor.valid_pair(d.get("at"),Coordinates.MAX_COORD) or not d.get("contact") is bool:return false
			var k:String=d.session+"|"+condition_key(p)
			if not same(history.get(k,{}),p) or not Stamina.integer(d.get("amount")) or d.amount<0 or d.amount>10000 or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or d.before<=0 or not Vitals.bounded(d.get("after"),0,d.cap):return false
			if d.contact and Motor.unpack(d.at).distance_to(Motor.unpack(p.support[0].center))>32.0 or not d.contact and d.amount!=0 or absf(float(d.after)-maxf(0.0,float(d.before)-float(d.amount)))>0.00001:return false
			history.erase(k)
		elif e.kind=="skill_hazard_transition":
			var p:Variant=d.get("field")
			if not valid_state(p) or p.scope!="hazard" or not d.get("session") is String or not Stamina.integer(d.get("tick")) or d.tick<=p.start or d.tick>=p.until or not Motor.valid_pair(d.get("at"),Coordinates.MAX_COORD) or not d.get("inside") is bool or d.inside!=hazard_inside(p,Motor.unpack(d.at)) or d.inside==(e.uid in p.support[0].inside) or e.uid==p.source or d.has("effect")!=d.inside:return false
			var k:String=d.session+"|"+condition_key(p)
			if not same(history.get(k,{}),p):return false
			var sk:String=k+"|"+e.uid+"|"+str(int(d.tick))
			if seen.has(sk):return false
			seen[sk]=true
			if duels.has(d.session):
				var s:Dictionary=duels[d.session]
				if e.uid not in s.ids or not preload("res://runtime/ecology/ecology_skill_group.gd").opposing(s,p.source,e.uid):return false
			var q:Dictionary=history[k]
			if d.inside:
				if not d.effect is Dictionary or not d.effect.get("absorb") is bool:return false
				if not d.effect.get("guard",{}).is_empty() and not history_guard(history,duels,d.effect.guard,d.session,e.uid,int(d.tick)):return false
				if d.effect.absorb:history.erase(k)
				else:q.support[0].inside.append(e.uid);q.support[0].inside.sort()
			else:q.support[0].inside.erase(e.uid)
		elif e.kind in ["skill_target_condition_pulse","skill_target_condition_end"]:
			var p:Variant=d.get("condition")
			if not valid_target_state(p) or p.target!=e.uid or not d.get("session") is String or not Stamina.integer(d.get("tick")) or d.tick<=p.start:return false
			var k:String=d.session+"|"+condition_key(p)
			if not same(history.get(k,{}),p):return false
			var serial:String=k+"|"+str(int(d.tick))
			if seen.has(serial):return false
			seen[serial]=true
			if e.kind=="skill_target_condition_end":
				if d.get("reason")!="unavailable" and (d.get("reason")!="awake" or p.kind!="nightmare"):return false
				history.erase(k);continue
			if p.kind=="drowsy":
				if d.tick!=p.until or not d.get("before") is String or not d.get("ability") is String or not d.get("guard") is Dictionary or not d.get("applied") is bool:return false
				if not d.guard.is_empty() and (not valid_guard(d.guard,"SLEEP") or not history_guard(history,duels,d.guard,d.session,e.uid,int(d.tick))):return false
				if d.applied!=(d.before=="NONE" and d.ability not in ["INSOMNIA","VITALSPIRIT","SWEETVEIL"] and d.guard.is_empty()):return false
				history.erase(k)
			else:
				if d.tick>=p.until or (int(d.tick)-int(p.start))%INTERVAL!=0 or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap) or not d.get("gain") is Dictionary or not Stamina.integer(d.gain.get("cap")) or d.gain.cap<1:return false
				if d.has("target_magic_guard") and d.target_magic_guard!=true:return false
				var expected:float=float(d.before) if d.get("target_magic_guard",false) else maxf(0.0,float(d.before)-float(d.cap)/(4.0 if p.kind=="nightmare" else 8.0))
				if absf(float(d.after)-expected)>0.00001:return false
				if d.has("source_magic_guard") and (d.source_magic_guard!=true or not d.has("liquid_ooze")):return false
				if d.has("liquid_ooze"):
					if d.liquid_ooze!=true or p.kind!="leech" or not Vitals.bounded(d.gain.get("before"),0,d.gain.cap) or not Vitals.bounded(d.gain.get("after"),0,d.gain.cap):return false
					var gain_expected:float=float(d.gain.before) if d.get("source_magic_guard",false) else maxf(0.0,float(d.gain.before)-float(d.before)+float(d.after))
					if absf(float(d.gain.after)-gain_expected)>0.00001:return false
				elif not preload("res://runtime/ecology/ecology_skill_recovery.gd").valid_support(d.gain,0.0 if p.kind=="nightmare" or d.gain.before==d.gain.after else (float(d.before)-float(d.after))/float(d.gain.cap)):return false
		elif e.kind=="skill_area_guard":
			var p:Variant=d.get("field")
			if not valid_state(p) or p.kind!="wide_guard" or not history_guard(history,duels,p,d.session,e.uid,int(d.tick)):return false
		elif e.kind=="skill_environment_pulse":
			var p:Variant=d.get("field")
			if not valid_state(p) or not d.get("session") is String or not Stamina.integer(d.get("tick")) or d.tick<=p.start or d.tick>=p.until or (int(d.tick)-int(p.start))%INTERVAL!=0 or not d.get("types") is Array or not d.get("grounded") is bool or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap):return false
			var k:String=d.session+"|"+key(p.scope,p.kind,p.source)
			if history.has(k) and not same(history[k],p):return false
			var serial:String=k+"|"+e.uid+"|"+str(int(d.tick))
			if seen.has(serial):return false
			seen[serial]=true
			if p.scope=="self" and e.uid!=p.source:return false
			if GMAX_RESIDUAL.has(p.kind) and duels.has(d.session) and not preload("res://runtime/ecology/ecology_skill_group.gd").opposing(duels[d.session],p.source,e.uid):return false
			var delta:=pulse_kind(p,d.types,d.grounded)
			if d.has("ability"):
				if not d.ability is String or p.kind not in WEATHER:return false
				delta=AbilityEffects.weather_delta(d.ability,p.kind,delta)
			if delta==0 or absf(float(d.after)-clampf(float(d.before)+float(d.cap)*delta/100.0,0.0,float(d.cap)))>0.00001:return false

	for s in duels.values():
		if s.phase!="realtime":continue
		for uid in s.ids:
			var attack:Dictionary=s.rt.motors[uid].attack
			if not attack.is_empty() and attack.get("field_grants",[])!=cast_grants.get(s.id+"|"+str(int(attack.id)),[]):return false
		var current_fields:Dictionary=s.rt.get("conditions",{})
		for k in current_fields:
			var p:Variant=current_fields[k]
			if not valid_state(p) or p.source not in s.ids or p.start>s.rt.ticks or p.attack>s.rt.launched or p.until<=s.rt.ticks or (p.scope=="target" and p.target not in s.ids) or k!=condition_key(p) or not same(p,history.get(s.id+"|"+k,{})):return false
		for k in history:
			if not k.begins_with(s.id+"|"):continue
			var p:Dictionary=history[k]
			if p.until>s.rt.ticks and not same(p,current_fields.get(k.trim_prefix(s.id+"|"),{})):return false
	return true
