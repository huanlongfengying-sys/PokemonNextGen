extends RefCounted
## A human settlement is an ordinary social group. Its public project owns
## a worker assignment, never a second inventory or a second biological clock.
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const PUBLIC=["ECO_BUILD_BENCH","ECO_BUILD_TENT","ECO_BUILD_CHEST","ECO_BUILD_BARREL","ECO_BUILD_FIRE","ECO_BUILD_SMELTER","ECO_BUILD_ANVIL","ECO_BUILD_LOOM","ECO_BUILD_DRY_RACK","ECO_BUILD_COMPOST","ECO_BUILD_TRAINING_TARGET","ECO_BUILD_SHELF","ECO_BUILD_TANK","ECO_BUILD_ELECTRONICS","ECO_BUILD_BALL_PRESS","ECO_BUILD_HEAL_MACHINE","ECO_BUILD_PC","ECO_BUILD_INCUBATOR","ECO_BUILD_RESEARCH_LAB"]
const GROWTH={"ECO_BUILD_LOOM":3,"ECO_BUILD_DRY_RACK":3,"ECO_BUILD_COMPOST":3,"ECO_BUILD_TRAINING_TARGET":4,"ECO_BUILD_SHELF":5,"ECO_BUILD_TANK":5,"ECO_BUILD_ELECTRONICS":6,"ECO_BUILD_BALL_PRESS":7,"ECO_BUILD_HEAL_MACHINE":8,"ECO_BUILD_PC":8,"ECO_BUILD_INCUBATOR":9,"ECO_BUILD_RESEARCH_LAB":10}
const MATERIALS=["ECO_WOOD","ECO_STONE","ECO_RAW_METAL","ECO_RAW_STONE","ECO_FIBER","ECO_PLANK","ECO_CORD","ECO_CLOTH","ECO_CHARCOAL","ECO_REFINED_METAL","ECO_QUARTZ","ECO_CLAY","ECO_BRICK","ECO_GLASS","ECO_STEEL","ECO_METAL_PLATE","ECO_WIRE","ECO_GEAR","ECO_BEARING","ECO_MOTOR","ECO_INSULATOR","ECO_CIRCUIT","ECO_CHIP","ECO_DISPLAY","ECO_BATTERY_CELL"]
static func owner(a:Dictionary)->String:return "trainer:player" if a.get("player_avatar",false) else "trainer:human:"+str(a.uid)
static func eligible(w,a:Dictionary)->bool:
	return w.get_meta("direct_control_uid","")!=a.uid and a.get("species_id","")=="HUMAN" and not Brain.Human.child(a) and a.alive and a.hp>0 and a.custody=="wild" and not a.has("underground") and not a.has("region_journey") and not a.is_egg and a.hunger<35 and a.thirst<30 and a.energy>=50 and a.sleep_pressure<60 and not w.Climate.rest_window(w,a) and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and w.duel_of(a.uid)=="" and not w.Defense.active(a) and not w.rampage_ids.has(a.uid) and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty()
static func inventory(w,a:Dictionary)->Dictionary:return E.counts(w,owner(a))
static func facilities(w,center:Vector2i)->Dictionary:
	return w.Entities.Buildings.station_catalog(w,center,16)
# Native recipe planning is unchanged until it encounters a powered
# workstation. Resolve its actual component, never grant electricity.
static func recipe_index(w)->Dictionary:
	if not w.has_meta("human_recipe_index"):w.set_meta("human_recipe_index",Brain.recipe_index(E.RECIPES))
	return w.get_meta("human_recipe_index")

static func next_step(w,a:Dictionary,goal:String,offers:Dictionary={},radius:int=16,quantity:int=1,unavailable:Dictionary={},facilities_override:Variant=null)->Dictionary:
	var B=w.Entities.Buildings
	var observed:Dictionary=facilities_override if facilities_override is Dictionary else B.station_catalog(w,w.pos(a.cell),radius)
	var bag:=inventory(w,a)
	var step:=Brain.next_step(goal,maxi(1,quantity),bag,observed,E.RECIPES,E.GOODS,B.TYPES,offers,recipe_index(w),unavailable)
	if step.kind!="craft" or not E.RECIPES[step.recipe].get("powered",false):return step
	var station:Dictionary=w.resources.get(observed.get(step.station,{}).get("uid",""),{})
	if station.is_empty() or B.power_active(w,station):return step
	return power_plan(w,a,station,observed,bag,offers)

static func power_site(w,p:Vector2i,item:String)->bool:
	var B=w.Entities.Buildings
	return B.safe_cell(w,p,item) and (item!="ECO_BUILD_SOLAR_PANEL" or (B.layer_at(w,p,0).is_empty() and B.daylight_factor(w,p)>=0.9))

static func power_plan(w,a:Dictionary,station:Dictionary,observed:Dictionary,bag:Dictionary,offers:Dictionary={})->Dictionary:
	var B=w.Entities.Buildings
	var network:Dictionary=B.power_network(w,station)
	var sources:Array=[];var supply:=0;var demand:=0
	for id in network:
		var r:Dictionary=w.resources[id]
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		match B.power_role(r):
			"source":
				sources.append(r)
				if spec.get("ambient_power","")=="light":supply+=floori(float(spec.generate)*w.Climate.light(w)*B.daylight_factor(w,w.pos(r.cell)))
				elif B.lit(w,r):supply+=int(spec.generate)
			"battery":supply+=int(r.building.charge)
			"load":
				if not B.power_requested(w,r):continue
				demand+=int(spec.demand)
	var item:String=B.type_of(station)
	sources.sort_custom(func(x,y):return int(network[x.id])<int(network[y.id]) if network[x.id]!=network[y.id] else x.id<y.id)
	# Acquire the next real fuel batch before expiry. Do not extend a lit
	# generator for free; only its ordinary fuel action may do that.
	for r in sources:
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		if not spec.has("fuel_item") or int(r.building.fuel_until)>w.minute+60:continue
		if int(bag.get(spec.fuel_item,0))>=int(spec.fuel):
			if not B.lit(w,r):return {"kind":"power_fuel","item":B.type_of(r),"uid":r.id}
			continue
		var reserve:=Brain.next_step(spec.fuel_item,int(spec.fuel),bag,observed,E.RECIPES,E.GOODS,B.TYPES,offers,recipe_index(w))
		if reserve.kind not in ["ready","blocked"]:return reserve
	if supply>=demand and supply>0:return {"kind":"power_wait","item":item,"uid":station.id}
	for r in sources:
		var kind:String=B.type_of(r)
		var spec:Dictionary=B.TYPES[kind]
		if B.lit(w,r) or not spec.has("fuel_item"):continue
		var fuel:=Brain.next_step(spec.fuel_item,int(spec.fuel),bag,observed,E.RECIPES,E.GOODS,B.TYPES,offers,recipe_index(w))
		if fuel.kind=="ready":return {"kind":"power_fuel","item":kind,"uid":r.id}
		if fuel.kind!="blocked":return fuel
	# Only insufficient existing generation can request another physical
	# source. Prefer reachable free edges anywhere on the same component.
	var nodes:Array=network.keys()
	var here:Vector2i=w.pos(a.cell)
	nodes.sort_custom(func(x,y):return w.distance(here,w.pos(w.resources[x].cell))<w.distance(here,w.pos(w.resources[y].cell)))
	# Existing solar-only grids may expand their real daylight collection
	# before requiring refined metal and recurring charcoal. Darkness is
	# not a reason to endlessly install panels; the fuel path remains legal.
	var kinds:Array=["ECO_BUILD_GENERATOR"]
	if not sources.is_empty() and sources.all(func(r):return B.TYPES[B.type_of(r)].get("ambient_power","")=="light") and w.Climate.light(w)>=0.4:
		kinds.push_front("ECO_BUILD_SOLAR_PANEL")
	for kind in kinds:
		for id in nodes:
			var r:Dictionary=w.resources[id]
			if not w.DIRS.any(func(d):return power_site(w,w.pos(r.cell)+d,kind)):continue
			var step:=Brain.next_step(kind,1,bag,observed,E.RECIPES,E.GOODS,B.TYPES,offers,recipe_index(w))
			if step.kind=="ready":return {"kind":"place_power","item":kind,"anchor":id}
			if step.kind!="blocked":return step
	return {"kind":"blocked","item":item,"reason":"no_connected_expansion_site"}

static func plan(w,g:Dictionary,ids:Array)->Dictionary:
	if g.family!="human" or g.members.size()<2 or ids.is_empty():return {}
	var prior:Dictionary=g.get("human_work",{})
	var center:Vector2i=w.pos(w.animals[ids[0]].cell)
	if g.leader!="" and w.animals.has(g.leader):center=w.pos(w.animals[g.leader].cell)
	if not g.has("territory"):g.territory=w.xy(center)
	center=w.pos(g.territory)
	var observed:=facilities(w,center)
	var B=w.Entities.Buildings
	var provided:Dictionary={}
	for entry in observed.values():
		var r:Dictionary=w.resources.get(entry.uid,{})
		if B.live(w,r):provided.merge(B.capabilities(r),true)
	for pair in [["ECO_BUILD_TENT","sleep"],["ECO_BUILD_CHEST","storage_items"],["ECO_BUILD_BARREL","water_storage"],["ECO_BUILD_BENCH","craft"],["ECO_BUILD_FIRE","cook"]]:
		if provided.has(pair[1]) and not observed.has(pair[0]):observed[pair[0]]={"equivalent":true}
	if not prior.is_empty() and not observed.has(prior.goal):
		var old:Dictionary=w.animals.get(prior.worker,{})
		if w.get_meta("direct_control_uid","")==prior.worker:
			# Manual takeover cancels autonomous unfinished labor, not the
			# settlement's objective or its workers' material inventories.
			g.erase("human_work")
		else:
			if not old.is_empty() and not old.human_job.is_empty() and prior.worker not in ids:return {}
			if not old.is_empty() and old.alive and old.hp>0 and int(prior.get("progress",0))>0 and prior.worker not in ids:return {}
			if prior.worker in ids and not old.is_empty() and (not old.human_job.is_empty() or int(prior.get("progress",0))>0 or w.minute-int(prior.minute)<60):return prior
	var goal:=""
	var priority:String=g.get("public_priority","")
	var options:Array=PUBLIC.duplicate()
	if priority in options:options.erase(priority);options.push_front(priority)
	for item in options:
		if g.members.size()>=int(GROWTH.get(item,2)) and not observed.has(item):goal=item;break
	if goal=="":
		g.erase("human_work");return {}
	var selected:="";var best:=-INF
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not eligible(w,a) or not a.human_job.is_empty() or w.distance(center,w.pos(a.cell))>12:continue
		var bag:=inventory(w,a)
		var score:float=float(a.energy)*0.10+float(a.human_mind.traits.industry)*10.0
		if bag.get(goal,0)>0:score+=1000.0
		else:
			# Prefer existing material investment over repeated reassignment.
			for recipe in E.RECIPES.values():
				if recipe.out!=goal:continue
				for item in recipe["in"]:score+=minf(float(bag.get(item,0)),float(recipe["in"][item]))*4.0
				break
		if score>best or score==best and uid<selected:selected=uid;best=score
	if selected=="":return {}
	var row:Dictionary={"goal":goal,"worker":selected,"minute":w.minute}
	g.human_work=row
	w.event("human_settlement_project",selected,{"tribe":g.id,"goal":goal,"members":g.members.size()})
	return row
static func transfer(w,g:Dictionary,donor:Dictionary,worker:Dictionary,item:String,amount:int)->bool:
	if amount<=0 or donor.uid==worker.uid or not g.members.has(donor.uid) or not g.members.has(worker.uid) or not eligible(w,donor) or not eligible(w,worker):return false
	if not (w.Tribes.bond(donor,worker,w.minute) and w.Tribes.bond(worker,donor,w.minute) or w.Tribes.Diplomacy.negotiated(donor,worker,w.minute)):return false
	if w.distance(w.pos(donor.cell),w.pos(worker.cell))>1 or not donor.human_job.is_empty() or not worker.human_job.is_empty():return false
	if item not in MATERIALS:return false
	var a=w.Trainer.bag(w,owner(donor));var b=w.Trainer.bag(w,owner(worker))
	if a==null or b==null:return false
	var reserve:=material_reserve(item)
	var n:=mini(amount,mini(a.quantity(item)-reserve,b.capacity(item)-b.quantity(item)))
	if n<=0 or not a.remove(item,n) or not b.add(item,n):return false
	if not S.spend(donor,0.5) or not S.spend(worker,0.5):return false
	w.trainers[owner(donor)].bag=a.snapshot();w.trainers[owner(worker)].bag=b.snapshot()
	w.event("human_settlement_supply",donor.uid,{"tribe":g.id,"worker":worker.uid,"item":item,"amount":n})
	Brain.remember(donor.human_mind,"settlement_supply:"+item,true,str(w.get_meta("region_id","local")),w.minute)
	return true
static func material_reserve(item:String)->int:return 2 if item in ["ECO_WOOD","ECO_STONE","ECO_FIBER"] else 1
# Career supplies use the very same finite sale/receipt transaction.
# Their reserve differs from industrial inputs; don't sell a trainer's
# last recovery item or last usable ball.
const CAREER_SUPPLIES=["ECO_DRESSING","POKEBALL","GREATBALL","ULTRABALL","ANTIDOTE","REVIVE","MAXREVIVE","POTION","SUPERPOTION","HYPERPOTION","MAXPOTION","FULLRESTORE","FULLHEAL","ETHER","ELIXIR","MAXETHER","MAXELIXIR","ECO_CANTEEN","ECO_CANTEEN_FULL"]
static func commercial_reserve(a:Dictionary,item:String)->int:
	# A shop's first finished ball is sale inventory; a trainer's last
	# ball remains protected. Pending player orders retain their reservation.
	var shop:bool=a.human_mind.get("occupation",{}).get("role","")=="merchant"
	var ball:bool=item in ["POKEBALL","GREATBALL","ULTRABALL"]
	return sale_reserve(a,item,0 if shop and ball else 2 if item in CAREER_SUPPLIES and not ball else material_reserve(item))
static func commercial_offer(w,a:Dictionary,stock:Dictionary,item:String)->int:
	return maxi(0,int(stock.get(item,0))-commercial_reserve(a,item)) if w.Trainer.trade_price(w,item,true)>0 else 0
# A pending customer order is still held in the seller's canonical bag.
# Autonomous consumers/suppliers cannot offer the promised quantity.
static func committed_stock(a:Dictionary,item:String)->int:
	var order:Dictionary=a.human_mind.get("procurement",{})
	return int(order.get("quantity",0)) if order.get("item","")==item else 0
static func sale_reserve(a:Dictionary,item:String,base:int)->int:
	return maxi(base,committed_stock(a,item))
static func offers(w,g:Dictionary,worker:Dictionary,ids:Array)->Dictionary:
	var result:Dictionary={}
	if not worker.human_job.is_empty():return result
	for uid in ids:
		if uid==worker.uid:continue
		var a:Dictionary=w.animals[uid]
		if not eligible(w,a) or not a.human_job.is_empty() or not (w.Tribes.bond(a,worker,w.minute) and w.Tribes.bond(worker,a,w.minute) or w.Tribes.Diplomacy.negotiated(a,worker,w.minute)) or w.distance(w.pos(a.cell),w.pos(worker.cell))>1:continue
		var bag:=inventory(w,a)
		for item in MATERIALS:
			var n:=maxi(0,int(bag.get(item,0))-sale_reserve(a,item,material_reserve(item)))
			if n>0:result[item]=int(result.get(item,0))+n
	return result
static func donate(w,g:Dictionary,worker:Dictionary,ids:Array,step:Dictionary)->String:
	if step.kind not in ["collect","share"]:return ""
	var item:String=step.item
	for uid in ids:
		if uid==worker.uid:continue
		var a:Dictionary=w.animals[uid]
		if transfer(w,g,a,worker,item,mini(8,int(step.get("quantity",1)))):return uid
	return ""
static func clear_progress(job:Dictionary)->void:
	for k in ["progress","recipe","cell","duration","station","heat_until"]:job.erase(k)
# One paid recipe transaction for personal and settlement labor. A
# caller supplies only its already granted minutes. No output until the
# recipe, physical station, current inputs and heat all validate.
static func advance_paid_craft(w,a:Dictionary,job:Dictionary,recipe:String,site:Dictionary,budget:int,tribe:String="")->int:
	if budget<=0 or not E.RECIPES.has(recipe):return 0
	var B=w.Entities.Buildings;var here:Vector2i=w.pos(a.cell);var who:=owner(a)
	var r:Dictionary=E.RECIPES[recipe];var station:String=str(site.get("id",""))
	var hot:bool=r.get("station","")=="ECO_BUILD_FIRE" or r.get("hot",false)
	if job.has("progress") and (job.recipe!=recipe or job.cell!=a.cell or job.get("station","")!=station or (hot and int(job.get("heat_until",0))!=int(site.get("building",{}).get("fuel_until",0)))):clear_progress(job)
	if (r.has("station") and (site.is_empty() or B.station_busy(w,a,station))) or E.can_work(w,a.human_equipment,a,recipe,false,who,here,station)!="" or (hot and not B.lit(w,site)):
		clear_progress(job);return 0
	var duration:int=int(job.get("duration",w.HumanNPC.craft_duration(w,a,recipe)))
	var progress:int=int(job.get("progress",0));var remaining:=duration-progress
	if remaining<=0 or (hot and int(site.building.fuel_until)<=w.minute+remaining):
		clear_progress(job);return 0
	var spend:=mini(budget,remaining)
	progress+=spend
	var complete:=false
	if progress>=duration:
		complete=E.complete(w,a.human_equipment,a,recipe,false,who,here,station).ok
		clear_progress(job)
		w.HumanNPC.receipt(w,a,"craft:"+recipe,complete)
	else:
		job.progress=progress;job.duration=duration;job.recipe=recipe;job.cell=a.cell.duplicate()
		if station!="":job.station=station
		if hot:job.heat_until=site.building.fuel_until
	w.event("remote_human_labor",a.uid,{"tribe":tribe,"recipe":recipe,"minutes":spend,"progress":progress,"duration":duration,"complete":complete})
	return spend
static func resume_native(w,a:Dictionary,job:Dictionary)->bool:
	if not job.has("progress") or not a.human_job.is_empty():return false
	var here:Vector2i=w.pos(a.cell);var who:=owner(a);var B=w.Entities.Buildings
	var recipe:String=job.recipe;var r:Dictionary=E.RECIPES.get(recipe,{})
	var remaining:int=int(job.duration)-int(job.progress)
	var ok:bool=remaining>0 and job.cell==a.cell and E.can_work(w,a.human_equipment,a,recipe,false,who,here,str(job.get("station","")))==""
	if ok and r.has("station"):
		var site:Dictionary=w.resources.get(job.get("station",""),{})
		ok=not site.is_empty() and B.near(w,site,here) and not B.station_busy(w,a,site.id)
		if ok and job.has("heat_until"):ok=B.lit(w,site) and site.building.fuel_until==job.heat_until and int(job.heat_until)>w.minute+remaining
	if ok:
		var j:Dictionary={"recipe":recipe,"cell":a.cell.duplicate(),"started":w.minute,"due":w.minute+remaining}
		for k in ["station","heat_until"]:
			if job.has(k):j[k]=job[k]
		a.human_job=j;a.activity="observe"
		w.event("human_settlement_resume",a.uid,{"recipe":recipe,"prior_minutes":job.progress,"remaining":remaining})
	clear_progress(job)
	return ok
static func carried_supply(w,a:Dictionary,minutes:int)->int:
	if minutes<5 or a.get("species_id","")!="HUMAN" or a.hp<=0 or not a.alive:return 0
	var paid:=0
	while minutes-paid>=5:
		var bag:=inventory(w,a)
		if bag.is_empty():break
		var need:=Brain.need_goal(a)
		if need=="":break
		var item:=Brain.bag_food(w,bag,E.GOODS,need=="water",a)
		if not consumable_ready(w,a,item) or not need_gain(w,a,item,need=="water"):break
		if not w.HumanNPC.consume(w,a,item):break
		paid+=5
		w.event("remote_human_reserve",a.uid,{"item":item,"minutes":5})
	return paid
static func integer(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v)) and v==floor(v)
static func valid_work(g:Dictionary,now:int,bounds:Vector2i)->bool:
	if g.has("public_priority") and (g.family!="human" or g.leader=="" or g.public_priority not in PUBLIC):return false
	var j:Variant=g.get("human_work",{})
	if not j is Dictionary:return false
	if j.is_empty():return true
	if g.family!="human" or j.get("goal") not in PUBLIC or not j.get("worker") is String or not g.members.has(j.worker) or not integer(j.get("minute")) or j.minute<g.created or j.minute>now:return false
	if not integer(j.get("last",j.minute)) or int(j.get("last",j.minute))<int(j.minute) or int(j.get("last",j.minute))>now:return false
	if not j.has("progress"):return not j.has("recipe") and not j.has("duration") and not j.has("cell") and not j.has("station") and not j.has("heat_until")
	return valid_progress(j,bounds)
static func valid_progress(j:Dictionary,bounds:Vector2i)->bool:
	if not E.RECIPES.has(j.get("recipe")) or not integer(j.get("progress")) or not integer(j.get("duration")) or j.progress<=0 or j.progress>=j.duration or j.duration<5 or j.duration>int(E.RECIPES[j.recipe].minutes):return false
	var p:Variant=j.get("cell")
	if not p is Array or p.size()!=2 or not integer(p[0]) or not integer(p[1]) or p[0]<0 or p[1]<0 or p[0]>=bounds.x or p[1]>=bounds.y:return false
	if j.has("station") and not j.station is String:return false
	if j.has("heat_until") and (not integer(j.heat_until) or j.heat_until<0):return false
	var r:Dictionary=E.RECIPES[j.recipe]
	if r.has("station")!=j.has("station") or (r.get("station","")=="ECO_BUILD_FIRE" or r.get("hot",false))!=j.has("heat_until"):return false
	return true

# Buy only a construction input that the current job actually needs.
# The seller must have spare stock and receive useful scarce material.
static func market(w,a:Dictionary,item:String,candidates:Array=[])->String:
	if item not in MATERIALS or not eligible(w,a) or not a.human_job.is_empty():return ""
	var own:String=w.Tribes.group_of(w,a.uid)
	if own=="":return ""
	var here:Vector2i=w.pos(a.cell)
	var ids:Array=candidates
	if ids.is_empty():
		ids=[]
		for g in w.tribes.values():
			if g.family!="human" or g.id==own or not g.has("territory") or w.distance(here,w.pos(g.territory))>18:continue
			ids.append_array(g.members.keys())
		# The existing trainer registry is sparse. Only a present merchant
		# with an actual arrival memory can supply a local group without membership.
		for who in w.trainers:
			if not who.begins_with("trainer:human:"):continue
			var uid:String=who.trim_prefix("trainer:human:")
			var person:Dictionary=w.animals.get(uid,{})
			if person.is_empty() or uid in ids or w.distance(here,w.pos(person.cell))>3:continue
			if person.human_mind.memories.any(func(m):return m.task=="market_arrival" and m.region==str(w.get_meta("region_id",""))):ids.append(uid)
	ids.sort()
	for uid in ids:
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty() or uid==a.uid or b.get("player_avatar",false) or w.minute<int(b.human_due) or w.distance(here,w.pos(b.cell))>3 or not eligible(w,b) or not b.human_job.is_empty():continue
		var rival:String=w.Tribes.group_of(w,uid)
		if rival==own or (rival=="" and not b.human_mind.memories.any(func(m):return m.task=="market_arrival" and m.region==str(w.get_meta("region_id","")))) or not w.Tribes.Diplomacy.available(w,a,b) or not w.Tribes.Traits.willing(b,a,"social"):continue
		var supplier:=inventory(w,b)
		var nmax:=mini(4,int(supplier.get(item,0))-sale_reserve(b,item,material_reserve(item)))
		if nmax<=0:continue
		if exchange_stock(w,a,b,item,nmax):
			return uid
	return ""


# Shared bounded price/stock exchange for construction and basic survival.
# No new wallet, inventory, or money creation: Trainer owns the transaction.
static func exchange_stock(w,a:Dictionary,b:Dictionary,item:String,nmax:int)->bool:
	var buyer:=inventory(w,a);var supplier:=inventory(w,b)
	nmax=mini(nmax,int(supplier.get(item,0))-committed_stock(b,item))
	if nmax<=0:return false
	var options:Array=[""]
	var trade_inputs:Dictionary={}
	for recipe in recipe_index(w).get(item,[]):
		for ingredient in E.RECIPES[recipe]["in"]:trade_inputs[ingredient]=true
	# A merchant may accept raw metal or fuel for a real refined input.
	if trade_inputs.has("ECO_REFINED_METAL"):
		trade_inputs.ECO_RAW_METAL=true;trade_inputs.ECO_CHARCOAL=true
	for offer in MATERIALS:
		if offer==item or int(buyer.get(offer,0))<=sale_reserve(a,offer,material_reserve(offer)):continue
		# Real merchant inventory is reusable working capital. Do not refuse
		# payment merely because the shop already owns a few units.
		var shop:bool=b.human_mind.get("occupation",{}).get("role","")=="merchant"
		if shop or int(supplier.get(offer,0))<material_reserve(offer)+2 or trade_inputs.has(offer) and int(supplier.get(offer,0))<16:options.append(offer)
	var ask:int=w.Trainer.trade_price(w,item,true)
	if ask<=0 or a.energy<0.5 or b.energy<0.5:return false
	var cash:int=w.Trainer.money(w,owner(a));var funds:int=w.Trainer.money(w,owner(b))
	for n in range(nmax,0,-1):
		for offer in options:
			var bid:int=w.Trainer.trade_price(w,offer,false)
			if offer!="" and bid<=0:continue
			var max_offer:int=0 if offer=="" else mini(w.Trainer.Bag.STACK_LIMIT-int(supplier.get(offer,0)),int(buyer.get(offer,0))-sale_reserve(a,offer,material_reserve(offer)))
			# Only amounts within the two existing wallets are possible.
			# Solve the same price inequality instead of scanning every unit.
			var start:int=0 if offer=="" else maxi(1,ceili(float(n*ask-cash)/bid))
			var stop:int=0 if offer=="" else mini(max_offer,floori(float(n*ask+funds)/bid))
			for m in range(start,stop+1):
				var net:int=n*ask-m*bid
				if net>cash or -net>funds:continue
				if not w.Trainer.trade_between(w,a,b,item,n,offer,m).ok:continue
				S.spend(a,0.5);S.spend(b,0.5)
				b.human_due=maxi(int(b.human_due),w.minute+5)
				for pair in [[a,b],[b,a]]:
					if w.minute-int(pair[0].relationships.get(pair[1].uid,{}).get("last_contact",-60))>=60:w.Relations.contact(pair[0],pair[1].uid,0,w.minute,true)
				var own:String=w.Tribes.group_of(w,a.uid);var rival:String=w.Tribes.group_of(w,b.uid)
				w.event("settlement_trade",a.uid,{"tribe":own,"other":rival if rival!="" else owner(b),"item":item,"amount":n,"offer":offer,"offered":m,"cell":a.cell.duplicate()})
				return true
	return false

# Merchant restocking and production-input purchases share the same
# two-party exchange. Demand is bounded by real stock and original recipes.
static func counter_open(w,b:Dictionary,requested:String)->bool:
	if eligible(w,b):return true
	return requested in CAREER_SUPPLIES and b.human_mind.get("occupation",{}).get("role","")=="merchant" and w.HumanNPC.available(w,b) and not Brain.Human.child(b) and Brain.need_goal(b)=="" and b.energy>=2.0 and b.activity!="sleep" and not b.has("region_journey")

static func commercial_exchange(w,a:Dictionary,budgets:Variant=null,requested:String="",quantity:int=1)->Dictionary:
	if not eligible(w,a) or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return {}
	var region:String=str(w.get_meta("region_id","local"))
	var job:Dictionary=a.human_mind.get("occupation",{})
	var merchant:bool=job.get("role","")=="merchant" and job.get("region","")==region
	var buyer:=inventory(w,a)
	if w.Trainer.money(w,owner(a))<=0 and not MATERIALS.any(func(id):return int(buyer.get(id,0))>material_reserve(id)):return {}
	# Resolve actual nearby sellers BEFORE running recursive production
	# dependencies. No planning work for isolated or unfunded citizens.
	var here:Vector2i=w.pos(a.cell)
	var sellers:Array=[]
	for who in w.trainers:
		if not who.begins_with("trainer:human:"):continue
		var uid:String=who.trim_prefix("trainer:human:")
		if uid==a.uid or budgets!=null and int(budgets.get(uid,0))<5:continue
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty() or w.distance(here,w.pos(b.cell))>3 or not counter_open(w,b,requested) or not b.human_job.is_empty() or not w.Tribes.Diplomacy.available(w,a,b):continue
		if not merchant and (b.human_mind.get("occupation",{}).get("role","")!="merchant" or b.human_mind.occupation.get("region","")!=region):continue
		var stock:=inventory(w,b)
		if requested!="":
			if commercial_offer(w,b,stock,requested)<=0:continue
		elif not MATERIALS.any(func(item):return int(stock.get(item,0))>material_reserve(item)):continue
		sellers.append({"actor":b,"stock":stock})
	if sellers.is_empty():return {}
	sellers.sort_custom(func(x,y):return x.actor.uid<y.actor.uid)
	var wants:Dictionary={}
	if requested!="":
		if requested not in MATERIALS and requested not in CAREER_SUPPLIES and not w.Entities.Berries.apricorn(requested) or quantity<=0:return {}
		wants[requested]=mini(4,quantity)
	elif merchant:
		for item in ["ECO_WOOD","ECO_RAW_METAL","ECO_FIBER","ECO_CIRCUIT","ECO_MOTOR"]:
			if int(buyer.get(item,0))<4:wants[item]=4-int(buyer.get(item,0))
	else:
		var goal:String=a.human_mind.get("aim","")
		if goal=="":return {}
		# The dependency planner must see actual merchant surplus before
		# recursively reducing a finished component to raw resources.
		var stock_offers:Dictionary={}
		for entry in sellers:
			for item in entry.stock:
				if item not in MATERIALS or w.Trainer.trade_price(w,item,true)<=0:continue
				var n:int=int(entry.stock[item])-sale_reserve(entry.actor,item,material_reserve(item))
				if n>0:stock_offers[item]=int(stock_offers.get(item,0))+n
		var step:=next_step(w,a,goal,stock_offers,12)
		if step.kind not in ["collect","share"] or step.item not in MATERIALS:return {}
		wants[step.item]=mini(4,maxi(1,int(step.get("quantity",1))))
	if wants.is_empty():return {}
	for entry in sellers:
		var b:Dictionary=entry.actor;var stock:Dictionary=entry.stock
		for item in wants:
			var n:int=mini(int(wants[item]),commercial_offer(w,b,stock,item))
			if n<=0:continue
			if exchange_stock(w,a,b,item,n):
				w.event("commercial_supply",a.uid,{"seller":b.uid,"item":item,"amount_limit":n,"region":region})
				return {"seller":b.uid,"item":item}
	return {}

static func consumable_ready(w,a:Dictionary,item:String)->bool:
	if item=="":return false
	var bag=w.Trainer.bag(w,owner(a))
	if bag==null:return false
	var returned:String=E.GOODS.get(item,{}).get("returns","")
	return returned=="" or bag.quantity(returned)<bag.capacity(returned)

# Procurement must improve the urgent need after its actual labor cost.
# Tiny berries may still be eaten from one's own bag or bought manually.
static func need_gain(w,a:Dictionary,item:String,thirst:bool)->bool:
	var effects:Dictionary=E.GOODS.get(item,{}).get("use",{})
	var gain:float=float(effects.get("thirst" if thirst else "hunger",0.0))
	if effects.is_empty() and w.Entities.Berries.wild_food(item):
		var row:Dictionary=w.Entities.Berries.rows()[item]
		var profile:Dictionary=w.Profiles.get_profile(a)
		gain=float(row.hydration)/w.Profiles.Size.food_demand(a,profile) if thirst else w.Profiles.Size.food_satiation(a,1.0,float(row.nutrition),profile)
	return gain>0.0 if thirst else gain>0.5*w.Profiles.Size.EXERTION_HUNGER

static func buy_need(w,a:Dictionary,thirst:bool)->String:
	return str(need_exchange(w,a,thirst).get("item",""))

# Household support is a direct transfer of actual personal stock, not
# an imaginary shared family bag. Only established, co-resident bonds.
static func same_household(w,a:Dictionary,b:Dictionary)->bool:
	var x:Dictionary=a.human_mind.home;var y:Dictionary=b.human_mind.home
	var region:String=str(w.get_meta("region_id",""))
	return not x.is_empty() and not y.is_empty() and x.region==region and y.region==region and w.pos(x.cell)==w.pos(y.cell) and w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute)

static func household_supply(w,a:Dictionary,b:Dictionary,item:String)->bool:
	if not same_household(w,a,b) or not w.Tribes.Diplomacy.available(w,a,b) or not eligible(w,b) or a.energy<0.5:return false
	var from=w.Trainer.bag(w,owner(b));var to=w.Trainer.bag(w,owner(a))
	if from==null or to==null or from.quantity(item)<=sale_reserve(b,item,2) or not consumable_ready(w,a,item):return false
	if not from.transfer_to(to,item,1):return false
	w.trainers[owner(b)].bag=from.snapshot();w.trainers[owner(a)].bag=to.snapshot()
	S.spend(a,0.5);S.spend(b,0.5);b.human_due=w.minute+5
	w.event("household_supply",b.uid,{"recipient":a.uid,"item":item,"amount":1,"home":a.human_mind.home.cell.duplicate(),"region":a.human_mind.home.region})
	return true

# A healthy housemate can provision a neighbor before the emergency
# threshold. Both actual labor budgets and individual reserves remain.
static func household_provision(w,a:Dictionary,budgets:Variant=null)->Dictionary:
	if not eligible(w,a) or a.get("player_avatar",false) or not a.human_job.is_empty() or a.human_mind.home.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return {}
	var pantry:=inventory(w,a)
	for uid in a.relationships:
		if budgets!=null and int(budgets.get(uid,0))<5:continue
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty() or b.species_id!="HUMAN" or b.get("player_avatar",false) or w.minute<int(b.human_due) or not b.human_job.is_empty() or w.distance(w.pos(a.cell),w.pos(b.cell))>1 or not same_household(w,a,b) or not eligible(w,b):continue
		var other:=inventory(w,b)
		for thirst in [true,false]:
			var present:=0
			for id in other:
				if need_gain(w,b,id,thirst):present+=int(other[id])
			if present>=2:continue
			var surplus:Dictionary={}
			for id in pantry:
				if int(pantry[id])>sale_reserve(a,id,2) and need_gain(w,b,id,thirst):surplus[id]=int(pantry[id])-sale_reserve(a,id,2)
			var item:=Brain.bag_food(w,surplus,E.GOODS,thirst)
			if item=="" or not household_supply(w,b,a,item):continue
			b.human_due=w.minute+5
			w.event("household_provision",a.uid,{"recipient":b.uid,"item":item,"quantity":1})
			return {"recipient":b.uid,"item":item}
	return {}

static func need_exchange(w,a:Dictionary,thirst:bool,paid_sellers:Variant=null)->Dictionary:
	# Called only on the ordinary needs deadline, never a population tick.
	# A hungry person is allowed to buy; seller eligibility protects reserves.
	if a.get("player_avatar",false) or not w.HumanNPC.available(w,a) or not a.human_job.is_empty() or a.energy<0.5:return {}
	var own_bag:=inventory(w,a)
	var can_pay:bool=w.Trainer.money(w,owner(a))>0 or MATERIALS.any(func(id):return int(own_bag.get(id,0))>material_reserve(id))
	var here:Vector2i=w.pos(a.cell)
	var options:Array=[]
	for who in w.trainers:
		if not who.begins_with("trainer:human:"):continue
		var uid:String=who.trim_prefix("trainer:human:")
		if paid_sellers!=null and int(paid_sellers.get(uid,0))<5:continue
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty() or uid==a.uid or w.distance(here,w.pos(b.cell))>3 or w.minute<int(b.human_due) or not eligible(w,b) or not b.human_job.is_empty():continue
		if not w.Tribes.Diplomacy.available(w,a,b) or not w.Tribes.Traits.willing(b,a,"social"):continue
		var household:=same_household(w,a,b)
		if not can_pay and not household:continue
		var goods:=inventory(w,b)
		# Retain at least two of the same food; never sell the last meal.
		var surplus:Dictionary={}
		for id in goods:
			if int(goods[id])>sale_reserve(b,id,2) and w.Trainer.trade_price(w,id,true)>0:surplus[id]=int(goods[id])-sale_reserve(b,id,2)
		for attempt in range(3):
			var item:=Brain.bag_food(w,surplus,E.GOODS,thirst)
			if item=="":break
			surplus.erase(item)
			if not consumable_ready(w,a,item) or not need_gain(w,a,item,thirst):continue
			if thirst and float(E.GOODS.get(item,{}).get("use",{}).get("thirst",0))<=0 and not w.Entities.Berries.wild_food(item):continue
			options.append({"uid":uid,"item":item,"distance":w.distance(here,w.pos(b.cell)),"household":household})
	options.sort_custom(func(x,y):return x.household if x.household!=y.household else x.distance<y.distance if x.distance!=y.distance else x.uid<y.uid)
	for offer in options.slice(0,8):
		if offer.household and household_supply(w,a,w.animals[offer.uid],offer.item):return offer
		if can_pay and exchange_stock(w,a,w.animals[offer.uid],offer.item,1):return offer
	return {}
