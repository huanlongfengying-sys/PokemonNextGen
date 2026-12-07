extends RefCounted
## Native held item rules operate on the existing held_item and canonical HP.
## No acquisition, duplicated inventory, PP, or synthetic item generation.
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const PASSIVE={"MUSCLEBAND":{"category":0,"factor":1.1},"WISEGLASSES":{"category":1,"factor":1.1},"LIFEORB":{"category":-1,"factor":1.3}}
const TYPE_BOOST={"SILKSCARF":"NORMAL","CHARCOAL":"FIRE","MYSTICWATER":"WATER","MAGNET":"ELECTRIC","MIRACLESEED":"GRASS","NEVERMELTICE":"ICE","BLACKBELT":"FIGHTING","POISONBARB":"POISON","SOFTSAND":"GROUND","SHARPBEAK":"FLYING","TWISTEDSPOON":"PSYCHIC","SILVERPOWDER":"BUG","HARDSTONE":"ROCK","SPELLTAG":"GHOST","DRAGONFANG":"DRAGON","BLACKGLASSES":"DARK","METALCOAT":"STEEL","FAIRYFEATHER":"FAIRY"}
const HEAL_BERRY={"ORANBERRY":10,"SITRUSBERRY":-4}
const CURE_BERRY={"CHERIBERRY":"PARALYSIS","CHESTOBERRY":"SLEEP","PECHABERRY":"POISON","RAWSTBERRY":"BURN","ASPEARBERRY":"FROZEN","LUMBERRY":"ANY"}
const OTHER=["EVIOLITE","LEFTOVERS","SHELLBELL","ROCKYHELMET","FOCUSSASH","SOOTHEBELL","SAFETYGOGGLES"]
static func supported(item:String)->bool:
	return item=="" or PASSIVE.has(item) or TYPE_BOOST.has(item) or HEAL_BERRY.has(item) or CURE_BERRY.has(item) or item in OTHER
static func berry(item:String)->bool:
	return HEAL_BERRY.has(item) or CURE_BERRY.has(item)
static func passive(w,a:Dictionary,stat:String,base:float)->float:
	if a.held_item=="EVIOLITE" and stat in ["DEFENSE","SPECIAL_DEFENSE"] and not w.individual.species(a).get("evolutions",[]).is_empty(): return floorf(base*1.5)
	return base
static func damage_factor(a:Dictionary,category:int,mix:Dictionary)->float:
	var item:String=a.held_item
	if PASSIVE.has(item):
		var p:Dictionary=PASSIVE[item]
		return float(p.factor) if p.category==-1 or p.category==category else 1.0
	return 1.0
static func type_factor(a:Dictionary,t:String)->float:
	return 1.2 if TYPE_BOOST.get(a.held_item,"") == t else 1.0
static func sash(a:Dictionary,amount:int)->bool:
	return a.held_item=="FOCUSSASH" and a.hp>1 and is_equal_approx(Vitals.percent(a),100.0) and amount>=a.hp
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
	if owner.held_item!=item or not berry(item) or not a.alive or a.hp<=0: return
	var before:float=float(a.hp)+float(a.hp_residual); var status:String=a.status; var cap:=Vitals.maximum(a)
	owner.held_item=""
	if HEAL_BERRY.has(item): heal_exact(a,berry_heal(item,cap))
	elif cures(item,status): a.status="NONE"; a.status_turns=0
	w.event("skill_item_consumed",a.uid,{"owner":owner.uid,"item":item,"reason":reason,"hit":hit,"session":session,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap,"status_before":status,"status_after":a.status})
static func after_hit(w,s:Dictionary,a:Dictionary,b:Dictionary,move:String,hit:int,amount:int)->void:
	if amount<=0: return
	# BUG BITE consumes the target's actual berry before any automatic
	# berry trigger. This is a transfer to the attacker's mouth, not loot.
	if move=="BUGBITE" and berry(b.held_item) and a.hp>0: consume(w,a,b,b.held_item,"bugbite",hit,s.id)
	if b.hp>0:
		if HEAL_BERRY.has(b.held_item) and Vitals.percent(b)<=50: consume(w,b,b,b.held_item,"threshold",hit,s.id)
		elif cures(b.held_item,b.status): consume(w,b,b,b.held_item,"status",hit,s.id)
	if b.held_item=="ROCKYHELMET" and a.hp>0 and move in ["TACKLE","QUICKATTACK"]+w.Realtime.BodySkill.PARTS.keys():
		react(w,a,b,"ROCKYHELMET","contact",hit,s.id,maxi(1,floori(float(Vitals.maximum(a))/6.0)),false)
static func after_move(w,s:Dictionary,a:Dictionary,hit:int,damage:int)->void:
	if damage<=0 or a.hp<=0: return
	if a.held_item=="LIFEORB":
		react(w,a,a,"LIFEORB","recoil",hit,s.id,maxi(1,floori(float(Vitals.maximum(a))/10.0)),false)
	elif a.held_item=="SHELLBELL" and Vitals.percent(a)<100:
		react(w,a,a,"SHELLBELL","drain",hit,s.id,maxi(1,floori(float(damage)/8.0)),true)
static func react(w,a:Dictionary,owner:Dictionary,item:String,reason:String,hit:int,session:String,amount:int,heal:bool)->void:
	if owner.held_item!=item or a.hp<=0: return
	var before:float=float(a.hp)+float(a.hp_residual); var cap:=Vitals.maximum(a)
	if heal: heal_exact(a,amount)
	else: damage_exact(w,a,amount)
	w.event("skill_item_reacted",a.uid,{"owner":owner.uid,"item":item,"reason":reason,"hit":hit,"session":session,"before":before,"after":float(a.hp)+float(a.hp_residual),"cap":cap,"amount":amount})
static func tick(w,a:Dictionary)->void:
	if not a.alive or a.is_egg or a.hp<=0: return
	if cures(a.held_item,a.status): consume(w,a,a,a.held_item,"status",0,"")
	if a.held_item=="LEFTOVERS" and Vitals.percent(a)<100 and w.duel_of(a.uid)!="" and w.minute%15==0:
		react(w,a,a,"LEFTOVERS","periodic",0,w.duel_of(a.uid),maxi(1,floori(float(Vitals.maximum(a))/16.0)),true)
static func valid_history(w,actors:Dictionary,events:Array)->bool:
	var hits:Dictionary={}; var used:Dictionary={}; var first:=0
	for e in events:
		if e.kind=="hit":
			if first==0: first=int(e.data.serial)
			hits[int(e.data.serial)]=e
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
				if d.reason=="bugbite" and (h.data.move!="BUGBITE" or e.uid!=h.data.attacker or d.owner!=h.uid): return false
				if d.reason=="contact" and (e.uid!=h.data.attacker or d.owner!=h.uid or h.data.move not in ["TACKLE","QUICKATTACK"]+w.Realtime.BodySkill.PARTS.keys()): return false
		elif d.reason not in ["status","periodic"]: return false
		if e.kind=="skill_item_sash":
			if d.item!="FOCUSSASH" or d.reason!="survive" or d.owner!=e.uid or d.before!=d.cap or d.after!=1 or d.hit<=0: return false
		elif e.kind=="skill_item_consumed":
			if not berry(d.item) or d.reason not in ["bugbite","threshold","status"] or not d.get("status_before") is String or not d.get("status_after") is String: return false
			if d.reason!="bugbite" and d.owner!=e.uid: return false
			if d.reason=="threshold" and (not HEAL_BERRY.has(d.item) or d.before>float(d.cap)/2.0): return false
			if d.reason=="status" and not cures(d.item,d.status_before): return false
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
