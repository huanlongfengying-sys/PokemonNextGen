extends RefCounted
## Native held item rules operate on the existing held_item and canonical HP.
## No acquisition, duplicated inventory, PP, or synthetic item generation.
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const SELF_COSTS=preload("res://runtime/ecology/ecology_skill_registry.gd").SELF_COSTS
const EXCHANGE=preload("res://runtime/ecology/ecology_skill_registry.gd").VITAL_EXCHANGE
const Use=preload("res://runtime/pokemon_item_use.gd")
# Compatibility view for callers enumerating the original type boosters.
# The actual rule lives in the same item definition as use and triggers.
static var TYPE_BOOST:Dictionary=type_boosters()
static func type_boosters()->Dictionary:
	var out:Dictionary={}
	for id in Use.held_rules:
		var rule:Dictionary=Use.held_rules[id]
		if rule.get("types",{}).size()==1 and not rule.has("species"):out[id]=rule.types.keys()[0]
	return out
# Separate physical ownership from implemented effects. All legal native
# non-important items may occupy the canonical slot; unported effects
# stay inert rather than disabling the actor's combat admission.
static var native_holdable:Dictionary={}
static var hold_mutex:=Mutex.new()
static func install_holdable(rows:Dictionary)->void:
	hold_mutex.lock()
	if native_holdable.is_empty():
		var allowed:Dictionary={}
		for id in rows:
			var row:Dictionary=rows[id]
			if not str(id).begins_with("DMIF_") and "KeyItem" not in row.get("flags",[]) and int(row.get("field_use",0)) not in [3,4]:allowed[id]=true
		native_holdable=allowed
	hold_mutex.unlock()
static func has_effect(item:String)->bool:
	return not Use.held_rule(item).is_empty()
static func supported(item:String)->bool:
	return item=="" or has_effect(item) or native_holdable.has(item)
static func wild_pool_item(row:Dictionary,roll:int,rng:RandomNumberGenerator)->String:
	var common:Array=row.get("wild_item_common",[])
	var uncommon:Array=row.get("wild_item_uncommon",[])
	var rare:Array=row.get("wild_item_rare",[])
	var pool:Array=common if common==uncommon and uncommon==rare or roll<50 else uncommon if roll<55 else rare if roll<56 else []
	if pool.is_empty():return ""
	return str(pool[rng.randi_range(0,pool.size()-1)])
static func initialize_wild_item(w,a:Dictionary)->void:
	if a.is_egg or not a.alive or a.species_id=="HUMAN" or a.held_item!="" or not a.parents.is_empty():return
	var row:Dictionary=w.individual.species(a)
	if row.get("wild_item_common",[]).is_empty() and row.get("wild_item_uncommon",[]).is_empty() and row.get("wild_item_rare",[]).is_empty():return
	# Independent per-founder draw: world ecology RNG ordering stays intact.
	var rng:=RandomNumberGenerator.new();rng.seed=hash(a.uid+":"+str(a.personal_id)+":native_wild_item")
	var id:=wild_pool_item(row,rng.randi_range(0,99),rng)
	if id!="" and supported(id) and w.individual.catalog.has_record("items",id):a.held_item=id
const NATURAL_GIFTS={"CHERIBERRY":["FIRE",80],"CHESTOBERRY":["WATER",80],"PECHABERRY":["ELECTRIC",80],"RAWSTBERRY":["GRASS",80],"ASPEARBERRY":["ICE",80],"LEPPABERRY":["FIGHTING",80],"ORANBERRY":["POISON",80],"PERSIMBERRY":["GROUND",80],"LUMBERRY":["FLYING",80],"SITRUSBERRY":["PSYCHIC",80],"FIGYBERRY":["BUG",80],"WIKIBERRY":["ROCK",80],"MAGOBERRY":["GHOST",80],"AGUAVBERRY":["DRAGON",80],"IAPAPABERRY":["DARK",80],"RAZZBERRY":["STEEL",80],"BLUKBERRY":["FIRE",90],"NANABBERRY":["WATER",90],"WEPEARBERRY":["ELECTRIC",90],"PINAPBERRY":["GRASS",90],"POMEGBERRY":["ICE",90],"KELPSYBERRY":["FIGHTING",90],"QUALOTBERRY":["POISON",90],"HONDEWBERRY":["GROUND",90],"GREPABERRY":["FLYING",90],"TAMATOBERRY":["PSYCHIC",90],"CORNNBERRY":["BUG",90],"MAGOSTBERRY":["ROCK",90],"RABUTABERRY":["GHOST",90],"NOMELBERRY":["DRAGON",90],"SPELONBERRY":["DARK",90],"PAMTREBERRY":["STEEL",90],"WATMELBERRY":["FIRE",100],"DURINBERRY":["WATER",100],"BELUEBERRY":["ELECTRIC",100],"OCCABERRY":["FIRE",80],"PASSHOBERRY":["WATER",80],"WACANBERRY":["ELECTRIC",80],"RINDOBERRY":["GRASS",80],"YACHEBERRY":["ICE",80],"CHOPLEBERRY":["FIGHTING",80],"KEBIABERRY":["POISON",80],"SHUCABERRY":["GROUND",80],"COBABERRY":["FLYING",80],"PAYAPABERRY":["PSYCHIC",80],"TANGABERRY":["BUG",80],"CHARTIBERRY":["ROCK",80],"KASIBBERRY":["GHOST",80],"HABANBERRY":["DRAGON",80],"COLBURBERRY":["DARK",80],"BABIRIBERRY":["STEEL",80],"ROSELIBERRY":["FAIRY",80],"CHILANBERRY":["NORMAL",80],"LIECHIBERRY":["GRASS",100],"GANLONBERRY":["ICE",100],"SALACBERRY":["FIGHTING",100],"PETAYABERRY":["POISON",100],"APICOTBERRY":["GROUND",100],"LANSATBERRY":["FLYING",100],"STARFBERRY":["PSYCHIC",100],"ENIGMABERRY":["BUG",100],"MICLEBERRY":["ROCK",100],"CUSTAPBERRY":["GHOST",100],"JABOCABERRY":["DRAGON",100],"ROWAPBERRY":["DARK",100],"KEEBERRY":["FAIRY",100],"MARANGABERRY":["DARK",100],"HOPOBERRY":["FIGHTING",80]}
static func gift_info(item:String)->Dictionary:
	if not NATURAL_GIFTS.has(item):return {}
	return {"item":item,"type":NATURAL_GIFTS[item][0],"power":NATURAL_GIFTS[item][1]}
static func valid_gift(p:Variant)->bool:
	if not p is Dictionary or p.size()!=3 or not p.get("item") is String or not Stamina.integer(p.get("power")):return false
	var g:=gift_info(p.item)
	return not g.is_empty() and p.type==g.type and p.power==g.power
static func fling_power(w,item:String)->int:
	if item=="" or not supported(item):return 0
	var r:Dictionary=w.individual.catalog.get_record("items",item)
	for flag in r.get("flags",[]):
		if str(flag).begins_with("Fling_"):return clampi(int(str(flag).trim_prefix("Fling_")),0,130)
	return 10 if berry(item) else 0
static func valid_fling(w,p:Variant)->bool:
	return p is Dictionary and p.size()==2 and p.get("item") is String and Stamina.integer(p.get("power")) and p.power>0 and p.power==fling_power(w,p.item)
static func berry(item:String)->bool:
	return Use.held_rule(item).has("consume") or Use.held_rule(item).get("damage_charge",{}).get("role")=="target"
static func active_item(w,a:Dictionary)->String:
	if a.held_item=="":return ""
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var env=w.Realtime.Program.EnvironmentSkill
	return "" if not env.active(s,"items").is_empty() or not env.active(s,"target:embargo:"+a.uid).is_empty() or not env.active(s,"target:corrode:"+a.uid).is_empty() else a.held_item
# Battle-local item lock uses the existing motor, not a new actor clock.
static func bound_mega_stone(species:String,item:String)->bool:
	if item=="":return false
	for row in preload("res://runtime/ecology/ecology_battle_form_data.gd").ROWS.values():
		if row.species==species and row.stone==item:return true
	return false
static func move_allowed(w,s:Dictionary,a:Dictionary,move:String)->bool:
	if move=="FLING" and bound_mega_stone(a.species_id,a.held_item):return false
	if not Use.held_rule(a.held_item).get("lock_move",false) or active_item(w,a)=="":return true
	var lock:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("item_choice",{})
	return lock.is_empty() or lock.item!=a.held_item or lock.move==move
static func lock_release(w,s:Dictionary,a:Dictionary,move:String,attack:int)->Dictionary:
	if not Use.held_rule(a.held_item).get("lock_move",false):return {}
	var item:=active_item(w,a)
	if item=="":return {}
	var m:Dictionary=s.rt.motors[a.uid]
	var lock:Dictionary=m.get("item_choice",{})
	if not lock.is_empty() and lock.item==item:return {}
	lock={"item":item,"move":move,"attack":attack}
	m.item_choice=lock
	return lock.duplicate(true)
static func write_held(w,a:Dictionary,item:String)->void:
	if a.held_item==item:return
	var m:Dictionary=w.duels.get(w.duel_of(a.uid),{}).get("rt",{}).get("motors",{}).get(a.uid,{})
	m.erase("item_choice")
	if not m.is_empty():
		if item!="":m.erase("unburden")
		elif a.held_item!="" and w.Realtime.TransformSkill.ability(a,w)=="UNBURDEN":m.unburden=true
	a.held_item=item

# Pure offer from the actual resolved elemental mix. The charged gem is
# retained on this paid cast for multi-hit/area strikes, not on the actor.
static func damage_offer(w,a:Dictionary,b:Dictionary,p:Dictionary,move:Dictionary,attack:Dictionary)->Array:
	var prior:Dictionary=attack.get("item_gem",{})
	if prior.is_empty() and not Use.held_rule(a.held_item).has("damage_charge") and not Use.held_rule(b.held_item).has("damage_charge"):return []
	var source:=active_item(w,a);var target:=active_item(w,b)
	if prior.has("item"):source=prior.item
	var sr:Dictionary=Use.held_rule(source).get("damage_charge",{})
	var tr:Dictionary=Use.held_rule(target).get("damage_charge",{})
	if sr.is_empty() and tr.is_empty():return []
	var mix:Dictionary=w.Realtime.Program.damage_mix(w,a,p) if not p.is_empty() else {str(move.type):100}
	var out:Array=[]
	for pair in [[source,sr,"source",not prior.is_empty()],[target,tr,"target",false]]:
		var rule:Dictionary=pair[1]
		if rule.get("role")!=pair[2] or float(mix.get(rule.get("type",""),0))<=0:continue
		var t:String=rule.type
		var eff:float=w.Realtime.Program.damage_effectiveness(w,a,b,p,t)
		if eff<=0 or rule.get("super_effective",false) and eff<=1:continue
		if pair[2]=="source" and str(p.get("base","")).ends_with("PLEDGE"):continue
		var ripen:bool=pair[2]=="target" and w.Realtime.TransformSkill.ability(b,w) in ["RIPEN","GLUTTONYRIPEN"]
		var factor:float=float(rule.factor)*(0.5 if ripen else 1.0)
		# Record the full per-element multiplier. Damage combines these
		# contributions before summing, including type immunity/STAB.
		var share:float=float(mix[t])
		out.append({"item":pair[0],"role":pair[2],"type":t,"share":share,"effectiveness":eff,"ripen":ripen,"factor":factor,"reused":pair[3]})
	return out
static func charge_factor(rows:Array,role:String)->float:
	for row in rows:
		if row.role==role:return float(row.factor)
	return 1.0
static func commit_damage_charge(w,a:Dictionary,b:Dictionary,attack:Dictionary,rows:Array,session:String,hit:int)->void:
	for row in rows:
		var owner:Dictionary=a if row.role=="source" else b
		if row.reused:continue
		if owner.held_item!=row.item:continue
		write_held(w,owner,"")
		if row.role=="target":remember_berry(owner,row.item,w.minute,hit,"damage_charge",session)
		if row.role=="source":attack.item_gem={"item":row.item,"hit":hit}
		w.event("skill_item_damage",owner.uid,{"session":session,"attack":attack.id,"hit":hit,"source":a.uid,"target":b.uid,"rule":row.duplicate(true)})
static func valid_charge(row:Variant)->bool:
	if not row is Dictionary or row.size()!=8 or not row.get("item") is String or not row.get("ripen") is bool or not row.get("reused") is bool:return false
	var rule:Dictionary=Use.held_rule(row.item).get("damage_charge",{})
	if rule.is_empty() or row.get("role")!=rule.role or row.get("type")!=rule.type or not Vitals.bounded(row.get("share"),0.000001,100) or not Vitals.bounded(row.get("effectiveness"),0.000001,64):return false
	if rule.get("super_effective",false) and row.effectiveness<=1:return false
	if rule.role=="source" and row.ripen or rule.role=="target" and row.reused:return false
	var f:float=float(rule.factor)*(0.5 if row.ripen else 1.0)
	return Vitals.bounded(row.get("factor"),0.0,2.0) and is_equal_approx(float(row.factor),f)
static func valid_lock(w,lock:Variant,launched:int)->bool:
	return lock is Dictionary and lock.size()==3 and lock.get("item") is String and Use.held_rule(lock.item).get("lock_move",false) and lock.get("move") is String and w.Realtime.Program.FORMS.has(lock.move) and Stamina.integer(lock.get("attack")) and lock.attack>=1 and lock.attack<=launched
static func modifier_allowed(w,a:Dictionary,rule:Dictionary)->bool:
	if rule.has("species") and a.base_species not in rule.species:return false
	if rule.get("untransformed",false) and a.has("battle_transform"):return false
	if rule.get("evolvable",false) and (w==null or w.individual.species(a).get("evolutions",[]).is_empty()):return false
	return true
static func passive(w,a:Dictionary,stat:String,base:float)->float:
	var rule:=Use.held_rule(active_item(w,a))
	if not rule.has("stats") or not modifier_allowed(w,a,rule):return base
	return floorf(base*float(rule.stats.get(stat,1.0))) if rule.get("species",[]).size()>0 or rule.stats.has(stat) else base
static func damage_factor(a:Dictionary,category:int,mix:Dictionary,w=null,stage:String="final")->float:
	var rule:=Use.held_rule(active_item(w,a) if w!=null else a.held_item)
	var d:Dictionary=rule.get("damage",{})
	if not d.is_empty() and d.get("stage","final")==stage and (d.category==-1 or d.category==category) and modifier_allowed(w,a,rule):return float(d.factor)
	return 1.0
static func type_factor(a:Dictionary,t:String,w=null)->float:
	var rule:=Use.held_rule(active_item(w,a) if w!=null else a.held_item)
	if not rule.has("types") or not modifier_allowed(w,a,rule):return 1.0
	return float(rule.types.get(t,1.0))
static func effectiveness_factor(w,a:Dictionary,b:Dictionary,effectiveness:float)->float:
	if effectiveness<=1.0:return 1.0
	var source:=Use.held_rule(active_item(w,a));var target:=Use.held_rule(active_item(w,b))
	return float(source.get("out_effectiveness",1.0))/float(target.get("in_effectiveness_divisor",1.0))
static func sash(a:Dictionary,amount:int,w=null)->bool:
	return (active_item(w,a) if w!=null else a.held_item)=="FOCUSSASH" and a.hp>1 and is_equal_approx(Vitals.percent(a),100.0) and amount>=a.hp
static func damage_exact(w,a:Dictionary,amount:int)->void:
	if a.hp<=0 or amount<=0: return
	Vitals.harm(w,a,float(amount)*100.0/maxi(1,Vitals.maximum(a)))
	if a.hp==0: w.Motor.knockout_air(w,a)
static func heal_exact(a:Dictionary,amount:int)->void:
	if a.hp<=0 or amount<=0: return
	Vitals.change(a,float(amount)*100.0/maxi(1,Vitals.maximum(a)))
static func berry_heal(item:String,cap:int)->int:
	return Use.heal_amount(Use.effect_step(item,"heal"),cap) if Use.held_rule(item).get("consume","")=="heal" else 0
static func heal_threshold(item:String,id:String)->int:
	var threshold:int=Use.held_rule(item).get("threshold",50)
	return 50 if threshold==25 and id=="GLUTTONY" else threshold
static func cures(item:String,status:String)->bool:
	return Use.held_rule(item).get("consume","")=="cure" and status in Use.effect_step(item,"cure").get("statuses",[])
static func consume(w,a:Dictionary,owner:Dictionary,item:String,reason:String,hit:int,session:String)->void:
	if active_item(w,owner)!=item or not berry(item) or not a.alive or a.hp<=0 or Use.held_rule(item).get("consume","")=="heal" and w.Realtime.Secondary.heal_blocked(w,a): return
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	if s.get("phase")=="realtime":
		for uid in s.ids:
			if uid==a.uid or not w.Realtime.Group.opposing(s,uid,a.uid):continue
			var foe:Dictionary=w.animals[uid]
			if foe.alive and foe.hp>0 and w.Realtime.TransformSkill.ability(foe,w)=="UNNERVE":return
	var before:float=float(a.hp)+float(a.hp_residual); var status:String=a.status; var cap:=Vitals.maximum(a)
	var energy_before:float=a.energy
	write_held(w,owner,"")
	if Use.held_rule(item).get("consume","")=="heal": heal_exact(a,berry_heal(item,cap))
	elif cures(item,status): a.status="NONE"; a.status_turns=0
	elif Stamina.BERRY_RESTORE.has(item):Stamina.restore_berry(a,item)
	var receipt:Dictionary={"owner":owner.uid,"item":item,"reason":reason,"hit":hit,"session":session,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap,"status_before":status,"status_after":a.status}
	if reason=="threshold" and Use.held_rule(item).has("threshold"):receipt.ability=w.Realtime.TransformSkill.ability(a,w)
	if owner.uid==a.uid:remember_berry(a,item,w.minute,hit,reason,session)
	if Use.held_rule(item).has("flavor") and s.get("phase")=="realtime" and w.Entities.Berries.taste(a,item)<0:
		receipt.flavor_confusion=w.Realtime.Secondary.confuse(w,a,s.rt.motors[a.uid])
	if Stamina.BERRY_RESTORE.has(item):receipt.merge({"energy_before":energy_before,"energy_after":a.energy})
	w.event("skill_item_consumed",a.uid,receipt)
## Ownership changes only on the canonical held slot.
static func swap(a:Dictionary,b:Dictionary,w,gift:bool=false)->Dictionary:
	var x:String=a.held_item;var y:String=b.held_item
	var ability:String=w.Realtime.TransformSkill.ability(b,w)
	var bound:Array=[a.species_id if bound_mega_stone(a.species_id,x) else "",b.species_id if bound_mega_stone(b.species_id,y) else ""]
	var ok:bool=x!=y and (not gift or x!="" and y=="") and supported(x) and supported(y) and ability!="STICKYHOLD" and bound==["",""]
	if ok:write_held(w,a,y);write_held(w,b,x)
	var receipt:Dictionary={"own":x,"other":y,"ability":ability,"swapped":ok,"after":[a.held_item,b.held_item]}
	if bound!=["",""]:receipt.bound_stones=bound
	return receipt
static func valid_swap(p:Dictionary,gift:bool=false)->bool:
	if not p.get("own") is String or not p.get("other") is String or not p.get("ability") is String or not p.get("swapped") is bool or not p.get("after") is Array or p.after.size()!=2:return false
	var ok:bool=p.own!=p.other and (not gift or p.own!="" and p.other=="") and supported(p.own) and supported(p.other) and p.ability!="STICKYHOLD"
	if p.has("bound_stones"):
		var bound=p.bound_stones
		if not bound is Array or bound.size()!=2 or bound==["",""]:return false
		for i in range(2):
			if not bound[i] is String or bound[i]!="" and not bound_mega_stone(bound[i],[p.own,p.other][i]):return false
		ok=false
	return p.swapped==ok and p.after==([p.other,p.own] if ok else [p.own,p.other])
## Latest own consumed berry may be recovered once. The actual event,
## not a catalogue item name or a second inventory, funds the recovery.
static func consumed_offer(e:Dictionary)->Dictionary:
	var d:Dictionary=e.data
	if e.kind=="skill_item_consumed" and d.get("owner")==e.uid and berry(str(d.get("item",""))):
		return {"item":d.item,"minute":e.minute,"hit":d.hit,"reason":d.reason}
	if e.kind=="skill_item_damage" and valid_charge(d.get("rule")) and not d.rule.reused:
		return {"item":d.rule.item,"minute":e.minute,"hit":d.hit,"reason":"damage_charge"}
	return {}
static func remember_berry(a:Dictionary,item:String,minute:int,hit:int,reason:String,session:String)->void:
	if berry(item):a.held_berry_memory={"item":item,"minute":minute,"hit":hit,"reason":reason,"session":session}
static func valid_berry_memory(a:Dictionary)->bool:
	if not a.has("held_berry_memory"):return true
	var p:Variant=a.held_berry_memory
	return p is Dictionary and (p.is_empty() or p.size()==5+int(p.has("attempt")) and berry(str(p.get("item",""))) and Stamina.integer(p.get("minute")) and p.minute>=0 and Stamina.integer(p.get("hit")) and p.hit>=0 and p.get("reason") in ["damage_charge","threshold","status","stamina"] and p.get("session") is String and (not p.has("attempt") or Stamina.integer(p.attempt) and p.attempt>p.minute and int(p.attempt)%15==0))
static func recycle_offer(w,s:Dictionary,a:Dictionary,across:bool=false)->Dictionary:
	if a.held_item!="":return {}
	if a.has("held_berry_memory"):
		var p:Dictionary=a.held_berry_memory
		if p.is_empty() or not across and p.session!=s.id:return {}
		var result:=p.duplicate();result.erase("session");result.erase("attempt");return result
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i];var d:Dictionary=e.data
		if e.uid!=a.uid or not across and d.get("session")!=s.id:continue
		if e.kind in ["skill_item_recycled","ability_harvest"]:return {}
		var offer:=consumed_offer(e)
		if not offer.is_empty():return offer
	return {}
static func recycle(w,s:Dictionary,a:Dictionary,attack:Dictionary)->bool:
	var p:=recycle_offer(w,s,a)
	if p.is_empty() or not Stamina.valid_cost(attack,attack.program.base):return false
	write_held(w,a,p.item)
	a.held_berry_memory={}
	w.event("skill_item_recycled",a.uid,{"session":s.id,"attack":attack.id,"tick":s.rt.ticks,"consumed":p})
	return true
static func after_hit(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String,hit:int,amount:int)->void:
	if amount<=0: return
	w.Realtime.Program.AbilityEffects.after_hit(w,s,a,b,move,hit)
	w.Realtime.Program.EnvironmentSkill.on_direct_ko(w,s,a,b,hit)
	var conversion:Dictionary=w.Realtime.TransformSkill.SpecialBattle.paid_conversion(w,s,a,move)
	var converted:bool=not conversion.is_empty()
	if not converted:w.Realtime.StatusSkill.contact_cure(w,s,a,b,move,hit)
	if not converted and move=="PAYDAY":w.Trainer.payday(w,s,a,hit)
	# Native draining/recoil is derived from the one actual HP debit,
	# never from nominal move power or a second attack.
	var policy:Dictionary=w.Realtime.Program.AbilityEffects.drain_policy(w,a,b) if EXCHANGE.get(move,0)>0 else {}
	var ooze:bool=policy.get("mode")=="harm"
	if not converted and EXCHANGE.has(move) and a.hp>0 and (EXCHANGE[move]<0 and w.Realtime.TransformSkill.ability(a,w)!="ROCKHEAD" or EXCHANGE[move]>0 and (ooze or policy.get("allowed",false))):
		var ratio:float=EXCHANGE[move]
		var value:=maxi(1,floori(float(amount)*absf(ratio)))
		var before:=float(a.hp)+float(a.hp_residual);var cap:=Vitals.maximum(a)
		var guarded:bool=not policy.allowed if ooze else ratio<0 and not w.Realtime.Program.AbilityEffects.indirect_allowed(w,a)
		if ratio>0 and not ooze:heal_exact(a,value)
		elif not guarded:damage_exact(w,a,value)
		var exchange:Dictionary={"move":move,"hit":hit,"session":s.id,"amount":value,"damage":amount,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap}
		if ooze:exchange.liquid_ooze=b.uid
		if guarded:exchange.magic_guard=true
		w.event("skill_vital_exchange",a.uid,exchange)
	# BUG BITE consumes the target's actual berry before any automatic
	# berry trigger. This is a transfer to the attacker's mouth, not loot.
	if not converted and move in ["BUGBITE","PLUCK"] and berry(b.held_item) and a.hp>0: consume(w,a,b,b.held_item,"bugbite",hit,s.id)
	if not converted and move in ["COVET","THIEF"] and a.hp>0 and a.held_item=="" and b.held_item!="" and supported(b.held_item) and not bound_mega_stone(b.species_id,b.held_item) and w.Realtime.TransformSkill.ability(b,w)!="STICKYHOLD":
		var stolen:String=b.held_item
		write_held(w,b,"");write_held(w,a,stolen)
		w.event("skill_item_transfer",a.uid,{"owner":b.uid,"item":stolen,"move":move,"hit":hit,"session":s.id})
	if not converted and move=="KNOCKOFF" and b.held_item!="" and supported(b.held_item) and not bound_mega_stone(b.species_id,b.held_item) and w.Realtime.TransformSkill.ability(b,w)!="STICKYHOLD":
		var dropped:String=b.held_item;write_held(w,b,"")
		w.event("skill_item_removed",b.uid,{"source":a.uid,"item":dropped,"move":move,"hit":hit,"session":s.id})
	if not converted and move=="INCINERATE" and berry(b.held_item):
		var burned:String=b.held_item;write_held(w,b,"")
		w.event("skill_item_destroyed",b.uid,{"source":a.uid,"item":burned,"move":move,"hit":hit,"session":s.id})
	if b.hp>0:
		if Use.held_rule(b.held_item).get("consume","")=="heal" and Vitals.percent(b)<=heal_threshold(b.held_item,w.Realtime.TransformSkill.ability(b,w)): consume(w,b,b,b.held_item,"threshold",hit,s.id)
		elif cures(b.held_item,b.status): consume(w,b,b,b.held_item,"status",hit,s.id)
	# The paid conversion owns the contact flag. A Max move delivered by a
	# native body carrier does not touch a Rocky Helmet; contact-specific
	# exclusive Z moves do, even when their native base was not in the
	# original small contact whitelist.
	var contact:bool=w.Realtime.TransformSkill.SpecialBattle.conversion_contact(conversion) if converted else move in ["TACKLE","QUICKATTACK"]+w.Realtime.BodySkill.PARTS.keys()
	if a.hp>0 and Use.held_rule(b.held_item).has("reactions") and contact:
		trigger_reaction(w,a,b,"contact",hit,s.id,amount,conversion)
static func self_cost(move:String,reason:String,effect:String,cap:int,before:float)->float:
	var mode:String=SELF_COSTS.get(move,"")
	if mode=="half_hp":return minf(before,maxf(1.0,floorf(float(cap)/2.0)))
	if mode=="release" or mode=="contact" and effect in ["damage","debuff"]:return before
	if mode=="crash" and reason in ["missed","guard_blocked","blocked","contact"] and effect in ["miss","immune"]:return minf(before,maxf(1.0,floorf(float(cap)/2.0)))
	return 0.0
static func after_terminal(w,s:Dictionary,a:Dictionary,d:Dictionary)->void:
	if a.hp<=0 or not SELF_COSTS.has(d.move) or w.Realtime.TransformSkill.SpecialBattle.converted_attack(w,s,a,d.move):return
	if SELF_COSTS[d.move]=="crash" and not w.Realtime.Program.AbilityEffects.indirect_allowed(w,a):return
	var before:float=float(a.hp)+float(a.hp_residual)
	var cap:=Vitals.maximum(a)
	var amount:=self_cost(d.move,d.rt.reason,d.effect,cap,before)
	if amount<=0:return
	Vitals.harm(w,a,amount*100.0/float(cap))
	if a.hp==0:w.Motor.knockout_air(w,a);w.Realtime.note_knockout(s)
	w.event("skill_self_cost",a.uid,{"session":s.id,"move":d.move,"serial":d.serial,"attack":d.rt.attack,"cap":cap,"before":before,"after":float(a.hp)+float(a.hp_residual)})
static func reaction_amount(rule:Dictionary,cap:int,damage:int=0)->int:
	return maxi(1,floori(float(damage if rule.basis=="damage" else cap)/float(rule.divisor)))
static func reaction_matches(rule:Dictionary,types:Array,ability:String)->bool:
	return (not rule.has("requires_type") or rule.requires_type in types) and (not rule.has("excludes_type") or rule.excludes_type not in types) and (not rule.has("excludes_ability") or rule.excludes_ability!=ability)
static func reaction_rule(item:String,reason:String)->Dictionary:
	for rule in Use.held_rule(item).get("reactions",[]):
		if rule.reason==reason:return rule
	return {}
static func trigger_reaction(w,a:Dictionary,owner:Dictionary,trigger:String,hit:int,session:String,damage:int=0,conversion:Dictionary={})->void:
	if a.hp<=0 or not Use.held_rule(owner.held_item).has("reactions"):return
	var item:=active_item(w,owner)
	var rules:Array=Use.held_rule(item).get("reactions",[])
	if rules.is_empty():return
	for rule in rules:
		if rule.trigger!=trigger:continue
		var evidence:Dictionary={}
		if rule.has("requires_type") or rule.has("excludes_type") or rule.has("excludes_ability"):
			var types:Array=w.Realtime.TransformSkill.types(w,a);var ability:String=w.Realtime.TransformSkill.ability(a,w)
			if not reaction_matches(rule,types,ability):continue
			evidence={"types":types,"ability":ability}
		if rule.has("status"):
			var status:String=rule.status
			if a.status!="NONE" or w.Realtime.StatusSkill.immune(status,item,w.Realtime.TransformSkill.types(w,a),w.Realtime.TransformSkill.ability(a,w),item) or not w.Realtime.Program.EnvironmentSkill.status_guard(w,a,status).is_empty():continue
			a.status=status;a.status_turns=w.Realtime.StatusSkill.DURATIONS[status]
			w.event("skill_item_status",a.uid,{"item":item,"session":session,"status":status,"turns":a.status_turns,"types":w.Realtime.TransformSkill.types(w,a),"ability":w.Realtime.TransformSkill.ability(a,w)})
			continue
		if rule.heal and Vitals.percent(a)>=100:continue
		if trigger=="contact" and not conversion.is_empty():evidence.conversion=conversion.duplicate(true)
		react(w,a,owner,item,rule.reason,hit,session,reaction_amount(rule,Vitals.maximum(a),damage),rule.heal,evidence)
static func after_move(w,s:Dictionary,a:Dictionary,hit:int,damage:int)->void:
	if damage>0 and a.hp>0:trigger_reaction(w,a,a,"after_move",hit,s.id,damage)
static func react(w,a:Dictionary,owner:Dictionary,item:String,reason:String,hit:int,session:String,amount:int,heal:bool,evidence:Dictionary={})->void:
	if active_item(w,owner)!=item or a.hp<=0 or heal and w.Realtime.Secondary.heal_blocked(w,a):return
	if not heal and not w.Realtime.Program.AbilityEffects.indirect_allowed(w,a):return
	var before:float=float(a.hp)+float(a.hp_residual);var cap:=Vitals.maximum(a)
	if heal:heal_exact(a,amount)
	else:damage_exact(w,a,amount)
	w.event("skill_item_reacted",a.uid,{"owner":owner.uid,"item":item,"reason":reason,"hit":hit,"session":session,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap,"amount":amount}.merged(evidence))
static func tick(w,a:Dictionary)->void:
	if not a.alive or a.is_egg or a.hp<=0:return
	if a.held_item=="":
		if w.minute%15==0 and w.Realtime.TransformSkill.ability(a,w)=="HARVEST":harvest(w,a)
		return
	if cures(a.held_item,a.status):consume(w,a,a,a.held_item,"status",0,w.duel_of(a.uid))
	elif Use.held_rule(a.held_item).get("consume","")=="heal" and Vitals.percent(a)<=heal_threshold(a.held_item,w.Realtime.TransformSkill.ability(a,w)):consume(w,a,a,a.held_item,"threshold",0,w.duel_of(a.uid))
	if Stamina.BERRY_RESTORE.has(a.held_item) and a.energy<=20.0:consume(w,a,a,a.held_item,"stamina",0,w.duel_of(a.uid))
	# Same existing 15-minute battle-period owner, no independent item timer.
	if w.minute%15==0 and Use.held_rule(a.held_item).has("reactions"):
		var session:String=w.duel_of(a.uid)
		if session!="":trigger_reaction(w,a,a,"periodic",0,session)
static func harvest(w,a:Dictionary)->bool:
	if a.held_item!="" or not a.alive or a.is_egg or a.hp<=0 or w.Realtime.TransformSkill.ability(a,w)!="HARVEST" or w.minute%15!=0:return false
	var session:String=w.duel_of(a.uid)
	var s:Dictionary=w.duels.get(session,{"id":session})
	var p:=recycle_offer(w,s,a,true)
	if p.is_empty() or not berry(p.item) or int(p.minute)>=w.minute:return false
	if int(a.get("held_berry_memory",{}).get("attempt",-1))>=w.minute:return false
	if not a.has("held_berry_memory"):
		for i in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[i]
			if e.uid==a.uid and consumed_offer(e)==p:
				a.held_berry_memory=p.merged({"session":e.data.get("session","")});break
	if not a.has("held_berry_memory"):return false
	a.held_berry_memory.attempt=w.minute
	var sunny:bool=w.Realtime.Program.EnvironmentSkill.weather(s,w)=="sun"
	if session=="":sunny=w.Climate.sunbathe(w)
	var roll:int=w.rng.randi_range(1,100)
	if not sunny and roll>50:return false
	write_held(w,a,p.item)
	var consumed_session:String=a.get("held_berry_memory",{}).get("session",session)
	if not a.has("held_berry_memory"):
		for i in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[i]
			if e.uid==a.uid and consumed_offer(e)==p:
				consumed_session=e.data.get("session","");break
	a.held_berry_memory={}
	w.event("ability_harvest",a.uid,{"session":session,"consumed_session":consumed_session,"consumed":p,"sunny":sunny,"roll":roll})
	return true
static func valid_history(w,actors:Dictionary,events:Array)->bool:
	var hits:Dictionary={}; var used:Dictionary={}; var first:=0;var consumed:Dictionary={};var recovered:Dictionary={};var releases:Dictionary={};var terminals:Dictionary={};var paid_costs:Dictionary={};var flings:Dictionary={};var charged:Dictionary={};var charge_hits:Dictionary={}
	var pressure:Dictionary={};var pickups:Dictionary={}
	for e in events:
		if e.kind=="ability_pressure":
			var d:Dictionary=e.data
			if not actors.has(e.uid) or not d.get("session") is String or not Stamina.integer(d.get("attack")) or d.attack<1 or not d.get("targets") is Array or d.targets.is_empty():return false
			var distinct:Dictionary={}
			for uid in d.targets:
				if not actors.has(uid) or uid==e.uid or distinct.has(uid):return false
				distinct[uid]=true
			for f in ["before","after","cost","cast_cost"]:
				if not Stamina.integer(d.get(f)) or d[f]<0:return false
			if d.before>Stamina.MAX or d.cost<=0 or d.cost!=d.cast_cost*d.targets.size() or d.before-d.after!=d.cost:return false
			var k:String=d.session+"|"+str(int(d.attack))
			if pressure.has(k):return false
			pressure[k]=e
		if e.kind=="ability_pickup":
			var d:Dictionary=e.data
			if not actors.has(e.uid) or not d.get("session") is String or not d.get("resource") is String or not d.resource.begins_with("berry:") or not berry(str(d.get("item",""))) or not Stamina.integer(d.get("before")) or d.before<1 or d.get("after")!=d.before-1 or not d.get("cell") is Array or d.cell.size()!=2:return false
			var k:String=d.session+"|"+e.uid
			if pickups.has(k):return false
			pickups[k]=true
		if e.kind=="hit":
			if first==0: first=int(e.data.serial)
			hits[int(e.data.serial)]=e
			var rows:Variant=e.data.get("rt",{}).get("item_damage",[])
			if not rows is Array or rows.size()>2:return false
			var roles:Dictionary={}
			for row in rows:
				if not valid_charge(row) or roles.has(row.role):return false
				roles[row.role]=true
				var k:String=e.data.session+"|"+e.data.attacker+"|"+str(int(e.data.rt.attack))
				if row.reused and (charged.has(k) and charged[k]!=row.item or not charged.has(k) and events.size()<500):return false
				if not row.reused:
					if row.role=="source" and charged.has(k):return false
					charge_hits[str(int(e.data.serial))+"|"+row.role]=row
		if e.kind=="battle_action" and SELF_COSTS.has(e.data.get("move","")):
			var d:Dictionary=e.data
			terminals[int(d.serial)]=e
		elif e.kind=="skill_self_cost":
			var d:Dictionary=e.data
			if d.size()!=7 or not actors.has(e.uid) or not Stamina.integer(d.get("serial")) or not Stamina.integer(d.get("attack")) or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap) or paid_costs.has(int(d.serial)):return false
			var terminal:Dictionary=terminals.get(int(d.serial),{})
			if terminal.is_empty() or terminal.uid!=e.uid or terminal.data.move!=d.move or terminal.data.session!=d.session or terminal.data.rt.attack!=d.attack:return false
			var amount:=self_cost(d.move,terminal.data.rt.reason,terminal.data.effect,int(d.cap),float(d.before))
			if amount<=0 or absf(float(d.after)-maxf(0.0,float(d.before)-amount))>0.00001:return false
			paid_costs[int(d.serial)]=true
		if e.kind=="rt_move_released":
			var d:Dictionary=e.data
			var pk:String=d.session+"|"+str(int(d.attack))
			if pressure.has(pk):
				var p:Dictionary=pressure[pk]
				if p.uid!=e.uid or p.data.before!=d.stamina_after or p.data.cast_cost!=d.stamina_cost:return false
			if d.has("item_choice") and (not valid_lock(w,d.item_choice,int(d.attack)) or d.item_choice.move!=d.move or d.item_choice.attack!=d.attack):return false
			if d.move=="RECYCLE":releases[d.session+"|"+str(int(d.attack))]=e
			if d.move=="NATURALGIFT":
				var gift:Dictionary=d.get("natural_gift",{})
				if not valid_gift(gift):return false
				flings[d.session+"|"+str(int(d.attack))]={"uid":e.uid,"gift":gift}
			if d.move=="FLING":
				if not valid_fling(w,d.get("fling")):return false
				flings[d.session+"|"+str(int(d.attack))]={"uid":e.uid,"item":d.fling.item,"power":d.fling.power}
		elif e.kind=="skill_item_damage":
			var d:Dictionary=e.data
			if d.size()!=6 or not actors.has(e.uid) or not actors.has(d.get("source")) or not actors.has(d.get("target")) or not Stamina.integer(d.get("hit")) or not Stamina.integer(d.get("attack")) or not d.get("session") is String or not valid_charge(d.get("rule")) or d.rule.reused or e.uid!=(d.source if d.rule.role=="source" else d.target):return false
			var h:Dictionary=hits.get(int(d.hit),{})
			if h.is_empty():
				if events.size()<500 or first>0 and d.hit>=first:return false
			else:
				var key:String=str(int(d.hit))+"|"+d.rule.role
				if h.uid!=d.target or h.data.attacker!=d.source or h.data.session!=d.session or h.data.rt.attack!=d.attack or charge_hits.get(key,{})!=d.rule:return false
				charge_hits.erase(key)
			if d.rule.role=="source":
				var k:String=d.session+"|"+d.source+"|"+str(int(d.attack))
				if charged.has(k):return false
				charged[k]=d.rule.item
			consumed[d.session+"|"+e.uid]=consumed_offer(e)
		elif e.kind=="skill_item_consumed":
			var d:Dictionary=e.data
			var offer:=consumed_offer(e)
			if not offer.is_empty():consumed[d.session+"|"+e.uid]=offer
		elif e.kind=="dynamax_effect_applied" and e.data.get("move")=="GMAXREPLENISH":
			var d:Dictionary=e.data
			if not load("res://runtime/ecology/ecology_special_battle.gd").valid_max_effect(d):return false
			for row in d.special:
				var k:String=d.session+"|"+row.uid
				if not actors.has(row.uid) or not consumed.has(k) and events.size()<500 or consumed.has(k) and consumed[k]!=row.consumed:return false
				if row.applied:consumed.erase(k)
		elif e.kind=="skill_item_recycled":
			var d:Dictionary=e.data
			var k:String=d.get("session","")+"|"+e.uid
			if not actors.has(e.uid) or not d.get("consumed") is Dictionary or not consumed.has(k) or consumed[k]!=d.consumed or not Stamina.integer(d.get("attack")) or not Stamina.integer(d.get("tick")):return false
			var rk:String=d.session+"|"+str(int(d.attack))
			var release:Dictionary=releases.get(rk,{})
			if release.is_empty() or release.uid!=e.uid or release.data.tick>d.tick or recovered.has(rk):return false
			consumed.erase(k);recovered[rk]=e.uid
		elif e.kind=="ability_harvest":
			var d:Dictionary=e.data
			var k:String=str(d.get("consumed_session",d.get("session","")))+"|"+e.uid
			if not actors.has(e.uid) or not d.get("session") is String or not d.get("consumed") is Dictionary or not berry(str(d.consumed.get("item",""))) or not d.get("sunny") is bool or not Stamina.integer(d.get("roll")) or d.roll<1 or d.roll>100 or not d.sunny and d.roll>50 or int(e.minute)%15!=0:return false
			if consumed.has(k):
				if consumed[k]!=d.consumed:return false
				consumed.erase(k)
			elif events.size()<500 or int(d.consumed.get("minute",-1))>=int(events[0].minute):return false
		elif e.kind=="battle_action" and e.data.get("rt",{}).get("field_condition",{}).get("kind")=="recycle":
			var d:Dictionary=e.data
			if recovered.get(d.session+"|"+str(int(d.rt.attack)))!=e.uid:return false
		elif e.kind=="battle_action" and e.data.get("move")=="NATURALGIFT":
			var d:Dictionary=e.data
			var p:Dictionary=flings.get(d.session+"|"+str(int(d.rt.attack)),{})
			if p.is_empty() or p.uid!=e.uid or p.gift!=d.rt.get("natural_gift",{}):return false
		elif e.kind=="battle_action" and e.data.get("move")=="FLING":
			var d:Dictionary=e.data
			var p:Dictionary=flings.get(d.session+"|"+str(int(d.rt.attack)),{})
			if p.is_empty() or p.uid!=e.uid or not valid_fling(w,d.rt.get("fling")) or p.item!=d.rt.fling.item or p.power!=d.rt.fling.power:return false
		elif e.kind in ["skill_item_destroyed","skill_item_removed"]:
			var d:Dictionary=e.data
			if d.size()!=5 or d.get("move")!=("INCINERATE" if e.kind=="skill_item_destroyed" else "KNOCKOFF") or not actors.has(e.uid) or not actors.has(d.get("source")) or e.uid==d.source or (not berry(str(d.get("item",""))) if e.kind=="skill_item_destroyed" else d.get("item","")=="" or not supported(str(d.get("item","")))) or not Stamina.integer(d.get("hit")) or d.hit<=0 or not d.get("session") is String:return false
			var key:String="destroy|"+str(int(d.hit))
			if used.has(key):return false
			used[key]=true
			if first>0 and d.hit>=first:
				var h:Dictionary=hits.get(int(d.hit),{})
				if h.is_empty() or h.uid!=e.uid or h.data.attacker!=d.source or h.data.move!=d.move or h.data.session!=d.session:return false
		if e.kind=="skill_vital_exchange":
			var d:Dictionary=e.data
			if not actors.has(e.uid) or not EXCHANGE.has(d.get("move")) or not Stamina.integer(d.get("hit")) or d.hit<=0 or not Stamina.integer(d.get("damage")) or d.damage<=0 or not Stamina.integer(d.get("cap")) or d.cap<=0 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap):return false
			var key:String="exchange|"+str(int(d.hit))
			if used.has(key):return false
			used[key]=true
			var ratio:float=EXCHANGE[d.move];var value:=maxi(1,floori(float(d.damage)*absf(ratio)))
			if d.has("liquid_ooze") and (ratio<=0 or not actors.has(d.liquid_ooze) or d.liquid_ooze==e.uid):return false
			if d.has("magic_guard") and (d.magic_guard!=true or ratio>0 and not d.has("liquid_ooze")):return false
			var expected:float=float(d.before) if d.get("magic_guard",false) else clampf(float(d.before)+(value if ratio>0 and not d.has("liquid_ooze") else -value),0,float(d.cap))
			if d.get("amount")!=value or absf(float(d.after)-expected)>0.00001:return false
			if first>0 and d.hit>=first:
				var h:Dictionary=hits.get(int(d.hit),{})
				if h.is_empty() or h.data.get("attacker")!=e.uid or h.data.get("session")!=d.session or h.data.get("move")!=d.move or h.data.get("amount")!=d.damage or d.has("liquid_ooze") and h.uid!=d.liquid_ooze:return false
			continue
		if e.kind=="skill_item_transfer":
			var t:Dictionary=e.data
			if t.size()!=5 or t.get("move") not in ["COVET","THIEF"] or not actors.has(e.uid) or not actors.has(t.get("owner")) or t.owner==e.uid or not supported(str(t.get("item",""))) or t.item=="" or not Stamina.integer(t.get("hit")) or t.hit<=0 or not t.get("session") is String:return false
			var transfer_key:String="transfer|"+str(int(t.hit))
			if used.has(transfer_key):return false
			used[transfer_key]=true
			if first>0 and t.hit>=first:
				var h:Dictionary=hits.get(int(t.hit),{})
				if h.is_empty() or h.uid!=t.owner or h.data.attacker!=e.uid or h.data.move!=t.move or h.data.session!=t.session:return false
			continue
		if e.kind=="skill_item_status":
			var d:Dictionary=e.data
			var rule:=reaction_rule(str(d.get("item","")),"periodic_status")
			if not actors.has(e.uid) or rule.is_empty() or d.size()!=6 or d.get("status")!=rule.status or d.get("turns")!=w.Realtime.StatusSkill.DURATIONS.get(rule.status) or not d.get("session") is String or d.session=="" or int(e.minute)%15!=0 or not d.get("types") is Array or not d.get("ability") is String or w.Realtime.StatusSkill.immune(d.status,d.item,d.types,d.ability,d.item):return false
			var key:String="item_status|"+e.uid+"|"+str(e.minute)
			if used.has(key):return false
			used[key]=true
			continue
		if e.kind not in ["skill_item_consumed","skill_item_reacted","skill_item_sash"]: continue
		var d:Dictionary=e.data
		if not actors.has(e.uid) or not actors.has(d.get("owner")) or not supported(str(d.get("item",""))) or d.item=="" or not Stamina.integer(d.get("hit")) or d.hit<0 or not d.get("session") is String or not Stamina.integer(d.get("cap")) or d.cap<1 or not Vitals.bounded(d.get("before"),0,d.cap) or not Vitals.bounded(d.get("after"),0,d.cap): return false
		var key:String=str(d.hit)+"|"+e.uid+"|"+d.item+"|"+d.reason
		if d.hit>0:
			if used.has(key): return false
			used[key]=true
			if d.hit>=first and first>0:
				var h:Dictionary=hits.get(int(d.hit),{})
				if h.is_empty() or h.data.session!=d.session or e.uid not in [h.uid,h.data.attacker] or d.owner not in [h.uid,h.data.attacker]: return false
				if d.reason=="bugbite" and (h.data.move not in ["BUGBITE","PLUCK"] or e.uid!=h.data.attacker or d.owner!=h.uid): return false
				if d.reason=="contact":
					if e.uid!=h.data.attacker or d.owner!=h.uid:return false
					if d.has("conversion"):
						var c:Variant=d.conversion
						if not c is Dictionary or c.get("base")!=h.data.move or not w.Realtime.TransformSkill.SpecialBattle.conversion_contact(c):return false
						# Only an actual terminal Z receipt may authorize this
						# contact, not a copied move name or a crafted item event.
						if not events.any(func(row):return row.kind=="battle_action" and row.uid==e.uid and row.data.get("session")==d.session and row.data.get("rt",{}).get("attack")==h.data.rt.attack and row.data.get("z_conversion",{})==c):return false
					elif h.data.move not in ["TACKLE","QUICKATTACK"]+w.Realtime.BodySkill.PARTS.keys():return false
		elif d.reason not in ["status","periodic","periodic_harm","stamina","threshold"]: return false
		if e.kind=="skill_item_sash":
			if d.item!="FOCUSSASH" or d.reason!="survive" or d.owner!=e.uid or d.before!=d.cap or d.after!=1 or d.hit<=0: return false
		elif e.kind=="skill_item_consumed":
			if not berry(d.item) or d.reason not in ["bugbite","threshold","status","stamina"] or not d.get("status_before") is String or not d.get("status_after") is String: return false
			if d.reason!="bugbite" and d.owner!=e.uid: return false
			if d.reason=="threshold" and (Use.held_rule(d.item).get("consume","")!="heal" or d.before>float(d.cap)*heal_threshold(d.item,str(d.get("ability","")))/100.0): return false
			if d.has("flavor_confusion") and (not Use.held_rule(d.item).has("flavor") or d.session=="" or not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_confusion(d.flavor_confusion)):return false
			if d.reason=="status" and not cures(d.item,d.status_before): return false
			if d.reason=="stamina" and (not Stamina.BERRY_RESTORE.has(d.item) or d.hit!=0):return false
			if Stamina.BERRY_RESTORE.has(d.item):
				if d.reason not in ["bugbite","stamina"] or not Vitals.bounded(d.get("energy_before"),0,100) or not Vitals.bounded(d.get("energy_after"),0,100):return false
				if d.reason=="stamina" and d.energy_before>20.0:return false
				if not is_equal_approx(float(d.energy_after),minf(100.0,float(d.energy_before)+float(Stamina.BERRY_RESTORE[d.item]))):return false
			var after:=minf(float(d.cap),float(d.before)+berry_heal(d.item,int(d.cap)))
			if absf(after-float(d.after))>0.00001 or d.status_after!=("NONE" if cures(d.item,d.status_before) else d.status_before): return false
		else:
			var rule:=reaction_rule(d.item,d.reason)
			if rule.is_empty() or rule.has("status"):return false
			if rule.has("requires_type") or rule.has("excludes_type") or rule.has("excludes_ability"):
				if not d.get("types") is Array or not d.get("ability") is String or not reaction_matches(rule,d.types,d.ability):return false
			if rule.trigger=="periodic" and (d.hit!=0 or d.owner!=e.uid or d.session=="" or int(e.minute)%15!=0):return false
			if rule.trigger=="after_move" and (d.hit<=0 or d.owner!=e.uid):return false
			if rule.trigger=="contact" and (d.hit<=0 or d.owner==e.uid):return false
			# Historical shell bell receipts may aggregate a multi-hit
			# attack. Keep their original actual amount contract.
			var amount:=int(d.get("amount",0)) if rule.basis=="damage" else reaction_amount(rule,int(d.cap))
			if d.get("amount")!=amount or amount<1 or absf(float(d.after)-clampf(float(d.before)+(amount if rule.heal else -amount),0,float(d.cap)))>0.00001:return false
	return charge_hits.is_empty()
static func valid_active(w,duels:Dictionary,events:Array)->bool:
	var releases:Dictionary={};var charges:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="rt_move_released" and d.has("item_choice"):releases[d.session+"|"+e.uid+"|"+str(int(d.attack))]=d.item_choice
		if e.kind=="skill_item_damage" and d.rule.role=="source":charges[d.session+"|"+e.uid+"|"+str(int(d.attack))]={"item":d.rule.item,"hit":d.hit}
	for s in duels.values():
		for uid in s.get("rt",{}).get("motors",{}):
			var m:Dictionary=s.rt.motors[uid]
			if m.has("item_choice"):
				var lock:Dictionary=m.item_choice
				var key:String=s.id+"|"+uid+"|"+str(int(lock.attack))
				if releases.get(key,{})!=lock and (events.size()<500 or releases.has(key)):return false
			var a:Dictionary=m.get("attack",{})
			if a.has("item_gem"):
				var key:String=s.id+"|"+uid+"|"+str(int(a.id))
				if charges.get(key,{})!=a.item_gem and (events.size()<500 or charges.has(key)):return false
	return true
