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
static func time_available(w,a:Dictionary)->bool:
	var mind:Dictionary=a.human_mind
	return a.human_job.is_empty() and not mind.has("personal_work") and (w.minute>=int(a.human_due) or mind.get("idle_review",-1)==a.human_due)

static func commit_contact(w,a:Dictionary)->void:
	a.human_mind.erase("idle_review")
	a.human_due=w.minute+5

static func unassigned(a:Dictionary)->bool:
	var mind:Dictionary=a.human_mind
	return not mind.has("employment") and not mind.has("procurement") and not mind.has("personal_work")

static func project_ready(w,a:Dictionary)->bool:
	return w.minute>=int(a.human_due) and unassigned(a) and eligible(w,a) and not w.HumanNPC.provision_blocked(w,a)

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
	var observed:Dictionary=facilities_override if facilities_override is Dictionary else B.station_catalog(w,w.pos(a.cell),radius,false,a)
	var stock:=inventory(w,a)
	var bag:=free_stock(w,a,stock)
	var step:=Brain.next_step(goal,maxi(1,quantity),bag,observed,E.RECIPES,E.GOODS,B.TYPES,offers,recipe_index(w),unavailable,a,w)
	if step.kind=="blocked" and step.get("reason")=="inaccessible":
		var state:Dictionary=observed.get(step.item,{})
		if state.get("busy",false) and step.item in PUBLIC:
			var task:String="waiting:"+step.item
			var region:String=str(w.get_meta("region_id","local"))
			if not a.human_mind.memories.any(func(m):return m.task==task and m.region==region and int(m.minute)+60>w.minute):
				Brain.remember(a.human_mind,task,false,region,w.minute)
		elif int(state.get("fee",0))<0:
			var alternative:=observed.duplicate()
			alternative.erase(step.item)
			step=Brain.next_step(goal,maxi(1,quantity),bag,alternative,E.RECIPES,E.GOODS,B.TYPES,offers,recipe_index(w),unavailable,a,w)
	if step.kind!="craft" or not E.RECIPES[step.recipe].get("powered",false):return step
	var station:Dictionary=w.resources.get(step.get("uid",""),{})
	if station.is_empty() or B.power_active(w,station):return step
	return power_plan(w,a,station,observed,stock,offers)

static func power_sources(w)->Array:
	if not w.has_meta("human_power_sources"):
		var kinds:Array=[]
		var types:Dictionary=w.Entities.Buildings.TYPES
		for id in recipe_index(w):
			if types.get(id,{}).get("power","")=="source":kinds.append(id)
		w.set_meta("human_power_sources",kinds)
	return w.get_meta("human_power_sources")

static func power_site(w,p:Vector2i,item:String)->bool:
	var B=w.Entities.Buildings
	return B.safe_cell(w,p,item) and (B.TYPES.get(item,{}).get("ambient_power","")!="light" or (B.layer_at(w,p,0).is_empty() and B.daylight_factor(w,p)>=0.9))

static func power_plan(w,a:Dictionary,station:Dictionary,observed:Dictionary,bag:Dictionary,offers:Dictionary={})->Dictionary:
	var B=w.Entities.Buildings
	bag=free_stock(w,a,bag)
	var network:Dictionary=B.power_network(w,station)
	var sources:Array=[];var supply:=0;var demand:=0;var expiring:=0
	for id in network:
		var r:Dictionary=w.resources[id]
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		match B.power_role(r):
			"source":
				var output:int=B.source_output(w,r,w.minute,w.minute+60)
				supply+=output
				if spec.has("fuel_item") and int(r.building.fuel_until)<=w.minute+60:
					expiring+=output
					sources.append(r)
			"battery":supply+=int(r.building.charge)
			"load":
				if not B.power_requested(w,r):continue
				demand+=int(spec.demand)
	var item:String=B.type_of(station)
	var wait:={"kind":"power_wait","item":item,"uid":station.id}
	var covered:=supply-expiring>=demand
	if demand==0 or covered and expiring==0:return wait
	sources.sort_custom(func(x,y):return int(network[x.id])<int(network[y.id]) if network[x.id]!=network[y.id] else x.id<y.id)
	# Acquire the next real fuel batch before expiry. Do not extend a lit
	# generator for free; only its ordinary fuel action may do that.
	for r in sources:
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		if covered and not B.lit(w,r):continue
		if access_cost(w,a,r)!=0 or B.station_busy(w,a,r.id):continue
		if B.power_role(station)=="source" and r.id!=station.id:continue
		if int(bag.get(spec.fuel_item,0))>=int(spec.fuel):
			if not B.lit(w,r):return {"kind":"power_fuel","item":B.type_of(r),"uid":r.id}
			continue
		var reserve:=Brain.next_step(spec.fuel_item,int(spec.fuel),bag,observed,E.RECIPES,E.GOODS,B.TYPES,offers,recipe_index(w),{},a,w)
		if reserve.kind not in ["ready","blocked"]:return reserve
	if supply>=demand or B.power_role(station)=="source":return wait
	# Only insufficient existing generation can request another physical
	# source. Prefer reachable free edges anywhere on the same component.
	var nodes:Array=network.keys()
	var here:Vector2i=w.pos(a.cell)
	nodes.sort_custom(func(x,y):return w.distance(here,w.pos(w.resources[x].cell))<w.distance(here,w.pos(w.resources[y].cell)))
	var best:Dictionary={}
	var best_cost:=INF
	var sunlight:float=w.Climate.light(w)
	var index:=recipe_index(w)
	for kind in power_sources(w):
		var spec:Dictionary=B.TYPES[kind]
		var solar:bool=spec.get("ambient_power","")=="light"
		if solar and sunlight<0.4:continue
		var output:int=floori(float(spec.generate)*sunlight) if solar else int(spec.generate)
		if output<=0:continue
		var anchor:=""
		for id in nodes:
			var p:Vector2i=w.pos(w.resources[id].cell)
			if w.DIRS.any(func(d):return power_site(w,p+d,kind)):
				anchor=id;break
		if anchor=="":continue
		var step:=Brain.next_step(kind,1,bag,observed,E.RECIPES,E.GOODS,B.TYPES,offers,index,{},a,w)
		if step.kind=="blocked":continue
		var cost:=0.0
		if step.kind=="ready":
			step={"kind":"place_power","item":kind,"anchor":anchor}
		else:
			cost=INF
			for key in index[kind]:
				var recipe:Dictionary=E.RECIPES[key]
				cost=minf(cost,float(recipe.minutes)+5.0*Brain.shortage(recipe,bag))
			step.project=kind
		if spec.has("fuel_item"):cost+=5.0*maxi(0,int(spec.fuel)-int(bag.get(spec.fuel_item,0)))
		var site:Vector2i=w.pos(w.resources[anchor].cell)
		cost+=2.0*w.distance(here,site)
		if w.Defense.hazard_memory(w,a,site):cost+=60.0*float(a.human_mind.traits.caution)
		cost/=maxi(1,mini(output,demand-supply))
		if cost<best_cost:best_cost=cost;best=step
	if not best.is_empty():return best
	return {"kind":"blocked","item":item,"reason":"no_connected_expansion_site"}

# Only end goals accept substitute services. Keep the physical station
# catalog intact for recipes, fuel checks, access and real work.
const SERVICE_GOALS={"sleep":"ECO_BUILD_TENT","storage_items":"ECO_BUILD_CHEST","water_storage":"ECO_BUILD_BARREL","craft":"ECO_BUILD_BENCH","cook":"ECO_BUILD_FIRE","training":"ECO_BUILD_TRAINING_TARGET","incubator":"ECO_BUILD_INCUBATOR","heal":"ECO_BUILD_HEAL_MACHINE"}
static func project_supply(w,observed:Dictionary)->Dictionary:
	var supplied:=observed.duplicate()
	var B=w.Entities.Buildings
	var seen:Dictionary={}
	for entry in observed.values():
		if seen.has(entry.uid):continue
		seen[entry.uid]=true
		var r:Dictionary=w.resources.get(entry.uid,{})
		if not B.live(w,r):continue
		for service in B.capabilities(r):
			var item:String=SERVICE_GOALS.get(service,"")
			if item!="" and not supplied.has(item):supplied[item]=entry
	return supplied

# Expand an occupied service only after distinct local residents have
# actually waited. A spare matching unit ends the shortage immediately.
static func capacity_goal(w,ids:Array,observed:Dictionary)->String:
	var busy:Dictionary={}
	for kind in PUBLIC:
		var state:Dictionary=observed.get(kind,{})
		if state.get("busy",false) and not state.get("reachable",true):busy["waiting:"+kind]=0
	if busy.is_empty():return ""
	var region:String=str(w.get_meta("region_id","local"))
	for uid in ids:
		var seen:Dictionary={}
		for m in w.animals[uid].human_mind.memories:
			if not busy.has(m.task) or seen.has(m.task) or m.region!=region or w.minute-int(m.minute)>360:continue
			seen[m.task]=true
			busy[m.task]+=1
			var item:String=m.task.trim_prefix("waiting:")
			if int(busy[m.task])>int(observed[item].count):return item
	return ""

static func plan(w,g:Dictionary,ids:Array)->Dictionary:
	if g.family!="human" or g.members.size()<2 or ids.is_empty():return {}
	var prior:Dictionary=g.get("human_work",{})
	var center:Vector2i=w.pos(w.animals[ids[0]].cell)
	if g.leader!="" and w.animals.has(g.leader):center=w.pos(w.animals[g.leader].cell)
	if not g.has("territory"):g.territory=w.xy(center)
	center=w.pos(g.territory)
	var observed:=facilities(w,center)
	var supplied:=project_supply(w,observed)
	var expand:=capacity_goal(w,ids,observed)
	if expand!="":supplied.erase(expand)
	if not prior.is_empty() and not supplied.has(prior.goal):
		var old:Dictionary=w.animals.get(prior.worker,{})
		if w.get_meta("direct_control_uid","")==prior.worker:
			# Manual takeover cancels autonomous unfinished labor, not the
			# settlement's objective or its workers' material inventories.
			g.erase("human_work")
		else:
			if not old.is_empty() and not old.human_job.is_empty() and prior.worker not in ids:return {}
			if not old.is_empty() and old.alive and old.hp>0 and int(prior.get("progress",0))>0 and prior.worker not in ids:return {}
			if prior.worker in ids and not old.is_empty() and unassigned(old) and (not old.human_job.is_empty() or int(prior.get("progress",0))>0 or w.minute-int(prior.minute)<60):return prior
	var goal:=""
	var priority:String=g.get("public_priority",expand)
	var options:Array=PUBLIC.duplicate()
	if priority in options:options.erase(priority);options.push_front(priority)
	for item in options:
		if (item==expand or g.members.size()>=int(GROWTH.get(item,2))) and not supplied.has(item):goal=item;break
	if goal=="":
		g.erase("human_work");return {}
	var selected:="";var best:=-INF
	var recipes:Array=recipe_index(w).get(goal,[])
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not unassigned(a) or not eligible(w,a) or not a.human_job.is_empty() or w.distance(center,w.pos(a.cell))>12:continue
		var bag:=inventory(w,a)
		var score:float=float(a.energy)*0.10+float(a.human_mind.traits.industry)*10.0
		if bag.get(goal,0)>0:score+=1000.0
		else:
			# Prefer existing material investment over repeated reassignment.
			var best_fit:=0.0
			for id in recipes:
				var recipe:Dictionary=E.RECIPES[id]
				var missing:=Brain.shortage(recipe,bag)
				var fit:=1.0/(1.0+float(missing))
				if observed.has(recipe.get("station","")):fit+=0.25
				if fit>best_fit:best_fit=fit
			score+=12.0*best_fit
		if score>best or score==best and uid<selected:selected=uid;best=score
	if selected=="":return {}
	var row:Dictionary={"goal":goal,"worker":selected,"minute":w.minute,"shared_inputs":false}
	if prior.get("goal","")==goal:row.shared_inputs=prior.get("shared_inputs",true)
	g.human_work=row
	w.event("human_settlement_project",selected,{"tribe":g.id,"goal":goal,"members":g.members.size()})
	return row
# Consent, kinship and project membership remain caller responsibilities.
static func give_stock(w,donor:Dictionary,recipient:Dictionary,item:String,amount:int,reserve:int,exact:bool=false)->int:
	if donor.uid==recipient.uid or donor.energy<0.5 or recipient.energy<0.5:return 0
	var source=w.Trainer.bag(w,owner(donor))
	var target=w.Trainer.bag(w,owner(recipient))
	if source==null or target==null:return 0
	reserve=maxi(reserve,committed_stock(donor,item,w.minute))
	var n:=mini(amount,mini(source.quantity(item)-reserve,target.capacity(item)-target.quantity(item)))
	if n<=0 or (exact and n!=amount) or not source.transfer_to(target,item,n):return 0
	if not S.spend(donor,0.5) or not S.spend(recipient,0.5):return 0
	w.trainers[owner(donor)].bag=source.snapshot()
	w.trainers[owner(recipient)].bag=target.snapshot()
	return n

static func can_share(w,g:Dictionary,donor:Dictionary,worker:Dictionary)->bool:
	if donor.uid==worker.uid or not g.members.has(donor.uid) or not g.members.has(worker.uid):return false
	if w.distance(w.pos(donor.cell),w.pos(worker.cell))>1 or not donor.human_job.is_empty() or not worker.human_job.is_empty():return false
	if not eligible(w,donor) or not eligible(w,worker):return false
	return w.Tribes.bond(donor,worker,w.minute) and w.Tribes.bond(worker,donor,w.minute) or w.Tribes.Diplomacy.negotiated(donor,worker,w.minute)

static func transfer(w,g:Dictionary,donor:Dictionary,worker:Dictionary,item:String,amount:int)->bool:
	if amount<=0 or not can_share(w,g,donor,worker):return false
	if item not in MATERIALS:return false
	var n:=give_stock(w,donor,worker,item,amount,commercial_reserve(w,donor,item))
	if n<=0:return false
	var project:Dictionary=g.get("human_work",{})
	if project.get("worker","")==worker.uid:project.shared_inputs=true
	w.event("human_settlement_supply",donor.uid,{"tribe":g.id,"worker":worker.uid,"item":item,"amount":n})
	Brain.remember(donor.human_mind,"settlement_supply:"+item,true,str(w.get_meta("region_id","local")),w.minute)
	return true
static func material_reserve(item:String)->int:return 2 if item in ["ECO_WOOD","ECO_STONE","ECO_FIBER"] else 1
# Career supplies use the very same finite sale/receipt transaction.
# Their reserve differs from industrial inputs; don't sell a trainer's
# last recovery item or last usable ball.
const CAREER_SUPPLIES=["ECO_DRESSING","POKEBALL","GREATBALL","ULTRABALL","ANTIDOTE","REVIVE","MAXREVIVE","POTION","SUPERPOTION","HYPERPOTION","MAXPOTION","FULLRESTORE","FULLHEAL","ETHER","ELIXIR","MAXETHER","MAXELIXIR","ECO_CANTEEN","ECO_CANTEEN_FULL"]
static func commercial_reserve(w,a:Dictionary,item:String)->int:
	# A shop's first finished ball is sale inventory; a trainer's last
	# ball remains protected. Pending player orders retain their reservation.
	var ball:bool=item in ["POKEBALL","GREATBALL","ULTRABALL"]
	return sale_reserve(a,item,0 if ball and not w.HumanNPC.market_post(w,a).is_empty() else 2 if item in CAREER_SUPPLIES and not ball else material_reserve(item))
static func commercial_offer(w,a:Dictionary,stock:Dictionary,item:String)->int:
	return maxi(0,int(stock.get(item,0))-commercial_reserve(w,a,item)) if w.Trainer.trade_price(w,item,true)>0 else 0
# A pending customer order is still held in the seller's canonical bag.
# Autonomous consumers/suppliers cannot offer the promised quantity.
# Commission promises include the last minute of the three-hour window.
static func expires(order:Dictionary)->int:
	return int(order.minute)+181 if order.has("issuer") else -1

static func committed_stock(a:Dictionary,item:String,minute:int=-1,delivery_region:String="",include_work:bool=true)->int:
	var mind:Dictionary=a.get("human_mind",{})
	var order:Dictionary=mind.get("procurement",{})
	var held:=0
	if order.get("item","")==item and (delivery_region=="" or order.region!=delivery_region):
		held=int(order.quantity)
	var contract:Dictionary=mind.get("employment",{})
	if contract.get("input","")==item and (minute<0 or expires(contract)<0 or minute<expires(contract)):
		held+=material_reserve(item)+1
	if include_work:
		var job:Dictionary=a.get("human_job",{})
		if job.is_empty():job=mind.get("personal_work",{})
		if job.has("recipe"):held+=int(E.RECIPES[job.recipe]["in"].get(item,0))
	return held
# Only a planning view. Deduct commitments once, never mutate the bag.
static func free_stock(w,a:Dictionary,stock:Dictionary)->Dictionary:
	var mind:Dictionary=a.human_mind
	if not mind.has("procurement") and not mind.has("employment") and not mind.has("personal_work") and a.get("human_job",{}).is_empty():return stock
	var available:=stock.duplicate()
	for item in stock:
		available[item]=maxi(0,int(stock[item])-committed_stock(a,item,w.minute))
	return available

static func sale_reserve(a:Dictionary,item:String,base:int)->int:
	return maxi(base,committed_stock(a,item))
static func offers(w,g:Dictionary,worker:Dictionary,ids:Array)->Dictionary:
	var result:Dictionary={}
	if not worker.human_job.is_empty():return result
	for uid in ids:
		if uid==worker.uid:continue
		var a:Dictionary=w.animals[uid]
		if not can_share(w,g,a,worker):continue
		var bag:=inventory(w,a)
		for item in bag:
			if item not in MATERIALS:continue
			var n:=maxi(0,int(bag[item])-commercial_reserve(w,a,item))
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
# One paid right to use the station for the current job. The job already
# owns its station, elapsed work and cancellation; resumption never pays twice.
static func access_cost(w,a:Dictionary,site:Dictionary)->int:
	if site.is_empty() or a.is_empty() or a.get("player_avatar",false):return 0
	var title:String=site.building.get("builder","")
	if title==owner(a) or title in ["","trainer:public_works"]:return 0
	if not title.begins_with("trainer:human:"):return -1
	var host:Dictionary=w.Entities.Buildings.owner_body(w,title)
	if host.is_empty() or not host.alive or host.hp<=0:return -1
	if w.Tribes.bond(host,a,w.minute) and w.Tribes.bond(a,host,w.minute):return 0
	if not eligible(w,host) or not host.human_job.is_empty() or not w.Tribes.Traits.willing(host,a,"social"):return -1
	return 1 if w.distance(w.pos(site.cell),w.pos(host.cell))<=2 else -1

static func admit_work(w,a:Dictionary,site:Dictionary,recipe:Dictionary,minutes:int)->bool:
	var fee:=access_cost(w,a,site)
	if fee<=0:return fee==0
	var title:String=site.building.builder
	var host:Dictionary=w.Entities.Buildings.owner_body(w,title)
	if not w.Tribes.Diplomacy.available(w,a,host) or w.distance(w.pos(a.cell),w.pos(host.cell))>1 or a.energy<float(recipe.energy)+0.5:return false
	var stock:=inventory(w,a)
	var wanted:=inventory(w,host)
	var best:=""
	var cost:=INF
	for item in stock:
		if item not in MATERIALS and item not in Brain.WAGE_GOODS:continue
		var spare:int=int(stock[item])-int(recipe["in"].get(item,0))-commercial_reserve(w,a,item)
		if spare<1 or int(wanted.get(item,0))>=material_reserve(item)+2:continue
		var price:int=w.Trainer.trade_price(w,item,true)
		if price<=0:continue
		var value:float=float(price)*(1.0+int(wanted.get(item,0)))/spare
		if value<cost:cost=value;best=item
	if best=="" or give_stock(w,a,host,best,1,commercial_reserve(w,a,best)+int(recipe["in"].get(best,0)))!=1:return false
	if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(host.uid)
	w.event("human_station_rented",a.uid,{"owner":title,"station":site.id,"minutes":minutes,"item":best,"amount":1})
	return true

static func clear_progress(job:Dictionary)->void:
	for k in ["progress","recipe","cell","duration","station","heat_until"]:job.erase(k)
# One paid recipe transaction for personal and settlement labor. A
# caller supplies only its already granted minutes. No output until the
# recipe, physical station, current inputs and heat all validate.
static func advance_paid_craft(w,a:Dictionary,job:Dictionary,recipe:String,site:Dictionary,budget:int,tribe:String="")->int:
	if budget<=0 or not E.RECIPES.has(recipe):return 0
	var B=w.Entities.Buildings;var here:Vector2i=w.pos(a.cell);var who:=owner(a)
	var r:Dictionary=E.RECIPES[recipe];var station:String=str(site.get("id",""))
	var hot:=Brain.needs_heat(r)
	if job.has("progress") and (job.recipe!=recipe or job.cell!=a.cell or job.get("station","")!=station or (hot and int(job.get("heat_until",0))!=int(site.get("building",{}).get("fuel_until",0)))):
		clear_progress(job);return 0
	if (r.has("station") and (site.is_empty() or B.station_busy(w,a,station))) or E.can_work(w,a.human_equipment,a,recipe,false,who,here,station)!="" or (hot and not B.lit(w,site)):
		clear_progress(job);return 0
	var duration:int=job.duration if job.has("duration") else w.HumanNPC.craft_duration(w,a,recipe)
	var progress:int=int(job.get("progress",0));var remaining:=duration-progress
	if remaining<=0 or (hot and int(site.building.fuel_until)<=w.minute+remaining):
		clear_progress(job);return 0
	var spend:=mini(budget,remaining)
	var interval:Dictionary=w.get_meta("work_interval",{}) if station!="" else {}
	if not interval.is_empty():
		spend=mini(spend,int(interval.minutes)-int(interval.used.get(station,0)))
		if spend<=0:return 0
	if progress==0 and not admit_work(w,a,site,r,duration):return 0
	if not interval.is_empty():interval.used[station]=int(interval.used.get(station,0))+spend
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
static func resume_paid(w,a:Dictionary,job:Dictionary,budget:int,tribe:String="")->int:
	if not job.has("progress") or budget<5:return 0
	var site:Dictionary=w.resources.get(job.get("station",""),{})
	if job.cell!=a.cell or job.has("station") and site.is_empty():
		clear_progress(job)
		return 0
	return advance_paid_craft(w,a,job,job.recipe,site,budget,tribe)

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
		w.HumanNPC.start_job(w,a,j)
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
	if not j is Dictionary or not j.get("shared_inputs",true) is bool:return false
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
	if r.has("station")!=j.has("station") or Brain.needs_heat(r)!=j.has("heat_until"):return false
	return true

# Buy only a construction input that the current job actually needs.
# The seller must have spare stock and receive useful scarce material.
# Cache only proximity for one synchronous decision. Budgets, eligibility,
# stock and willingness are always read at the transaction itself.
# One decision batch, IDs only. The original trainer order breaks ties.
static func contact_moved(w,a:Dictionary,origin:Vector2i)->void:
	var scope:Dictionary=w.get_meta("human_contacts",{})
	var batch:Dictionary=scope.get("occupancy",{})
	var dest:Vector2i=w.pos(a.cell)
	if dest==origin:return
	scope.erase("cell")
	if not batch.has("people") or not batch.order.has(a.uid) or origin/4==dest/4:return
	var grid:Dictionary=batch.people
	grid[origin/4].erase(a.uid)
	w.Tribes.index_contact(grid,a.uid,dest,3)

static func contacts(w,here:Vector2i,reach:int=3)->Array:
	var scope:Dictionary=w.get_meta("human_contacts",{})
	if reach==3 and scope.get("cell")==here:return scope.ids
	var batch:Dictionary=scope.get("occupancy",{})
	if not batch.has("people"):
		batch.people={};batch.order={}
		for who in w.trainers:
			if not who.begins_with("trainer:human:"):continue
			var uid:String=who.trim_prefix("trainer:human:")
			var b:Dictionary=w.animals.get(uid,{})
			if b.is_empty():continue
			w.Tribes.index_contact(batch.people,uid,w.pos(b.cell),3)
			batch.order[uid]=batch.order.size()
	var ids:Array=[]
	for uid in w.Tribes.neighbors(batch.people,here,3,reach):
		if w.animals.has(uid) and w.distance(here,w.pos(w.animals[uid].cell))<=reach:ids.append(uid)
	ids.sort_custom(func(a,b):return batch.order[a]<batch.order[b])
	if reach==3:scope.cell=here;scope.ids=ids
	return ids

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
		for uid in contacts(w,here):
			if uid in ids:continue
			var person:Dictionary=w.animals[uid]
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


# Recipe reachability is independent of current stock. A visited set
# closes reversible recipes without counting the requested item as payment.
static func inputs_for(w,item:String)->Dictionary:
	if not w.has_meta("human_recipe_inputs"):w.set_meta("human_recipe_inputs",{})
	var cache:Dictionary=w.get_meta("human_recipe_inputs")
	if cache.has(item):return cache[item]
	var index:=recipe_index(w)
	var needs:Dictionary={}
	var pending:Array=[item]
	while not pending.is_empty():
		var output:String=pending.pop_back()
		for id in index.get(output,[]):
			for input in E.RECIPES[id]["in"]:
				if input==item or needs.has(input):continue
				needs[input]=true
				if index.has(input):pending.append(input)
	cache[item]=needs
	return needs

# Local scarcity affects terms in kind. Cash receipts retain the exact
# canonical wallet quote. The buyer and supplier must both have real stock.
static func barter(w,a:Dictionary,b:Dictionary,item:String,n:int,offer:String,m:int)->bool:
	if a.uid==b.uid or a.get("player_avatar",false) or b.get("player_avatar",false) or not w.Tribes.Diplomacy.available(w,a,b):return false
	var x=w.Trainer.bag(w,owner(a));var y=w.Trainer.bag(w,owner(b))
	if x==null or y==null or n<=0 or m<=0 or item==offer:return false
	if x.quantity(offer)-m<commercial_reserve(w,a,offer) or y.quantity(item)-n<commercial_reserve(w,b,item):return false
	if not x.exchange({offer:m},{item:n}) or not y.exchange({item:n},{offer:m}):return false
	w.trainers[owner(a)].bag=x.snapshot();w.trainers[owner(b)].bag=y.snapshot()
	return true

# Shared bounded price/stock exchange for construction and basic survival.
# No new wallet, inventory, or money creation: Trainer owns the transaction.
static func exchange_stock(w,a:Dictionary,b:Dictionary,item:String,nmax:int)->bool:
	var buyer:=inventory(w,a);var supplier:=inventory(w,b)
	nmax=mini(nmax,int(supplier.get(item,0))-committed_stock(b,item))
	if nmax<=0:return false
	var ask:int=w.Trainer.stock_price(w.Trainer.trade_price(w,item,true),int(supplier[item]),int(buyer.get(item,0)))
	if ask<=0 or a.energy<0.5 or b.energy<0.5 or w.biology_pending():return false
	var cash:int=w.Trainer.money(w,owner(a));var funds:int=w.Trainer.money(w,owner(b))
	# Bound net payment in both directions before invoking the ledger.
	var debit:=mini(cash,999999999-funds)
	var change:=mini(funds,999999999-cash)
	var shop:bool=not w.HumanNPC.market_post(w,b).is_empty()
	var options:Dictionary={"":[0,0]}
	var trade_inputs:Dictionary={}
	for offer in MATERIALS:
		if offer==item or not buyer.has(offer):continue
		var spare:int=int(buyer[offer])-sale_reserve(a,offer,material_reserve(offer))
		if spare<=0:continue
		var held:int=int(supplier.get(offer,0))
		if not shop and held>=material_reserve(offer)+2:
			if held>=16:continue
			if trade_inputs.is_empty():trade_inputs=inputs_for(w,item)
			if not trade_inputs.has(offer):continue
		var bid:int=w.Trainer.stock_price(w.Trainer.trade_price(w,offer,false),int(buyer[offer]),held)
		if bid>0 and held<w.Trainer.Bag.STACK_LIMIT:options[offer]=[bid,mini(spare,w.Trainer.Bag.STACK_LIMIT-held)]
	for n in range(nmax,0,-1):
		for offer in options:
			var m:=0
			var in_kind:=false
			if offer=="":
				if n*ask>debit:continue
			else:
				var bid:int=options[offer][0]
				var limit:int=options[offer][1]
				m=maxi(1,ceili(float(n*ask-debit)/bid))
				if m>limit or m*bid>n*ask+change:
					if item not in MATERIALS or n*ask<=cash:continue
					m=ceili(float(n*ask)/bid)
					if m>limit:continue
					in_kind=true
			if in_kind:
				if not barter(w,a,b,item,n,offer,m):continue
			elif not w.Trainer.trade_between(w,a,b,item,n,offer,m).ok:continue
			if in_kind:Brain.remember(b.human_mind,"sold:"+item,true,str(w.get_meta("region_id","local")),w.minute)
			S.spend(a,0.5);S.spend(b,0.5)
			commit_contact(w,b)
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
	return requested in CAREER_SUPPLIES and not w.HumanNPC.market_post(w,b).is_empty() and w.HumanNPC.available(w,b) and not Brain.Human.child(b) and Brain.need_goal(b)=="" and b.energy>=2.0 and b.activity!="sleep" and not b.has("region_journey")

static func restock(w,a:Dictionary,buyer:Dictionary,region:String,staples:bool=true,prices:Variant=null)->Dictionary:
	var wants:Dictionary={}
	# Prioritize real recent sales over speculative staples.
	for m in a.human_mind.memories:
		if not m.ok or m.region!=region or w.minute-int(m.minute)>1440 or not m.task.begins_with("sold:"):continue
		var sold:String=m.task.trim_prefix("sold:")
		if sold not in MATERIALS and sold not in CAREER_SUPPLIES:continue
		var deficit:int=commercial_reserve(w,a,sold)+1-int(buyer.get(sold,0))
		if deficit>0:
			wants[sold]=mini(4,deficit)
			if prices!=null:prices[sold]=int(m.get("price",0))
	if not staples:return wants
	for item in ["ECO_WOOD","ECO_RAW_METAL","ECO_FIBER","ECO_CIRCUIT","ECO_MOTOR"]:
		if int(buyer.get(item,0))<4:wants[item]=4-int(buyer.get(item,0))
	return wants

static func seller_available(w,a:Dictionary,b:Dictionary,budgets:Variant,distance:int)->bool:
	if b.is_empty() or b.uid==a.uid or not b.alive or b.hp<=0 or not time_available(w,b):return false
	if distance<=3:
		if budgets!=null and int(budgets.get(b.uid,0))<5 or not w.Tribes.Diplomacy.available(w,a,b):return false
	elif not w.Defense.human_visible(w,a,b):return false
	return not w.HumanNPC.market_post(w,b).is_empty() or w.Tribes.Traits.willing(b,a,"social")

# A visible order for a processed good also creates demand for its inputs.
static func processing_inputs(w,a:Dictionary,stock:Dictionary)->Dictionary:
	var index:=recipe_index(w)
	var wants:Dictionary={}
	for uid in contacts(w,w.pos(a.cell)):
		if uid==a.uid:continue
		var peer:Dictionary=w.animals.get(uid,{})
		var goal:String=peer.get("human_mind",{}).get("aim","")
		if not index.has(goal) or not w.Tribes.Diplomacy.available(w,a,peer):continue
		for id in index[goal]:
			var inputs:Dictionary=E.RECIPES[id]["in"]
			for recipe in w.HumanNPC.PROCESSING:
				var r:Dictionary=E.RECIPES[recipe]
				if not inputs.has(r.out):continue
				var units:int=int(inputs[r.out])-int(stock.get(r.out,0))-int(inventory(w,peer).get(r.out,0))
				if units<=0:continue
				var batches:=ceili(float(units)/maxi(1,r.quantity))
				var value:int=w.Trainer.trade_price(w,r.out,true)*int(r.quantity)
				for item in r["in"]:value-=int(r["in"][item])*w.Trainer.trade_price(w,item,true)
				if value<=0:continue
				for item in r["in"]:
					if item not in MATERIALS:continue
					var missing:=int(r["in"][item])*batches+sale_reserve(a,item,material_reserve(item))-int(stock.get(item,0))
					if missing>0:wants[item]=mini(4,maxi(missing,wants.get(item,0)))
	return wants

static func commercial_exchange(w,a:Dictionary,budgets:Variant=null,requested:String="",quantity:int=1,seller:String="")->Dictionary:
	if not eligible(w,a) or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return {}
	var region:String=str(w.get_meta("region_id","local"))
	var merchant:bool=not w.HumanNPC.market_post(w,a).is_empty()
	var goal:String=a.human_mind.get("aim","")
	if requested!="" and (quantity<=0 or requested not in MATERIALS and requested not in CAREER_SUPPLIES and not w.Entities.Berries.apricorn(requested)):return {}
	var buyer:=inventory(w,a)
	if w.Trainer.money(w,owner(a))<=0 and not MATERIALS.any(func(id):return int(buyer.get(id,0))>material_reserve(id)):return {}
	var wants:Dictionary={}
	var prices:Dictionary={}
	if requested!="":
		wants[requested]=mini(4,quantity)
	elif goal=="" or merchant and goal not in MATERIALS and goal not in CAREER_SUPPLIES:
		wants=restock(w,a,buyer,region,false,prices)
		if wants.is_empty():wants=processing_inputs(w,a,buyer)
		if wants.is_empty() and merchant:wants=restock(w,a,buyer,region,true,prices)
		if wants.is_empty():return {}
	elif goal in CAREER_SUPPLIES:
		if buyer.get(goal,0)>0:return {}
		wants[goal]=1
	# Resolve actual nearby sellers BEFORE running recursive production
	# dependencies. No planning work for isolated or unfunded citizens.
	var here:Vector2i=w.pos(a.cell)
	var sellers:Array=[]
	for uid in ([seller] if seller!="" else contacts(w,here)):
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty() or w.distance(here,w.pos(b.cell))>3 or not seller_available(w,a,b,budgets,3) or not counter_open(w,b,requested):continue
		var stock:=inventory(w,b)
		if requested!="":
			if commercial_offer(w,b,stock,requested)<=0:continue
		elif not stock.keys().any(func(item):return (item in MATERIALS or wants.has(item)) and int(stock[item])>commercial_reserve(w,b,item)):continue
		sellers.append({"actor":b,"stock":stock})
	if sellers.is_empty():return {}
	if wants.is_empty():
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
	for item in wants:
		var base:int=w.Trainer.trade_price(w,item,true)
		if base<=0:continue
		var offers:Array=[]
		for entry in sellers:
			var b:Dictionary=entry.actor
			var held:int=int(entry.stock.get(item,0))
			var n:=mini(int(wants[item]),held-commercial_reserve(w,b,item))
			if n<=0:continue
			var ask:int=w.Trainer.stock_price(base,held,int(buyer.get(item,0)))
			# Replenish for resale only below the last witnessed unit price.
			if prices.has(item) and ask>=int(prices[item]):continue
			var distance:int=w.distance(here,w.pos(b.cell))
			var score:float=float(ask)/base+0.02*distance-0.03*n
			if w.Tribes.bond(a,b,w.minute):score-=0.05*float(a.human_mind.traits.sociability)
			offers.append({"actor":b,"count":n,"score":score})
		offers.sort_custom(func(x,y):return x.score<y.score if x.score!=y.score else x.actor.uid<y.actor.uid)
		for offer in offers:
			if exchange_stock(w,a,offer.actor,item,offer.count):
				w.event("commercial_supply",a.uid,{"seller":offer.actor.uid,"item":item,"amount_limit":offer.count,"region":region})
				return {"seller":offer.actor.uid,"item":item}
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
	if not consumable_ready(w,a,item) or give_stock(w,b,a,item,1,sale_reserve(b,item,2))!=1:return false
	commit_contact(w,b)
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
		if b.is_empty() or b.species_id!="HUMAN" or b.get("player_avatar",false) or not time_available(w,b) or w.distance(w.pos(a.cell),w.pos(b.cell))>1 or not same_household(w,a,b) or not eligible(w,b):continue
		var other:=inventory(w,b)
		for thirst in [true,false]:
			var present:=0
			for id in other:
				if need_gain(w,b,id,thirst):present+=int(other[id])
			if present>=2:continue
			var surplus:Dictionary={}
			for id in pantry:
				if int(pantry[id])>sale_reserve(a,id,2) and need_gain(w,b,id,thirst):surplus[id]=int(pantry[id])-sale_reserve(a,id,2)
			var item:=Brain.bag_food(w,surplus,E.GOODS,thirst,b)
			if item=="" or not household_supply(w,b,a,item):continue
			commit_contact(w,b)
			w.event("household_provision",a.uid,{"recipient":b.uid,"item":item,"quantity":1})
			return {"recipient":b.uid,"item":item}
	return {}

static func need_exchange(w,a:Dictionary,thirst:bool,paid_sellers:Variant=null)->Dictionary:
	# Called only on the ordinary needs deadline, never a population tick.
	# A hungry person is allowed to buy; seller eligibility protects reserves.
	if a.get("player_avatar",false) or not w.HumanNPC.available(w,a) or not a.human_job.is_empty() or a.energy<0.5:return {}
	var own_bag:=inventory(w,a)
	var cash:int=w.Trainer.money(w,owner(a))
	var can_pay:bool=cash>0 or MATERIALS.any(func(id):return int(own_bag.get(id,0))>material_reserve(id))
	var here:Vector2i=w.pos(a.cell)
	var options:Array=[]
	for uid in contacts(w,here):
		if paid_sellers!=null and int(paid_sellers.get(uid,0))<5:continue
		var b:Dictionary=w.animals.get(uid,{})
		if b.is_empty() or uid==a.uid or not eligible(w,b) or not time_available(w,b):continue
		if not w.Tribes.Diplomacy.available(w,a,b) or not w.Tribes.Traits.willing(b,a,"social"):continue
		var household:=same_household(w,a,b)
		if not can_pay and not household:continue
		var goods:=inventory(w,b)
		# Retain at least two of the same food; never sell the last meal.
		var surplus:Dictionary={}
		for id in goods:
			if int(goods[id])>sale_reserve(b,id,2) and w.Trainer.trade_price(w,id,true)>0:surplus[id]=int(goods[id])-sale_reserve(b,id,2)
		for attempt in range(3):
			var item:=Brain.bag_food(w,surplus,E.GOODS,thirst,a)
			if item=="":break
			surplus.erase(item)
			if not consumable_ready(w,a,item) or not need_gain(w,a,item,thirst):continue
			if thirst and float(E.GOODS.get(item,{}).get("use",{}).get("thirst",0))<=0 and not w.Entities.Berries.wild_food(item):continue
			var base:int=w.Trainer.trade_price(w,item,true)
			var ask:int=w.Trainer.stock_price(base,int(goods[item]),int(own_bag.get(item,0)))
			var cost:float=float(ask)/maxi(1,cash)+0.05*w.distance(here,w.pos(b.cell))
			if w.Tribes.bond(a,b,w.minute):cost-=0.1*float(a.human_mind.traits.sociability)
			options.append({"uid":uid,"item":item,"cost":cost,"household":household})
	options.sort_custom(func(x,y):return x.household if x.household!=y.household else x.cost<y.cost if x.cost!=y.cost else str(x.uid)<str(y.uid))
	for offer in options.slice(0,8):
		if offer.household and household_supply(w,a,w.animals[offer.uid],offer.item):return offer
		if can_pay and exchange_stock(w,a,w.animals[offer.uid],offer.item,1):return offer
	return {}
