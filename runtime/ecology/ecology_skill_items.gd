extends RefCounted
## Native held item rules operate on the existing held_item and canonical HP.
## No acquisition, duplicated inventory, PP, or synthetic item generation.
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const SELF_COSTS=preload("res://runtime/ecology/ecology_skill_registry.gd").SELF_COSTS
const EXCHANGE=preload("res://runtime/ecology/ecology_skill_registry.gd").VITAL_EXCHANGE
const PASSIVE={"MUSCLEBAND":{"category":0,"factor":1.1},"WISEGLASSES":{"category":1,"factor":1.1},"LIFEORB":{"category":-1,"factor":1.3}}
const TYPE_BOOST={"SILKSCARF":"NORMAL","CHARCOAL":"FIRE","MYSTICWATER":"WATER","MAGNET":"ELECTRIC","MIRACLESEED":"GRASS","NEVERMELTICE":"ICE","BLACKBELT":"FIGHTING","POISONBARB":"POISON","SOFTSAND":"GROUND","SHARPBEAK":"FLYING","TWISTEDSPOON":"PSYCHIC","SILVERPOWDER":"BUG","HARDSTONE":"ROCK","SPELLTAG":"GHOST","DRAGONFANG":"DRAGON","BLACKGLASSES":"DARK","METALCOAT":"STEEL","FAIRYFEATHER":"FAIRY"}
const HEAL_BERRY={"ORANBERRY":10,"SITRUSBERRY":-4}
const CURE_BERRY={"CHERIBERRY":"PARALYSIS","CHESTOBERRY":"SLEEP","PECHABERRY":"POISON","RAWSTBERRY":"BURN","ASPEARBERRY":"FROZEN","LUMBERRY":"ANY"}
const OTHER=["EVIOLITE","LEFTOVERS","SHELLBELL","ROCKYHELMET","FOCUSSASH","SOOTHEBELL","SAFETYGOGGLES"]
static func supported(item:String)->bool:
	return item=="" or PASSIVE.has(item) or TYPE_BOOST.has(item) or berry(item) or item in OTHER
const NATURAL_GIFTS={"CHERIBERRY":["FIRE",80],"CHESTOBERRY":["WATER",80],"PECHABERRY":["ELECTRIC",80],"RAWSTBERRY":["GRASS",80],"ASPEARBERRY":["ICE",80],"LEPPABERRY":["FIGHTING",80],"ORANBERRY":["POISON",80],"PERSIMBERRY":["GROUND",80],"LUMBERRY":["FLYING",80],"SITRUSBERRY":["PSYCHIC",80],"FIGYBERRY":["BUG",80],"WIKIBERRY":["ROCK",80],"MAGOBERRY":["GHOST",80],"AGUAVBERRY":["DRAGON",80],"IAPAPABERRY":["DARK",80],"RAZZBERRY":["STEEL",80],"BLUKBERRY":["FIRE",90],"NANABBERRY":["WATER",90],"WEPEARBERRY":["ELECTRIC",90],"PINAPBERRY":["GRASS",90],"POMEGBERRY":["ICE",90],"KELPSYBERRY":["FIGHTING",90],"QUALOTBERRY":["POISON",90],"HONDEWBERRY":["GROUND",90],"GREPABERRY":["FLYING",90],"TAMATOBERRY":["PSYCHIC",90],"CORNNBERRY":["BUG",90],"MAGOSTBERRY":["ROCK",90],"RABUTABERRY":["GHOST",90],"NOMELBERRY":["DRAGON",90],"SPELONBERRY":["DARK",90],"PAMTREBERRY":["STEEL",90],"WATMELBERRY":["FIRE",100],"DURINBERRY":["WATER",100],"BELUEBERRY":["ELECTRIC",100],"OCCABERRY":["FIRE",80],"PASSHOBERRY":["WATER",80],"WACANBERRY":["ELECTRIC",80],"RINDOBERRY":["GRASS",80],"YACHEBERRY":["ICE",80],"CHOPLEBERRY":["FIGHTING",80],"KEBIABERRY":["POISON",80],"SHUCABERRY":["GROUND",80],"COBABERRY":["FLYING",80],"PAYAPABERRY":["PSYCHIC",80],"TANGABERRY":["BUG",80],"CHARTIBERRY":["ROCK",80],"KASIBBERRY":["GHOST",80],"HABANBERRY":["DRAGON",80],"COLBURBERRY":["DARK",80],"BABIRIBERRY":["STEEL",80],"ROSELIBERRY":["FAIRY",80],"CHILANBERRY":["NORMAL",80],"LIECHIBERRY":["GRASS",100],"GANLONBERRY":["ICE",100],"SALACBERRY":["FIGHTING",100],"PETAYABERRY":["POISON",100],"APICOTBERRY":["GROUND",100],"LANSATBERRY":["FLYING",100],"STARFBERRY":["PSYCHIC",100],"ENIGMABERRY":["BUG",100],"MICLEBERRY":["ROCK",100],"CUSTAPBERRY":["GHOST",100],"JABOCABERRY":["DRAGON",100],"ROWAPBERRY":["DARK",100],"KEEBERRY":["FAIRY",100],"MARANGABERRY":["DARK",100],"HOPOBERRY":["FIGHTING",80]}
static func gift_info(item:String)->Dictionary:
	if not berry(item) or not NATURAL_GIFTS.has(item):return {}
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
	return HEAL_BERRY.has(item) or CURE_BERRY.has(item) or Stamina.BERRY_RESTORE.has(item)
static func active_item(w,a:Dictionary)->String:
	if a.held_item=="":return ""
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var env=w.Realtime.Program.EnvironmentSkill
	return "" if not env.active(s,"items").is_empty() or not env.active(s,"target:embargo:"+a.uid).is_empty() or not env.active(s,"target:corrode:"+a.uid).is_empty() else a.held_item
static func passive(w,a:Dictionary,stat:String,base:float)->float:
	if active_item(w,a)=="EVIOLITE" and stat in ["DEFENSE","SPECIAL_DEFENSE"] and not w.individual.species(a).get("evolutions",[]).is_empty(): return floorf(base*1.5)
	return base
static func damage_factor(a:Dictionary,category:int,mix:Dictionary,w=null)->float:
	var item:String=active_item(w,a) if w!=null else a.held_item
	if PASSIVE.has(item):
		var p:Dictionary=PASSIVE[item]
		return float(p.factor) if p.category==-1 or p.category==category else 1.0
	return 1.0
static func type_factor(a:Dictionary,t:String,w=null)->float:
	return 1.2 if TYPE_BOOST.get(active_item(w,a) if w!=null else a.held_item,"") == t else 1.0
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
	return maxi(1,floori(float(cap)/4.0)) if item=="SITRUSBERRY" else 10 if item=="ORANBERRY" else 0
static func cures(item:String,status:String)->bool:
	return CURE_BERRY.has(item) and status!="NONE" and (CURE_BERRY[item]==status or CURE_BERRY[item]=="ANY" or CURE_BERRY[item]=="POISON" and status=="TOXIC")
static func consume(w,a:Dictionary,owner:Dictionary,item:String,reason:String,hit:int,session:String)->void:
	if active_item(w,owner)!=item or not berry(item) or not a.alive or a.hp<=0 or HEAL_BERRY.has(item) and w.Realtime.Secondary.heal_blocked(w,a): return
	var before:float=float(a.hp)+float(a.hp_residual); var status:String=a.status; var cap:=Vitals.maximum(a)
	var energy_before:float=a.energy
	owner.held_item=""
	if HEAL_BERRY.has(item): heal_exact(a,berry_heal(item,cap))
	elif cures(item,status): a.status="NONE"; a.status_turns=0
	elif Stamina.BERRY_RESTORE.has(item):Stamina.restore_berry(a,item)
	var receipt:Dictionary={"owner":owner.uid,"item":item,"reason":reason,"hit":hit,"session":session,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap,"status_before":status,"status_after":a.status}
	if Stamina.BERRY_RESTORE.has(item):receipt.merge({"energy_before":energy_before,"energy_after":a.energy})
	w.event("skill_item_consumed",a.uid,receipt)
## Ownership changes only on the canonical held slot.
static func swap(a:Dictionary,b:Dictionary,w,gift:bool=false)->Dictionary:
	var x:String=a.held_item;var y:String=b.held_item
	var ability:String=w.Realtime.TransformSkill.ability(b)
	var ok:bool=x!=y and (not gift or x!="" and y=="") and supported(x) and supported(y) and ability!="STICKYHOLD"
	if ok:a.held_item=y;b.held_item=x
	return {"own":x,"other":y,"ability":ability,"swapped":ok,"after":[a.held_item,b.held_item]}
static func valid_swap(p:Dictionary,gift:bool=false)->bool:
	if not p.get("own") is String or not p.get("other") is String or not p.get("ability") is String or not p.get("swapped") is bool or not p.get("after") is Array or p.after.size()!=2:return false
	var ok:bool=p.own!=p.other and (not gift or p.own!="" and p.other=="") and supported(p.own) and supported(p.other) and p.ability!="STICKYHOLD"
	return p.swapped==ok and p.after==([p.other,p.own] if ok else [p.own,p.other])
## Latest own consumed berry may be recovered once. The actual event,
## not a catalogue item name or a second inventory, funds the recovery.
static func recycle_offer(w,s:Dictionary,a:Dictionary)->Dictionary:
	if a.held_item!="":return {}
	for i in range(w.events.size()-1,-1,-1):
		var e:Dictionary=w.events[i];var d:Dictionary=e.data
		if e.uid!=a.uid or d.get("session")!=s.id:continue
		if e.kind=="skill_item_recycled":return {}
		if e.kind=="skill_item_consumed" and d.owner==a.uid and berry(d.item):
			return {"item":d.item,"minute":e.minute,"hit":d.hit,"reason":d.reason}
	return {}
static func recycle(w,s:Dictionary,a:Dictionary,attack:Dictionary)->bool:
	var p:=recycle_offer(w,s,a)
	if p.is_empty() or not Stamina.valid_cost(attack,attack.program.base):return false
	a.held_item=p.item
	w.event("skill_item_recycled",a.uid,{"session":s.id,"attack":attack.id,"tick":s.rt.ticks,"consumed":p})
	return true
static func after_hit(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String,hit:int,amount:int)->void:
	if amount<=0: return
	w.Realtime.Program.EnvironmentSkill.on_direct_ko(w,s,a,b,hit)
	w.Realtime.StatusSkill.contact_cure(w,s,a,b,move,hit)
	if move=="PAYDAY":w.Trainer.payday(w,s,a,hit)
	# Native draining/recoil is derived from the one actual HP debit,
	# never from nominal move power or a second attack.
	if EXCHANGE.has(move) and a.hp>0 and (EXCHANGE[move]<0 or not w.Realtime.Secondary.heal_blocked(w,a)):
		var ratio:float=EXCHANGE[move]
		var value:=maxi(1,floori(float(amount)*absf(ratio)))
		var before:=float(a.hp)+float(a.hp_residual);var cap:=Vitals.maximum(a)
		if ratio>0:heal_exact(a,value)
		else:damage_exact(w,a,value)
		w.event("skill_vital_exchange",a.uid,{"move":move,"hit":hit,"session":s.id,"amount":value,"damage":amount,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap})
	# BUG BITE consumes the target's actual berry before any automatic
	# berry trigger. This is a transfer to the attacker's mouth, not loot.
	if move in ["BUGBITE","PLUCK"] and berry(b.held_item) and a.hp>0: consume(w,a,b,b.held_item,"bugbite",hit,s.id)
	if move in ["COVET","THIEF"] and a.hp>0 and a.held_item=="" and b.held_item!="" and supported(b.held_item) and w.Realtime.TransformSkill.ability(b)!="STICKYHOLD":
		var stolen:String=b.held_item
		b.held_item="";a.held_item=stolen
		w.event("skill_item_transfer",a.uid,{"owner":b.uid,"item":stolen,"move":move,"hit":hit,"session":s.id})
	if move=="KNOCKOFF" and b.held_item!="" and supported(b.held_item) and w.Realtime.TransformSkill.ability(b)!="STICKYHOLD":
		var dropped:String=b.held_item;b.held_item=""
		w.event("skill_item_removed",b.uid,{"source":a.uid,"item":dropped,"move":move,"hit":hit,"session":s.id})
	if move=="INCINERATE" and berry(b.held_item):
		var burned:String=b.held_item;b.held_item=""
		w.event("skill_item_destroyed",b.uid,{"source":a.uid,"item":burned,"move":move,"hit":hit,"session":s.id})
	if b.hp>0:
		if HEAL_BERRY.has(b.held_item) and Vitals.percent(b)<=50: consume(w,b,b,b.held_item,"threshold",hit,s.id)
		elif cures(b.held_item,b.status): consume(w,b,b,b.held_item,"status",hit,s.id)
	if b.held_item=="ROCKYHELMET" and a.hp>0 and move in ["TACKLE","QUICKATTACK"]+w.Realtime.BodySkill.PARTS.keys():
		react(w,a,b,"ROCKYHELMET","contact",hit,s.id,maxi(1,floori(float(Vitals.maximum(a))/6.0)),false)
static func self_cost(move:String,reason:String,effect:String,cap:int,before:float)->float:
	var mode:String=SELF_COSTS.get(move,"")
	if mode=="half_hp":return minf(before,maxf(1.0,floorf(float(cap)/2.0)))
	if mode=="release" or mode=="contact" and effect in ["damage","debuff"]:return before
	if mode=="crash" and reason in ["missed","guard_blocked","blocked","contact"] and effect in ["miss","immune"]:return minf(before,maxf(1.0,floorf(float(cap)/2.0)))
	return 0.0
static func after_terminal(w,s:Dictionary,a:Dictionary,d:Dictionary)->void:
	if a.hp<=0 or not SELF_COSTS.has(d.move):return
	var before:float=float(a.hp)+float(a.hp_residual)
	var cap:=Vitals.maximum(a)
	var amount:=self_cost(d.move,d.rt.reason,d.effect,cap,before)
	if amount<=0:return
	Vitals.harm(w,a,amount*100.0/float(cap))
	if a.hp==0:w.Motor.knockout_air(w,a);w.Realtime.note_knockout(s)
	w.event("skill_self_cost",a.uid,{"session":s.id,"move":d.move,"serial":d.serial,"attack":d.rt.attack,"cap":cap,"before":before,"after":float(a.hp)+float(a.hp_residual)})
static func after_move(w,s:Dictionary,a:Dictionary,hit:int,damage:int)->void:
	if damage<=0 or a.hp<=0: return
	if a.held_item=="LIFEORB":
		react(w,a,a,"LIFEORB","recoil",hit,s.id,maxi(1,floori(float(Vitals.maximum(a))/10.0)),false)
	elif a.held_item=="SHELLBELL" and Vitals.percent(a)<100:
		react(w,a,a,"SHELLBELL","drain",hit,s.id,maxi(1,floori(float(damage)/8.0)),true)
static func react(w,a:Dictionary,owner:Dictionary,item:String,reason:String,hit:int,session:String,amount:int,heal:bool)->void:
	if active_item(w,owner)!=item or a.hp<=0 or heal and w.Realtime.Secondary.heal_blocked(w,a): return
	var before:float=float(a.hp)+float(a.hp_residual); var cap:=Vitals.maximum(a)
	if heal: heal_exact(a,amount)
	else: damage_exact(w,a,amount)
	w.event("skill_item_reacted",a.uid,{"owner":owner.uid,"item":item,"reason":reason,"hit":hit,"session":session,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap,"amount":amount})
static func tick(w,a:Dictionary)->void:
	if not a.alive or a.is_egg or a.hp<=0: return
	if cures(a.held_item,a.status): consume(w,a,a,a.held_item,"status",0,"")
	if Stamina.BERRY_RESTORE.has(a.held_item) and a.energy<=20.0:consume(w,a,a,a.held_item,"stamina",0,w.duel_of(a.uid))
	if a.held_item=="LEFTOVERS" and Vitals.percent(a)<100 and w.duel_of(a.uid)!="" and w.minute%15==0:
		react(w,a,a,"LEFTOVERS","periodic",0,w.duel_of(a.uid),maxi(1,floori(float(Vitals.maximum(a))/16.0)),true)
static func valid_history(w,actors:Dictionary,events:Array)->bool:
	var hits:Dictionary={}; var used:Dictionary={}; var first:=0;var consumed:Dictionary={};var recovered:Dictionary={};var releases:Dictionary={};var terminals:Dictionary={};var paid_costs:Dictionary={};var flings:Dictionary={}
	for e in events:
		if e.kind=="hit":
			if first==0: first=int(e.data.serial)
			hits[int(e.data.serial)]=e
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
			if d.move=="RECYCLE":releases[d.session+"|"+str(int(d.attack))]=e
			if d.move=="NATURALGIFT":
				var gift:Dictionary=d.get("natural_gift",{})
				if not valid_gift(gift):return false
				flings[d.session+"|"+str(int(d.attack))]={"uid":e.uid,"gift":gift}
			if d.move=="FLING":
				if not valid_fling(w,d.get("fling")):return false
				flings[d.session+"|"+str(int(d.attack))]={"uid":e.uid,"item":d.fling.item,"power":d.fling.power}
		elif e.kind=="skill_item_consumed":
			var d:Dictionary=e.data
			if d.get("owner")==e.uid and berry(str(d.get("item",""))):
				consumed[d.session+"|"+e.uid]={"item":d.item,"minute":e.minute,"hit":d.hit,"reason":d.reason}
		elif e.kind=="skill_item_recycled":
			var d:Dictionary=e.data
			var k:String=d.get("session","")+"|"+e.uid
			if not actors.has(e.uid) or not d.get("consumed") is Dictionary or not consumed.has(k) or consumed[k]!=d.consumed or not Stamina.integer(d.get("attack")) or not Stamina.integer(d.get("tick")):return false
			var rk:String=d.session+"|"+str(int(d.attack))
			var release:Dictionary=releases.get(rk,{})
			if release.is_empty() or release.uid!=e.uid or release.data.tick>d.tick or recovered.has(rk):return false
			consumed.erase(k);recovered[rk]=e.uid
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
			if d.get("amount")!=value or absf(float(d.after)-clampf(float(d.before)+(value if ratio>0 else -value),0,float(d.cap)))>0.00001:return false
			if first>0 and d.hit>=first:
				var h:Dictionary=hits.get(int(d.hit),{})
				if h.is_empty() or h.data.get("attacker")!=e.uid or h.data.get("session")!=d.session or h.data.get("move")!=d.move or h.data.get("amount")!=d.damage:return false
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
				if d.reason=="contact" and (e.uid!=h.data.attacker or d.owner!=h.uid or h.data.move not in ["TACKLE","QUICKATTACK"]+w.Realtime.BodySkill.PARTS.keys()): return false
		elif d.reason not in ["status","periodic","stamina"]: return false
		if e.kind=="skill_item_sash":
			if d.item!="FOCUSSASH" or d.reason!="survive" or d.owner!=e.uid or d.before!=d.cap or d.after!=1 or d.hit<=0: return false
		elif e.kind=="skill_item_consumed":
			if not berry(d.item) or d.reason not in ["bugbite","threshold","status","stamina"] or not d.get("status_before") is String or not d.get("status_after") is String: return false
			if d.reason!="bugbite" and d.owner!=e.uid: return false
			if d.reason=="threshold" and (not HEAL_BERRY.has(d.item) or d.before>float(d.cap)/2.0): return false
			if d.reason=="status" and not cures(d.item,d.status_before): return false
			if d.reason=="stamina" and (not Stamina.BERRY_RESTORE.has(d.item) or d.hit!=0):return false
			if Stamina.BERRY_RESTORE.has(d.item):
				if d.reason not in ["bugbite","stamina"] or not Vitals.bounded(d.get("energy_before"),0,100) or not Vitals.bounded(d.get("energy_after"),0,100):return false
				if d.reason=="stamina" and d.energy_before>20.0:return false
				if not is_equal_approx(float(d.energy_after),minf(100.0,float(d.energy_before)+float(Stamina.BERRY_RESTORE[d.item]))):return false
			var after:=minf(float(d.cap),float(d.before)+berry_heal(d.item,int(d.cap)))
			if absf(after-float(d.after))>0.00001 or d.status_after!=("NONE" if cures(d.item,d.status_before) else d.status_before): return false
		else:
			var amount:=0; var heal:=false
			match d.item:
				"LIFEORB": amount=maxi(1,floori(float(d.cap)/10.0))
				"ROCKYHELMET": amount=maxi(1,floori(float(d.cap)/6.0))
				"LEFTOVERS": amount=maxi(1,floori(float(d.cap)/16.0)); heal=true
				"SHELLBELL": amount=int(d.get("amount",0)); heal=true
				_: return false
			if d.get("amount")!=amount or amount<1 or absf(float(d.after)-clampf(float(d.before)+(amount if heal else -amount),0,float(d.cap)))>0.00001: return false
	return true
