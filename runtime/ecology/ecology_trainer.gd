extends RefCounted
## Authority remains in world.animals. A team is an ordered view of the
## actor's custody fields; the native bag is the only item-count owner.
const Bag=preload("res://runtime/pokemon_bag.gd")
const Capture=preload("res://runtime/pokemon_capture.gd")
const Party=preload("res://runtime/pokemon_party.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const ItemUse=preload("res://runtime/pokemon_item_use.gd")
const Evolution=preload("res://runtime/pokemon_evolution.gd")
const PACK_PATH="res://runtime/ecology/data/legacy_machine_packs.json"
const PLAYER="trainer:player"
const MODES=["follow","free","stay"]
const STARTER_BALLS=10

static func trainer_id(id:String)->bool:
	return id.begins_with("trainer:") and id.length()>8 and id.length()<=96

static func register(w,id:String,starter_balls:int=0)->bool:
	if not trainer_id(id) or w.trainers.has(id) or starter_balls<0: return false
	var bag=Bag.new(w.individual.catalog)
	if starter_balls>0 and not bag.add("POKEBALL",starter_balls): return false
	w.trainers[id]={"bag":bag.snapshot()}
	return true

static func bag(w,id:String)->RefCounted:
	if not w.trainers.has(id): return null
	var b=Bag.new(w.individual.catalog)
	if not b.restore(w.trainers[id].bag): return null
	return b

# Existing native effect owners are used only when the real-time
# ecology has the corresponding mechanic. Unsupported legacy items remain
# valid inventory objects, never silently consumed.
static func pack_data(w)->Dictionary:
	var d:Variant=w.individual.source_data(PACK_PATH)
	return d if d is Dictionary else {}
static func pack_rule(w,id:String)->Dictionary:
	return pack_data(w).get("packs",{}).get(id,{})
static func open_machine_pack(w,owner:String,id:String)->Dictionary:
	if w.biology_pending():return ItemUse.result(false,"biology_busy")
	var rule:=pack_rule(w,id);var b=bag(w,owner)
	if rule.is_empty() or b==null or b.quantity(id)<1:return ItemUse.result(false,"missing_pack")
	var pool:Array=pack_data(w).get("pools",{}).get(rule.type,[])
	if pool.is_empty():return ItemUse.result(false,"missing_pool")
	# Clone the world RNG only until the entire bag exchange is proven.
	# A full stack cannot consume the pack or advance the real RNG.
	var rng:=RandomNumberGenerator.new();rng.seed=w.rng.seed;rng.state=w.rng.state
	var outputs:Dictionary={}
	for i in range(int(rule.count)):
		var pick:String=pool[rng.randi_range(0,pool.size()-1)]
		outputs[pick]=int(outputs.get(pick,0))+1
	if not b.exchange({id:1},outputs):return ItemUse.result(false,"bag_full")
	w.rng.state=rng.state;w.trainers[owner].bag=b.snapshot()
	w.event("trainer_machine_pack",owner,{"item":id,"type":rule.type,"outputs":outputs})
	return ItemUse.result(true,"opened",{"outputs":outputs})
static func item_evolution_target(w,a:Dictionary,id:String)->String:
	if id in ["ALORASTONE","GALARSTONE"] or not contained(a) or a.hp<=0:return ""
	var p:NextGenPokemonIndividual=w.individual.unit(a)
	for candidate in Evolution.candidates(p,"item",{"item":id,"time":"night" if w.minute%1440<360 or w.minute%1440>=1200 else "day"}):
		if w.Profiles.supports_species(candidate.target) and candidate.target not in w.KantoTrialMap.RETIRED_SPECIES:return candidate.target
	return ""
static func evolution_item(w,id:String)->bool:
	if id in ["ALORASTONE","GALARSTONE"]:return false
	return w.kanto_catalog.get("native_evolution_edges",[]).any(func(e):return e[2] in ["Item","ItemMale","ItemFemale","ItemDay","ItemNight","ItemHappiness"] and e[3]==id and w.individual.catalog.has_record("species",e[1]) and e[1] not in w.KantoTrialMap.RETIRED_SPECIES)
static func can_hold(w,id:String)->bool:
	return id!="" and w.Realtime.Items.supported(id) and w.individual.catalog.has_record("items",id) and "KeyItem" not in w.individual.catalog.get_record("items",id).get("flags",[])
static func apriplum_rule(w,id:String)->Dictionary:
	var d:Variant=w.individual.source_data("res://runtime/ecology/data/legacy_apriplum.json")
	return d.get("fruits",{}).get(id,{}) if d is Dictionary else {}
static func party_item_mode(w,id:String)->String:
	var item:Dictionary=w.individual.catalog.get_record("items",id)
	if item.is_empty() or item.has("legacy_requirements"):return ""
	if item.get("move") is String and int(item.get("field_use",0)) in [3,4,5]:return "machine"
	if evolution_item(w,id):return "evolve"
	var rule:=ItemUse.program(id,true)
	if not rule.is_empty() and (int(item.get("field_use",0))==1 or rule.profile_override or not rule.outputs.is_empty()):return rule.mode
	if can_hold(w,id) and (int(item.get("field_use",0))==0 or w.Realtime.Items.has_effect(id)):return "held"
	return ""
static func use_party_item(w,owner:String,uid:String,id:String,mode:String="")->Dictionary:
	if w.biology_pending():return ItemUse.result(false,"biology_busy")
	var b=bag(w,owner);var a:Dictionary=w.animals.get(uid,{})
	if b==null or a.is_empty() or not owned(a,owner) or not a.alive or a.is_egg or a.species_id=="HUMAN" or w.duel_of(uid)!="":return ItemUse.result(false,"invalid_target")
	if mode=="take":
		var old:String=a.held_item
		if old=="" or not b.add(old):return ItemUse.result(false,"no_item_or_full")
		a.held_item="";w.trainers[owner].bag=b.snapshot()
		return ItemUse.result(true,"taken")
	var actual:=party_item_mode(w,id)
	if mode=="" :mode=actual
	if b.quantity(id)<1 or (mode!=actual and not (mode=="held" and can_hold(w,id))) or mode=="":return ItemUse.result(false,"unsupported_or_missing")
	var item:Dictionary=w.individual.catalog.get_record("items",id)
	if mode=="evolve":
		var target:=item_evolution_target(w,a,id)
		if target=="":return ItemUse.result(false,"evolution_condition_not_met")
		if not w.evolve(a,target,int(a.level),id):return ItemUse.result(false,"evolution_failed")
		return ItemUse.result(true,"evolved",{"target":target})
	if mode=="held":
		var old:String=a.held_item
		if old==id or not b.remove(id) or (old!="" and not b.add(old)):return ItemUse.result(false,"no_effect_or_full")
		a.held_item=id;w.trainers[owner].bag=b.snapshot()
		return ItemUse.result(true,"held")
	var p:=NextGenPokemonIndividual.new(w.individual.catalog)
	if not p.restore(a):return ItemUse.result(false,"invalid_target")
	var state:Dictionary=p.state
	var result:Dictionary=ItemUse.result(false,"no_effect")
	var rule:=ItemUse.program(id,true)
	var rng:RandomNumberGenerator=null
	if ItemUse.requires_rng(rule):
		rng=RandomNumberGenerator.new();rng.seed=w.rng.seed;rng.state=w.rng.state
	if mode=="machine":
		var move:String=item.move
		if move not in p.species_record().get("tutor_moves",[]) or not p.catalog.has_record("moves",move):return ItemUse.result(false,"incompatible_move")
		result=ItemUse.result(p.learn_move(move),"machine")
	else:
		# Only the HP representation differs. The rule and other primitives
		# are identical; the existing vitality owner carries fractional HP.
		var heal:=func(target:Dictionary,amount:int)->bool:return Vitals.change(target,float(amount)*100.0/maxi(1,Vitals.maximum(target)))>0.0
		result=ItemUse.execute(rule,p,-1,{"heal":heal},rng)
		for move in result.get("learnable_moves",[]):p.learn_move(move)
	if not result.ok:return result
	if state.hp>0 and a.hp==0:
		state.erase("ko_recover_at");state.erase("ko_danger_since");state.hp_residual=0.0
	if state.hp==Vitals.maximum(state):state.hp_residual=0.0
	if not p.validate(state) or not Vitals.valid(state,w.minute):return ItemUse.result(false,"invalid_candidate")
	var outputs:Dictionary=rule.get("outputs",{})
	if not outputs.is_empty():
		if not b.exchange({id:1},outputs):return ItemUse.result(false,"bag_full")
	elif bool(item.get("consumable",false)) and not b.remove(id):return ItemUse.result(false,"debit_failed")
	# Commit only the fields touched by existing item effects. Do not
	# replace movement, combat or physical identity dictionaries.
	for key in ["hp","hp_residual","status","status_turns","energy","exp","level","moves","iv","ev","happiness","contest","stat_nature","ability"]:
		a[key]=state[key]
	for key in ["ko_recover_at","ko_danger_since"]:
		if not state.has(key):a.erase(key)
	if a.level>=100:a.exp_fraction=0
	if a.hp>0 and a.activity=="knockdown":a.activity="rest"
	if rng!=null:w.rng.state=rng.state
	w.trainers[owner].bag=b.snapshot()
	return result
# One real two-party exchange. Prices for imported goods are native.
# Only new ecology raw materials need a local price baseline.
const MATERIAL_PRICE={"ECO_WOOD":20,"ECO_STONE":15,"ECO_RAW_STONE":15,"ECO_RAW_METAL":50,"ECO_FIBER":10,"ECO_PLANK":35,"ECO_CORD":30,"ECO_CLOTH":60,"ECO_CHARCOAL":25,"ECO_REFINED_METAL":100,"ECO_QUARTZ":80,"ECO_CLAY":15,"ECO_LIMESTONE":15,"ECO_BASALT":20,"ECO_HONEY":60,"ECO_SHELL":30,"ECO_SOIL":10,"ECO_COMPOST":25}
static func trade_price(w,id:String,buy:bool)->int:
	if id=="" or id.begins_with("DMIF_"):return 0
	var row:Dictionary=w.individual.catalog.get_record("items",id)
	if row.is_empty() or "KeyItem" in row.get("flags",[]) or id.begins_with("ECO_BUILD_") or w.HumanNPC.E.gear(id):return 0
	var price:int=int(MATERIAL_PRICE.get(id,row.get("price",0)))
	var sale:int=int(row.get("sell_price",price/2)) if not MATERIAL_PRICE.has(id) else int(price/2)
	return price if buy and price>0 and sale>0 else sale if not buy and sale>0 and price>=sale else 0
static func trade_owner(w,at:Vector2i,uid:String)->String:
	var a:Dictionary=w.animals.get(uid,{})
	if a.is_empty() or a.get("player_avatar",false) or a.get("species_id","")!="HUMAN" or not w.HumanNPC.available(w,a) or not a.get("human_job",{}).is_empty() or not contact(w,PLAYER,at,a,3):return ""
	return w.HumanNPC.owner(a)
static func trade_quote(w,at:Vector2i,uid:String,want:String,n:int,offer:String,m:int)->Dictionary:
	if w.biology_pending():return ItemUse.result(false,"biology_busy")
	var other:=trade_owner(w,at,uid)
	if other=="" or other==PLAYER:return ItemUse.result(false,"unavailable")
	if n<0 or m<0 or n>Bag.STACK_LIMIT or m>Bag.STACK_LIMIT or n+m==0 or (want=="")!=(n==0) or (offer=="")!=(m==0) or want!="" and want==offer:return ItemUse.result(false,"invalid_offer")
	var ask:=trade_price(w,want,true);var bid:=trade_price(w,offer,false)
	if n>0 and ask<=0 or m>0 and bid<=0:return ItemUse.result(false,"not_tradeable")
	var player=bag(w,PLAYER);var npc=bag(w,other)
	if player==null or npc==null:return ItemUse.result(false,"unavailable")
	var debit:=n*ask-m*bid
	var balance:=money(w,PLAYER);var funds:=money(w,other)
	if balance-debit<0 or balance-debit>999999999 or funds+debit<0 or funds+debit>999999999:return ItemUse.result(false,"insufficient_money",{"net":debit})
	var receive:Dictionary={} if n==0 else {want:n}
	var pay:Dictionary={} if m==0 else {offer:m}
	if not player.exchange(pay,receive) or not npc.exchange(receive,pay):return ItemUse.result(false,"insufficient_stock",{"net":debit})
	return ItemUse.result(true,"quoted",{"net":debit,"other":other,"player":player.snapshot(),"npc":npc.snapshot(),"want":want,"quantity":n,"offer":offer,"offered":m,"ask":ask,"bid":bid,"before":[balance,funds],"after":[balance-debit,funds+debit]})
static func trade(w,at:Vector2i,uid:String,want:String,n:int,offer:String,m:int)->Dictionary:
	var q:=trade_quote(w,at,uid,want,n,offer,m)
	if not q.ok:return q
	w.trainers[PLAYER].bag=q.player;w.trainers[q.other].bag=q.npc
	w.trainers[PLAYER].money=q.after[0];w.trainers[q.other].money=q.after[1]
	w.event("trainer_trade",PLAYER,{"other":q.other,"actor":uid,"want":want,"quantity":n,"offer":offer,"offered":m,"ask":q.ask,"bid":q.bid,"before":q.before,"after":q.after})
	return ItemUse.result(true,"traded",{"net":q.net})
static func money(w,id:String)->int:
	return int(w.trainers.get(id,{}).get("money",0))
static func payday(w,s:Dictionary,a:Dictionary,hit:int)->void:
	var id:String=a.get("trainer_id","")
	if id=="" or not w.trainers.has(id) or not owned(a,id):return
	w.event("skill_payday",a.uid,{"trainer":id,"session":s.id,"hit":hit,"level":int(a.level),"amount":int(a.level)*5})
static func settle_payday(w,s:Dictionary,result:String)->void:
	if result not in ["knockout","round_limit"]:return
	var by_trainer:Dictionary={};var settled:Dictionary={}
	for e in w.events:
		if e.kind=="skill_payday_settled" and e.data.session==s.id:settled[e.uid]=true
	for e in w.events:
		if e.kind!="skill_payday" or e.data.session!=s.id:continue
		var d:Dictionary=e.data
		if settled.has(d.trainer) or not w.trainers.has(d.trainer) or not w.animals.has(e.uid):continue
		var a:Dictionary=w.animals[e.uid]
		if not owned(a,d.trainer) or not a.alive or a.hp<=0:continue
		if result=="knockout" and s.ids.any(func(uid):return w.Realtime.Group.opposing(s,a.uid,uid) and w.animals[uid].hp>0 and w.animals[uid].alive):continue
		if not by_trainer.has(d.trainer):by_trainer[d.trainer]=[]
		by_trainer[d.trainer].append(int(d.hit))
	for id in by_trainer:
		var hits:Array=by_trainer[id];var amount:=0
		for e in w.events:
			if e.kind=="skill_payday" and e.data.trainer==id and e.data.session==s.id and int(e.data.hit) in hits:amount+=int(e.data.amount)
		if amount<=0:continue
		var bonus:bool=w.events.any(func(e):return e.kind=="battle_action" and e.data.get("session")==s.id and e.data.get("move")=="HAPPYHOUR" and e.data.get("rt",{}).get("field_condition",{}).get("kind")=="happy_hour" and w.animals.has(e.uid) and owned(w.animals[e.uid],id))
		if bonus:amount*=2
		var before:=money(w,id)
		var after:=mini(999999999,before+amount)
		w.trainers[id].money=after
		w.event("skill_payday_settled",id,{"session":s.id,"hits":hits,"before":before,"after":after,"amount":amount,"result":result})
static func valid_money(w,rows:Dictionary,actors:Dictionary,events:Array)->bool:
	var hits:Dictionary={};var funds:Dictionary={};var settled:Dictionary={};var balances:Dictionary={}
	var floor_hit:=0;var bonuses:Dictionary={};var starts:Dictionary={}
	var bounded:bool=events.size()==500
	var away:=false
	var historical_player:bool=rows.has(PLAYER) or events.any(func(e):return e.kind=="trainer_wallet_depart" and e.uid==PLAYER)
	# Determine the retained prefix before validating references.
	for e in events:
		if e.kind=="hit" and floor_hit==0:floor_hit=int(e.data.serial)
		if e.kind in ["spar_started","spatial_battle_started","hunt_contact_started","bird_air_battle_started"]:starts[e.data.get("session","")]=true
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="hit":
			if floor_hit==0:floor_hit=int(d.serial)
			hits[int(d.serial)]=e
		elif e.kind=="battle_action" and d.get("move")=="HAPPYHOUR" and d.get("rt",{}).get("field_condition",{}).get("kind")=="happy_hour" and actors.has(e.uid):
			var id:String=actors[e.uid].get("trainer_id","")
			if id!="":bonuses[id+"|"+d.session]=true
		elif e.kind=="skill_payday":
			if d.size()!=5 or not (rows.has(d.get("trainer")) or d.get("trainer")==PLAYER and historical_player) or not actors.has(e.uid) or not d.get("session") is String or not w.Combat.integral(d.get("level")) or d.level<1 or d.level>100 or d.get("amount")!=d.level*5 or not w.Combat.integral(d.get("hit")) or d.hit<1 or funds.has(int(d.hit)):return false
			var h:Dictionary=hits.get(int(d.hit),{})
			if h.is_empty():
				if not bounded or starts.has(d.session) or (floor_hit>0 and d.hit>=floor_hit):return false
			elif h.data.move!="PAYDAY" or h.data.attacker!=e.uid or h.data.session!=d.session or h.data.amount<=0:return false
			funds[int(d.hit)]=d
		elif e.kind in ["trainer_wallet_depart","trainer_wallet_arrive"]:
			if e.uid!=PLAYER or d.size()!=2 or not d.get("region") is String or not w.RegionalMigration.Atlas.valid_id(d.region) or not w.Combat.integral(d.get("amount")) or d.amount<0 or d.amount>999999999:return false
			var region:String=str(w.get_meta("region_id",""))
			if region!="" and (region==d.region or w.RegionalMigration.Atlas.neighbor(region,w.RegionalMigration.delta(region,d.region))!=d.region):return false
			if e.kind=="trainer_wallet_depart":
				if away or balances.has(PLAYER) and balances[PLAYER]!=d.amount:return false
				balances.erase(PLAYER);away=true
			else:
				if balances.has(PLAYER):return false
				balances[PLAYER]=d.amount;away=false
		elif e.kind=="trainer_trade":
			if away:return false
			if e.uid!=PLAYER or d.size()!=10 or not d.get("other") is String or d.other==PLAYER or not historical_player or not rows.has(d.other) or not d.get("actor") is String or d.other!="trainer:human:"+d.actor:return false
			if not d.get("want") is String or not d.get("offer") is String or not w.Combat.integral(d.get("quantity")) or not w.Combat.integral(d.get("offered")) or d.quantity<0 or d.offered<0 or d.quantity>Bag.STACK_LIMIT or d.offered>Bag.STACK_LIMIT or d.quantity+d.offered==0 or (d.want=="")!=(d.quantity==0) or (d.offer=="")!=(d.offered==0) or d.want!="" and d.want==d.offer:return false
			if d.get("ask")!=trade_price(w,d.want,true) or d.get("bid")!=trade_price(w,d.offer,false) or d.quantity>0 and d.ask<=0 or d.offered>0 and d.bid<=0:return false
			if not d.get("before") is Array or not d.get("after") is Array or d.before.size()!=2 or d.after.size()!=2:return false
			var net:int=int(d.quantity)*int(d.ask)-int(d.offered)*int(d.bid)
			for i in range(2):
				var id:String=e.uid if i==0 else d.other
				if not w.Combat.integral(d.before[i]) or not w.Combat.integral(d.after[i]) or d.before[i]<0 or d.after[i]<0 or d.before[i]>999999999 or d.after[i]>999999999 or balances.has(id) and balances[id]!=d.before[i] or d.after[i]!=d.before[i]+(-net if i==0 else net):return false
				balances[id]=d.after[i]
		elif e.kind=="skill_payday_settled":
			if e.uid==PLAYER and away:return false
			if d.size()!=6 or not (rows.has(e.uid) or e.uid==PLAYER and historical_player) or not d.get("session") is String or d.result not in ["knockout","round_limit"] or not d.get("hits") is Array or d.hits.is_empty() or not w.Combat.integral(d.get("before")) or d.before<0 or not w.Combat.integral(d.get("amount")) or d.amount<=0 or d.get("after")!=mini(999999999,int(d.before)+int(d.amount)):return false
			if balances.has(e.uid) and balances[e.uid]!=d.before:return false
			var k:String=e.uid+"|"+d.session
			if settled.has(k):return false
			settled[k]=true
			var total:=0;var missing:=0
			var prefix:bool=bounded and not starts.has(d.session)
			for hit in d.hits:
				if not w.Combat.integral(hit) or hit<1 or d.hits.count(hit)!=1:return false
				if not funds.has(int(hit)):
					if not prefix or (floor_hit>0 and hit>=floor_hit):return false
					missing+=1
					continue
				var p:Dictionary=funds[int(hit)]
				if p.trainer!=e.uid or p.session!=d.session:return false
				total+=int(p.amount)
			# Each lost contribution was level*5, with level in 1..100.
			# Never waive the amount check for retained evidence.
			var factors:Array=[2] if bonuses.has(k) else ([1,2] if prefix else [1])
			var matched:bool=factors.any(func(f):return int(d.amount)%(5*int(f))==0 and d.amount>=(total+missing*5)*int(f) and d.amount<=(total+missing*500)*int(f))
			if not matched:return false
			balances[e.uid]=d.after
	if away and rows.has(PLAYER):return false
	for id in balances:
		if not rows.has(id) or rows[id].get("money",0)!=balances[id]:return false
	return true
static func team(w,id:String)->Array:
	var rows:Array=[]
	for a in w.animals.values():
		if a.get("trainer_id","")==id and a.alive: rows.append(a)
	rows.sort_custom(func(a,b): return int(a.party_slot)<int(b.party_slot))
	return rows.map(func(a):return a.uid)

static func slot(w,id:String)->int:
	var used:Dictionary={}
	for uid in team(w,id): used[int(w.animals[uid].party_slot)]=true
	for i in range(Party.PARTY_LIMIT):
		if not used.has(i): return i
	return -1

static func owned(a:Dictionary,id:String)->bool:
	return a.get("custody","")=="trainer" and a.get("trainer_id","")==id

static func contained(a:Dictionary)->bool:
	return a.has("containment")

static func relation(a:Dictionary,id:String)->Dictionary:
	return a.get("relationships",{}).get(id,{"affinity":0,"trust":0,"contact_minutes":0,"last_contact":-1})

static func willingness(a:Dictionary,id:String)->float:
	var r:=relation(a,id)
	return clampf((float(r.trust)*0.65+float(r.affinity)*0.35)/100.0,0.0,1.0)

static func permission(a:Dictionary,id:String,order:String)->bool:
	if not owned(a,id) or not a.alive: return false
	if order=="release": return contained(a)
	if order not in MODES and order!="recall": return false
	if order=="recall" and a.get("ball","")=="": return false
	# Emergency and social needs can override a non-emergency goal.
	return true

static func physical_contact(w,at:Vector2i,a:Dictionary,limit:int=3)->bool:
	if not w.inside(at) or not w.visible_body(a) or w.distance(at,w.pos(a.cell))>limit:return false
	if not w.Defense.detectable(w,at,a): return false
	var from:=Vector3(at.x*32.0,at.y*32.0,16.0)
	return w.Habitat.sight_clear(w,from,w.Motor.point3(w,a)+Vector3(0,0,8))
static func contact(w,id:String,at:Vector2i,a:Dictionary,limit:int=3)->bool:
	return w.trainers.has(id) and a.alive and not a.is_egg and physical_contact(w,at,a,limit)

static func greet(w,id:String,at:Vector2i,uid:String)->bool:
	if w.biology_pending() or not w.animals.has(uid): return false
	var a:Dictionary=w.animals[uid]
	if not contact(w,id,at,a) or w.Defense.active(a) or w.duel_of(uid)!="" or a.hp<=0: return false
	var r:=relation(a,id)
	if int(r.last_contact)>=0 and w.minute-int(r.last_contact)<5: return false
	Relations.contact(a,id,0,w.minute,true)
	record(w,a,"trainer_contact",{"trainer":id})
	return true

static func record(w,a:Dictionary,kind:String,data:Dictionary)->void:
	w.event(kind,a.uid,data)
	Relations.remember(a,{"kind":kind,"minute":w.minute,"data":data.duplicate(true)})

static func quiet(w,a:Dictionary)->bool:
	if w.duel_of(a.uid)!="" or w.rampage_ids.has(a.uid) or a.is_egg or not a.alive: return false
	if a.attached!="" or a.play_partner!="" or a.leisure_id!="" or not a.courtship.is_empty(): return false
	if not w.Defense.grounded(a) or w.Birds.dependent(a) or w.Tribes.on_duty(w,a.uid): return false
	for k in ["underground","bird_carry","bird_hunt","material_job","material_carry","cave_food","meat_carry","caught_by","rt_air","rt_space","rt_walk","battle_transform","morph","body_shape"]:
		if a.has(k): return false
	for hunter in w.animals.values():
		if hunter.get("bird_hunt",{}).get("prey","")==a.uid: return false
	return true

static func eligible(w,id:String,at:Vector2i,a:Dictionary)->bool:
	return not a.get("player_avatar",false) and not a.has("projection") and not w.biology_pending() and a.get("custody","")=="wild" and a.hp>0 and slot(w,id)>=0 and contact(w,id,at,a,5) and quiet(w,a)

static func bind(w,a:Dictionary,id:String,ball_id:String,put_inside:bool)->void:
	var index:=slot(w,id)
	w.Tribes.leave(w,a.uid,"trainer_join")
	w.Defense.clear(w,a,"trainer_join")
	w.SpatialMotion.release(a)
	a.erase("region_journey");a.custody="trainer"; a.trainer_id=id; a.party_slot=index
	a.ball=ball_id; a.original_trainer=id; a.obtained_map=w.region_id(w.pos(a.cell))
	a.trainer_mode="free"; a.trainer_anchor=a.cell.duplicate()
	if put_inside: enter(w,a,id)
	record(w,a,"trainer_joined",{"trainer":id,"ball":ball_id,"slot":index,"voluntary":not put_inside})

# Capture admission is not social invitation admission. A walking or
# conventionally fighting target can be hit by the physical ball.
static func capture_reason(w,id:String,at:Vector2i,a:Dictionary)->String:
	if a.get("player_avatar",false):return "direct_avatar"
	if a.has("projection"):return "temporary_energy_body"
	if w.biology_pending():return "world_transaction_pending"
	if a.get("custody","")!="wild":return "already_owned"
	if not a.alive or a.is_egg or a.hp<=0:return "invalid_capture_target"
	if slot(w,id)<0:return "party_full"
	if not contact(w,id,at,a,5):return "target_out_of_reach"
	if a.attached!="" or w.Birds.dependent(a) or w.Tribes.on_duty(w,a.uid) or w.rampage_ids.has(a.uid):return "target_reserved"
	for key in ["underground","bird_carry","bird_hunt","material_job","material_carry","cave_food","meat_carry","caught_by","rt_air","rt_space","battle_transform","morph","body_shape"]:
		if a.has(key):return "target_busy_"+key
	for hunter in w.animals.values():
		if hunter.get("bird_hunt",{}).get("prey","")==a.uid:return "target_hunted"
	var sid:String=w.duel_of(a.uid)
	if sid!="":
		var s:Dictionary=w.duels[sid]
		if s.ids.size()!=2 or s.has("predator") or s.has("competition") or s.has("rampage") or s.has("cave") or s.get("airborne_combat",false) or s.get("water_combat",false):return "target_special_bout"
	return ""
static func throw_supported(ball:String)->bool:
	# These depend on original story classifications not installed in
	# the current Kanto ecology. Never charge for an unavailable rule.
	return ball in Capture.BALLS and ball not in ["IN_DELTABALL","IN_ANCIENTBALL"]
static func begin_throw(w,id:String,at:Vector2i,uid:String,ball_id:String)->Dictionary:
	if not throw_supported(ball_id):return {"ok":false,"reason":"ball_effect_not_ported"}
	var pending:Dictionary=w.get_meta("trainer_throw_pending",{})
	if pending.has(id):return {"ok":false,"reason":"throw_pending"}
	if not w.animals.has(uid): return {"ok":false,"reason":"missing_target"}
	var a:Dictionary=w.animals[uid]
	var reason:=capture_reason(w,id,at,a)
	if reason!="":return {"ok":false,"reason":reason}
	if not Capture.compatible_ball(w.individual.species(a),ball_id):return {"ok":false,"reason":"incompatible_ball"}
	var b=bag(w,id)
	if b==null or ball_id not in Capture.BALLS or "PokeBall" not in w.individual.catalog.get_record("items",ball_id).get("flags",[]) or not b.remove(ball_id): return {"ok":false,"reason":"no_ball"}
	w.trainers[id].bag=b.snapshot()
	var origin:=Vector2(at)*32.0
	var thrower:String=w.get_meta("native_player_uid","") if id==PLAYER else ""
	var launch_z:=20.0
	if w.animals.has(thrower):
		var actor:Dictionary=w.animals[thrower]
		origin=w.Motor.point(actor)
		launch_z=w.Motor.point3(w,actor).z+Body.collision_volume(actor).z*0.85
	var target:Vector2=w.Motor.point(a)
	var h=w.Entities.Heightfield
	var token:Dictionary={"ok":true,"trainer":id,"uid":uid,"ball":ball_id,"origin":origin,"aim":target,"at":at,"settled":false,"thrower":thrower,"launch_z":h.sample(w,origin)+launch_z,"target_z":h.sample(w,target)+w.Motor.point3(w,a).z+Body.collision_volume(a).z*0.55}
	pending[id]=token;w.set_meta("trainer_throw_pending",pending)
	w.event("trainer_ball_launched",uid,{"trainer":id,"ball":ball_id,"origin":w.Motor.pack(origin),"aim":w.Motor.pack(target)})
	return token

# Sweep the current actual body positions, not a frozen target at launch.
# The first contact with a solid or a different body blocks the chosen throw.
static func ball_point(token:Dictionary,p:Vector2)->Vector3:
	var length:float=token.origin.distance_to(token.aim)
	var t:=clampf(token.origin.distance_to(p)/maxf(1.0,length),0.0,1.0)
	var arc:=4.0*t*(1.0-t)*clampf(length*0.24,12.0,42.0)
	return Vector3(p.x,p.y,lerpf(float(token.launch_z),float(token.target_z),t)+arc)
static func ball_contact(w,token:Dictionary,from:Vector2,to:Vector2)->Dictionary:
	var count:=maxi(1,ceili(from.distance_to(to)/5.0))
	var h=w.Entities.Heightfield
	var radius:=4.0
	var prior:=ball_point(token,from)
	for i in range(1,count+1):
		var now:=ball_point(token,from.lerp(to,float(i)/count))
		var best:=2.0;var hit_uid:=""
		var q:=Vector2i(roundi(now.x/32.0),roundi(now.y/32.0))
		if not w.inside(q) or now.z-radius<h.sample(w,Vector2(now.x,now.y)):best=1.0
		for row in w.solid_candidates(Rect2i(q-Vector2i(2,2),Vector2i(5,5))):
			var r:Dictionary=w.resources[row[1]]
			if not w.Entities.solid(r):continue
			var trunk:Vector3=w.Entities.trunk(r)
			var base:float=h.height(w,row[0])
			var center:=Vector3(row[0].x*32.0,row[0].y*32.0,base+trunk.z)
			var f:=Body.sweep_fraction(prior,now,center,trunk+Vector3.ONE*radius)
			if f>=0 and f<best:best=f
		for other in w.animals.values():
			if other.uid==token.get("thrower","") or not other.alive or not w.visible_body(other):continue
			var body:Vector3=Body.collision_volume(other)
			var center:Vector3=w.Motor.world_point3(w,other)+Vector3(0,0,body.z)
			var f:=Body.sweep_fraction(prior,now,center,body+Vector3.ONE*radius)
			if f>=0 and f<best:best=f;hit_uid=other.uid
		if best<=1.0:
			var hit:=prior.lerp(now,best)
			return {"fraction":(float(i-1)+best)/count,"uid":hit_uid,"point":Vector2(hit.x,hit.y),"world_point":hit}
		prior=now
	return {}

static func capture_context(w,owner:String,a:Dictionary,ball:String="")->Dictionary:
	# Use real active party, day/night and completed combat actions.
	# Do not invent fishing, Pokedex history or story classifications.
	var owned_species:Array=[];var active:Array=[];var max_level:=0
	for uid in team(w,owner):
		var ally:Dictionary=w.animals[uid]
		if ally.base_species not in owned_species:owned_species.append(ally.base_species)
		if not contained(ally) and ally.hp>0:
			active.append(ally);max_level=maxi(max_level,int(ally.level))
	var session:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var actions:int=int(session.get("turn",0))
	# Repeat failed throws outside combat no longer count as a first throw.
	if session.is_empty():
		for e in w.recent_events("trainer_ball_thrown"):
			if e.uid==a.uid and e.data.trainer==owner and not e.data.caught:actions+=1
	var sleep_ok:bool=ball=="IN_SNOREBALL" and not w.Realtime.StatusSkill.immune("SLEEP","IN_SNOREBALL",w.Realtime.TransformSkill.types(w,a),w.Realtime.TransformSkill.ability(a),w.Realtime.Items.active_item(w,a)) and w.Realtime.Program.EnvironmentSkill.status_guard(w,a,"SLEEP").is_empty()
	return {"wild":true,"capture_forbidden":false,"can_inflict_sleep":sleep_ok,"turn":actions,"night_or_cave":not w.Climate.daylight(w) or a.has("underground"),"owned_species":owned_species,"owned_count":owned_species.size(),"active_party":active,"max_active_level":max_level,"airborne":w.SpatialMotion.airborne(a),"environment":"Underwater" if w.Motor.point3(w,a).z<0 else "Surface"}
static func settle_throw(w,token:Dictionary,hit:bool,legacy_dodge:bool=false)->Dictionary:
	var pending:Dictionary=w.get_meta("trainer_throw_pending",{})
	var owner:String=token.get("trainer","")
	if not token.get("ok",false) or token.get("settled",true) or not is_same(pending.get(owner,{}),token):return {"ok":false,"reason":"already_settled"}
	pending.erase(owner)
	if pending.is_empty():w.remove_meta("trainer_throw_pending")
	token.settled=true
	var id:String=token.trainer; var uid:String=token.uid; var ball_id:String=token.ball; var at:Vector2i=token.at
	var result:Dictionary={"ok":true,"caught":false,"shakes":0,"missed":true}
	if not w.animals.has(uid): return result
	var a:Dictionary=w.animals[uid]
	if hit and capture_reason(w,id,at,a)=="":
		var strength:float=float(w.individual.stats(a).ATTACK)
		var speed:float=w.individual.speed_stat(a)
		var trust:=willingness(a,id)
		var resistance:float=clampf((float(a.energy)/100.0)*0.5+strength/(strength+100.0)*0.25+speed/(speed+100.0)*0.25,0.0,1.0)
		var dodge:float=clampf(speed/(speed+120.0)*float(a.energy)/100.0*(1.0-trust)*0.25,0.0,0.25)
		if not legacy_dodge or w.rng.randf()>=dodge:
			var ctx:=capture_context(w,id,a,ball_id)
			ctx.physical_resistance_multiplier=clampf(1.35-resistance+trust*0.55,0.35,1.9)
			result=Capture.attempt(w.individual.unit(a),ball_id,ctx,w.rng)
			result["missed"]=false
	record(w,a,"trainer_ball_thrown",{"trainer":id,"ball":ball_id,"caught":result.get("caught",false),"shakes":result.get("shakes",0),"missed":result.get("missed",false)})
	if result.get("caught",false):
		var sid:String=w.duel_of(uid)
		if sid!="":w.Combat.finish(w,sid,"interrupted")
		w.Social.cancel(w,a);w.Leisure.remove(w,a,"trainer_capture");w.Courtship.cancel(w,a)
		bind(w,a,id,ball_id,true)
		Capture.on_catch(w.individual.unit(a),ball_id,id,int(a.obtained_map))
		if ball_id in ["HEALBALL","IN_NUZLOCKEBALL"]:
			a.hp_residual=0.0;a.energy=100.0
	elif a.alive and a.get("custody","")=="wild" and w.duel_of(uid)=="": w.Defense.alert(w,a,"player",at,"player")
	return result

# Legacy low-level native test entry: production input uses the same paid
# token/sweep/settlement incrementally through TrainerBallFlight.
static func throw_ball(w,id:String,at:Vector2i,uid:String,ball_id:String)->Dictionary:
	var token:=begin_throw(w,id,at,uid,ball_id)
	if not token.ok: return token
	var contact:=ball_contact(w,token,token.origin,token.aim)
	return settle_throw(w,token,contact.get("uid","")==uid,true)

static func join(w,id:String,at:Vector2i,uid:String,ball_id:String="POKEBALL")->bool:
	if not w.animals.has(uid): return false
	var a:Dictionary=w.animals[uid]
	if not eligible(w,id,at,a) or willingness(a,id)<0.65 or w.Defense.active(a): return false
	if not Capture.compatible_ball(w.individual.species(a),ball_id):return false
	var b=bag(w,id)
	if b==null or ball_id not in Capture.BALLS or not b.remove(ball_id): return false
	w.trainers[id].bag=b.snapshot()
	bind(w,a,id,ball_id,false)
	return true

static func enter(w,a:Dictionary,id:String)->void:
	w.Defense.clear(w,a,"contained")
	w.SpatialMotion.release(a)
	w.Motor.cancel_walk(a)
	w.journey_paths.erase(a.uid); w.space_segments.erase(a.uid)
	a.erase("rt_position"); a.erase("space_destination")
	a.target=""; a.activity="rest"
	# A unique ball container is attached to the original UID. The default
	# internal environment explicitly suspends external biology; no healing.
	a.containment={"id":"ball:"+a.uid,"kind":"ball","owner":id,"clock":"paused"}
	w.motion_grid.clear(); w.motion_index_cache={}
	record(w,a,"trainer_contained",{"trainer":id,"container":a.containment.id})

# Unlike catching a stranger, recalling an owned actor may interrupt routine
# navigation and social activity. The ball/UID is the existing authority.
static func recall_result(w,id:String,at:Vector2i,uid:String)->Dictionary:
	if w.biology_pending():return {"ok":false,"reason":"world_transaction_pending","uid":uid}
	if not w.animals.has(uid):return {"ok":false,"reason":"missing_target"}
	var a:Dictionary=w.animals[uid]
	if not permission(a,id,"recall") or contained(a):return {"ok":false,"reason":"not_recallable","uid":uid}
	if not contact(w,id,at,a,6):return {"ok":false,"reason":"recall_out_of_reach","uid":uid}
	# Do not erase a live carrying, nesting, transformation or spatial
	# transaction. Return an actual reason instead of corrupting its ledger.
	for k in ["underground","bird_carry","bird_hunt","material_job","material_carry","cave_food","meat_carry","caught_by","rt_air","rt_space","battle_transform","morph","body_shape"]:
		if a.has(k):return {"ok":false,"reason":"recall_busy_"+k,"uid":uid}
	if a.attached!="" or w.Birds.dependent(a) or w.Tribes.on_duty(w,uid):return {"ok":false,"reason":"recall_reserved","uid":uid}
	for hunter in w.animals.values():
		if hunter.get("bird_hunt",{}).get("prey","")==uid:return {"ok":false,"reason":"recall_hunted","uid":uid}
	var sid:String=w.duel_of(uid)
	if sid!="":
		var s:Dictionary=w.duels[sid]
		if s.has("predator") or s.has("competition") or s.has("rampage"):return {"ok":false,"reason":"recall_special_bout","uid":uid}
		if w.Realtime.Secondary.escape_locked(w,s,uid):return {"ok":false,"reason":"recall_bound","uid":uid}
		if s.get("hostile",false) and s.ids.size()>2:
			if not w.Realtime.Group.withdraw_member(w,s,uid):return {"ok":false,"reason":"recall_wait_combat","uid":uid}
			w.Realtime.Group.detach_ready(w)
			if w.duel_of(uid)!="":
				var pending:Dictionary=w.get_meta("trainer_pending_recalls",{})
				pending[uid]={"trainer":id,"at":at};w.set_meta("trainer_pending_recalls",pending)
				return {"ok":true,"pending":true,"reason":"recall_wait_combat","uid":uid}
		else:
			w.Combat.finish(w,sid,"interrupted")
	w.Motor.cancel_walk(a)
	w.Social.cancel(w,a);w.Leisure.remove(w,a,"trainer_recall");w.Courtship.cancel(w,a)
	w.Defense.clear(w,a,"trainer_recall")
	if not quiet(w,a):return {"ok":false,"reason":"recall_reserved","uid":uid}
	enter(w,a,id)
	return {"ok":true,"uid":uid}
static func recall(w,id:String,at:Vector2i,uid:String)->bool:
	return recall_result(w,id,at,uid).get("ok",false)

# Only the original world owns the withdrawal queue. Complete the same
# request when the paid encounter has settled; never auto-recall a stranger.
static func pump_recalls(w)->void:
	if not w.has_meta("trainer_pending_recalls") or w.biology_pending():return
	var rows:Dictionary=w.get_meta("trainer_pending_recalls",{})
	for uid in rows.keys():
		if w.duel_of(uid)!="":continue
		var q:Dictionary=rows[uid];rows.erase(uid)
		var at:Vector2i=w.player_obstacle if q.trainer==PLAYER and w.inside(w.player_obstacle) else q.at
		var result:=recall_result(w,q.trainer,at,uid)
		if not result.get("ok",false):w.event("trainer_recall_failed",uid,{"trainer":q.trainer,"reason":result.get("reason","unavailable")})
	if rows.is_empty():w.remove_meta("trainer_pending_recalls")

static func release_actor(w,id:String,at:Vector2i,uid:String)->bool:
	if w.biology_pending() or not w.animals.has(uid) or not w.inside(at): return false
	var a:Dictionary=w.animals[uid]
	if not permission(a,id,"release"): return false
	for radius in range(2,7):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius: continue
				var p:=at+Vector2i(x,y)
				if not w.inside(p) or not w.SpatialMotion.landing_clear(w,a,p): continue
				if w.Profiles.aquatic_resident(a) and not w.Entities.Basins.supports(w,a,p):continue
				a.cell=w.xy(p); a.erase("containment"); a.trainer_anchor=a.cell.duplicate()
				a.activity="rest"; a.target=""
				w.motion_grid.clear(); w.motion_index_cache={}
				record(w,a,"trainer_released",{"trainer":id,"cell":a.cell.duplicate()})
				return true
	return false

static func switch_offer(w,s:Dictionary,a:Dictionary,move:String)->Dictionary:
	var id:String=s.get("trainer_bout","")
	if id=="" or s.ids.size()!=2 or s.ids[0]!=a.uid or not s.get("spatial_bout",false) or not owned(a,id) or a.hp<=0 or w.biology_pending() or not w.Defense.grounded(a) or w.Realtime.Secondary.escape_locked(w,s,a.uid):return {}
	var b:Dictionary=w.animals[s.ids[1]]
	if b.hp<=0 or not w.Defense.grounded(b):return {}
	var at:Vector2i=w.pos(a.trainer_anchor)
	if id==PLAYER:at=w.player_obstacle
	elif id.begins_with("trainer:human:"):
		var human:Dictionary=w.animals.get(id.trim_prefix("trainer:human:"),{})
		if human.is_empty() or human.hp<=0:return {}
		at=w.pos(human.cell)
	if not contact(w,id,at,a,6):return {}
	for uid in team(w,id):
		var r:Dictionary=w.animals[uid]
		if uid==a.uid or not contained(r) or r.hp<=0 or w.Birds.dependent(r):continue
		var view:=r.duplicate();view.erase("containment")
		if move=="HEALINGWISH":view.hp=Vitals.maximum(r);view.status="NONE";view.status_turns=0
		if not w.Realtime.native_ready(view) or not w.Combat.can_continue(view,false,true) or not w.Combat.Traits.willing(view,b,"social") or not w.Combat.Traits.willing(b,view,"social"):continue
		for radius in range(2,7):
			for y in range(-radius,radius+1):
				for x in range(-radius,radius+1):
					if maxi(absi(x),absi(y))!=radius:continue
					var q:=at+Vector2i(x,y)
					if not w.inside(q) or not w.SpatialMotion.landing_clear(w,r,q):continue
					if w.Profiles.aquatic_resident(r) and not w.Entities.Basins.supports(w,r,q):continue
					var pt:=Vector3(q.x*32.0,q.y*32.0,0)
					var dest:Vector3=w.Motor.point3(w,b)
					if pt.distance_to(dest)>192.0 or not w.Realtime.AirSkill.Water.open_segment(w,pt,dest):continue
					return {"uid":a.uid,"replacement":uid,"trainer":id,"at":w.xy(at),"cell":w.xy(q),"vector":w.Realtime.Secondary.stage_vector(s,s.rt.motors[a.uid])}
	return {}
static func settle_switch(w,s:Dictionary,p:Dictionary)->bool:
	var row:Dictionary=p.support[0];var a:Dictionary=w.animals[row.uid];var b:Dictionary=w.animals[s.ids[1]];var r:Dictionary=w.animals[row.replacement]
	var id:String=row.trainer;var q:Vector2i=w.pos(row.cell)
	if not permission(r,id,"release") or not quiet(w,a) or not w.SpatialMotion.landing_clear(w,r,q) or b.hp<=0:return false
	enter(w,a,id)
	r.cell=row.cell.duplicate();r.erase("containment");r.trainer_anchor=r.cell.duplicate()
	r.activity="rest";r.target=""
	w.motion_grid.clear();w.motion_index_cache={}
	record(w,r,"trainer_released",{"trainer":id,"cell":r.cell.duplicate()})
	var heal:Dictionary={}
	if p.kind=="switch_heal":
		var before_status:String=r.status
		heal=w.Realtime.Recovery.support(r,1.0);heal.status_before=before_status
		r.status="NONE";r.status_turns=0
	if not w.Combat.start_spatial(w,r,b,id,true):return false
	var next:String=w.duel_of(r.uid);var ns:Dictionary=w.duels[next]
	if p.kind=="switch_pass":w.Realtime.Secondary.write_vector(ns,ns.rt.motors[r.uid],row.vector)
	w.event("skill_switch_replacement",r.uid,{"session":next,"previous":s.id,"source":a.uid,"field":p.duplicate(true),"heal":heal})
	if w.Realtime.Command.directly_controlled(w,a):w.Realtime.Command.bind_direct(w,r.uid)
	return true

static func set_mode(w,id:String,uid:String,mode:String)->bool:
	if w.biology_pending() or not w.animals.has(uid): return false
	var a:Dictionary=w.animals[uid]
	if not permission(a,id,mode) or mode not in MODES: return false
	a.trainer_mode=mode; a.trainer_anchor=a.cell.duplicate()
	record(w,a,"trainer_goal",{"trainer":id,"mode":mode})
	return true

static func goal_tick(w,a:Dictionary)->bool:
	if a.get("custody","")!="trainer" or contained(a) or not w.Profiles.mobile(a): return false
	if a.hunger>=39 or a.thirst>=50 or a.energy<30 or w.Injury.needs_rest(a) or w.Defense.active(a) or w.duel_of(a.uid)!="" or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty(): return false
	var mode:String=a.trainer_mode
	var at:Vector2i=w.player_obstacle if a.trainer_id==PLAYER and mode=="follow" else w.pos(a.trainer_anchor)
	if mode=="follow" and str(a.trainer_id).begins_with("trainer:human:"):
		var human:Dictionary=w.animals.get(str(a.trainer_id).trim_prefix("trainer:human:"),{})
		if not human.is_empty() and human.alive and human.hp>0 and w.visible_body(human):at=w.pos(human.cell)
	if not w.inside(at): return false
	var here:Vector2i=w.pos(a.cell)
	var radius:int=3 if mode=="follow" else 8 if mode=="free" else 2
	if w.distance(here,at)<=radius: return false
	# Orders are goals, not forced position changes. A frightened or
	# exhausted creature can ignore them and attend to its real needs.
	if a.stress>85 and willingness(a,a.trainer_id)<0.4: return false
	var options:Array[Vector2i]=[]
	for d in w.DIRS:
		var p:Vector2i=at+d*2
		if w.inside(p) and w.region_id(p)==w.region_id(here) and (w.Entities.liquid_at(w,p) if w.Profiles.aquatic_resident(a) else w.walkable(p)): options.append(p)
	options.sort_custom(func(p,q):return w.distance(here,p)<w.distance(here,q))
	for p in options:
		if w.Profiles.aquatic_resident(a):
			var path:Array=w.Courtship.water_path(w,here,p)
			if not path.is_empty() and w.Motor.queue_ground(w,a,path[0],"swim"): return true
		else:
			w.approach(a,{"id":a.trainer_id,"goal":p},"fly" if w.Profiles.flies(a) else "crawl")
			if a.has("rt_walk") or a.has("rt_space") or w.pos(a.cell)!=here: return true
	return false

static func valid(w,rows:Variant,actors:Dictionary)->bool:
	if not rows is Dictionary: return false
	for id in rows:
		if not id is String or not trainer_id(id) or not rows[id] is Dictionary or rows[id].size()!=1+int(rows[id].has("money")): return false
		if rows[id].has("money") and (not w.Combat.integral(rows[id].money) or rows[id].money<0 or rows[id].money>999999999):return false
		var b=Bag.new(w.individual.catalog)
		if not b.restore(rows[id].get("bag")): return false
	var occupied:Dictionary={}
	for a in actors.values():
		if a.get("custody","")=="wild":
			if a.has("trainer_id") or a.has("containment") or a.has("party_slot") or a.has("trainer_mode") or a.has("trainer_anchor"): return false
			continue
		var id:Variant=a.get("trainer_id")
		if a.get("custody")!="trainer" or not id is String or not rows.has(id) or a.original_trainer=="" or a.ball=="" or a.is_egg: return false
		if not Capture.compatible_ball(w.individual.species(a),a.ball):return false
		if not w.Combat.integral(a.get("party_slot")) or int(a.party_slot)<0 or int(a.party_slot)>=Party.PARTY_LIMIT: return false
		if a.alive:
			var key:String=id+":"+str(int(a.party_slot))
			if occupied.has(key): return false
			occupied[key]=true
		var anchor:Variant=a.get("trainer_anchor")
		if a.get("trainer_mode") not in MODES or not anchor is Array or anchor.size()!=2 or not anchor.all(func(n):return w.Combat.integral(n)) or not w.inside(w.pos(anchor)): return false
		if contained(a):
			if not a.alive or a.containment!={"id":"ball:"+a.uid,"kind":"ball","owner":id,"clock":"paused"} or a.attached!="" or a.play_partner!="" or a.leisure_id!="" or not a.courtship.is_empty() or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or a.has("underground"): return false
	return true
