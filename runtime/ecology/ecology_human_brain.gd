extends RefCounted
## Actor-independent production decisions. No scene, player id, inventory mutation
## or per-frame simulation here. Executor supplies observed state and receipts.
const VERSION=1
const WAGE_GOODS=["ECO_DRIED_FRUIT","ECO_COOKED_FRUIT","ECO_FRUIT_DRINK"]
const FoodSearch=preload("res://runtime/ecology/ecology_food_search.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Human=preload("res://runtime/ecology/ecology_human_species.gd")
const TRAITS=["caution","industry","curiosity","ambition","sociability"]
const MAX_DEPTH=16
const MAX_NODES=128
static func fresh(uid:String="trainer:player")->Dictionary:
	var traits:Dictionary={}
	for k in TRAITS:traits[k]=0.35+float(posmod(hash(uid+":"+k),301))/1000.0
	return {"version":VERSION,"traits":traits,"home":{},"aim":"","memories":[],"completed":0}
static func valid(s:Variant)->bool:
	if not s is Dictionary or s.get("version")!=VERSION or not s.get("traits") is Dictionary or not s.get("home") is Dictionary or not s.get("aim") is String or not s.get("memories") is Array:return false
	if s.traits.size()!=TRAITS.size() or s.memories.size()>32 or s.aim.length()>96:return false
	for k in TRAITS:
		var n:Variant=s.traits.get(k)
		if not (n is int or n is float) or not is_finite(float(n)) or n<0 or n>1:return false
	var n:Variant=s.get("completed")
	if not (n is int or n is float) or not is_finite(float(n)) or n<0 or n!=floor(n):return false
	if not s.home.is_empty():
		if not s.home.get("region") is String or not s.home.get("cell") is Array or s.home.cell.size()!=2:return false
		for x in s.home.cell:
			if not (x is int or x is float) or not is_finite(float(x)) or x!=floor(x):return false
	for m in s.memories:
		if not m is Dictionary or not m.get("task") is String or not m.get("ok") is bool or not m.get("region") is String or not m.get("minute") is int and not m.get("minute") is float:return false
		if not is_finite(float(m.minute)) or m.minute<0 or m.minute!=floor(m.minute):return false
	if s.has("occupation"):
		var job:Variant=s.occupation
		if not job is Dictionary or job.size()!=3 or not job.get("region") is String or job.region=="" or job.region.length()>64 or job.get("role") not in ["resident","merchant","medical","research","industry","trainer"] or not job.get("door") is Array or job.door.size()!=2:return false
		for q in job.door:
			if not (q is int or q is float) or not is_finite(float(q)) or q!=floor(q):return false
	if s.has("employment"):
		var contract:Variant=s.employment
		if not contract is Dictionary or contract.size()!=4+2*int(contract.has("issuer"))+int(contract.has("payroll"))+int(contract.has("wage_item"))+int(contract.has("wage_rate")) or not contract.get("region") is String or contract.region=="" or not contract.get("facility") is String or contract.facility.length()>100:return false
		for k in ["remaining","minute"]:
			var v:Variant=contract.get(k)
			if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(v) or v<0:return false
		if contract.remaining<1 or contract.remaining>8:return false
		if contract.has("issuer") and (not contract.has("wage_item") or not contract.get("input") is String or contract.input=="" or contract.input==contract.get("wage_item","") or not contract.issuer is String or not contract.issuer.begins_with("trainer:human:") or contract.get("payroll","")!=contract.facility or contract.remaining!=1):return false
		if contract.has("payroll") and (not contract.payroll is String or contract.payroll.length()>100 or contract.payroll==""):return false
		if contract.has("wage_item")!=contract.has("wage_rate"):return false
		if contract.has("wage_item"):
			var rate:Variant=contract.wage_rate
			if contract.wage_item not in WAGE_GOODS or not (rate is int or rate is float) or not is_finite(float(rate)) or rate!=floor(rate) or rate<1 or rate>3:return false
	if s.has("procurement"):
		var order:Variant=s.procurement
		if not order is Dictionary or order.size()!=5 or not order.get("pickup") is Array or order.pickup.size()!=2 or not order.get("region") is String or order.region=="" or not order.get("item") is String or order.item.length()>64:return false
		for k in ["quantity","minute"]:
			var v:Variant=order.get(k)
			if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(v) or v<0:return false
		if order.quantity<1 or order.quantity>8:return false
		for q in order.pickup:
			if not (q is int or q is float) or not is_finite(float(q)) or q!=floor(q):return false
	if s.has("crop_region") and (not s.crop_region is String or s.crop_region.length()>64 or s.crop_region==""):return false
	var crops:Variant=s.get("crops",[])
	if not crops is Array or crops.size()>8:return false
	var seen:Dictionary={}
	for id in crops:
		if not id is String or not id.begins_with("shrub:berry_") or seen.has(id):return false
		seen[id]=true
	var talents:Variant=s.get("talents",{})
	if not talents is Dictionary:return false
	for t in talents:
		if t not in ["aura","psychic","viridian"] or not talents[t] is int and not talents[t] is float or not is_finite(float(talents[t])) or talents[t]!=floor(talents[t]) or talents[t]<1 or talents[t]>5:return false
	var due:Variant=s.get("study_due",0)
	if not (due is int or due is float) or not is_finite(float(due)) or due<0 or due!=floor(due):return false
	if s.get("rest_mode","") not in ["","rest","sleep"]:return false
	return true
static func remember(s:Dictionary,task:String,ok:bool,region:String,minute:int)->void:
	s.memories.append({"task":task,"ok":ok,"region":region,"minute":minute})
	while s.memories.size()>32:s.memories.pop_front()
	if ok:s.completed+=1
# Craft knowledge is derived from the original bounded experience memory.
# A lesson is not proof of mastery and cannot itself become teaching evidence.
static func craft_experience(mind:Dictionary,recipe:String)->int:
	var times:Dictionary={}
	for m in mind.memories:
		if m.ok and m.task=="craft:"+recipe:times[str(m.minute)]=true
	return times.size()
# Distinct completed minutes only. A lesson cannot qualify a teacher.
static func craft_history(mind:Dictionary)->Dictionary:
	var records:Dictionary={}
	for m in mind.memories:
		if not m.ok or not m.task.begins_with("craft:"):continue
		var id:String=m.task.trim_prefix("craft:")
		if not records.has(id):records[id]={}
		records[id][int(m.minute)]=true
	return records

static func knows_lesson(mind:Dictionary,recipe:String)->bool:
	return mind.memories.any(func(m):return m.ok and m.task=="lesson:"+recipe)
static func craft_efficiency(mind:Dictionary,recipe:String)->float:
	var experience:=craft_experience(mind,recipe)
	return 0.80 if experience>=3 else 0.90 if experience>=2 or knows_lesson(mind,recipe) else 1.0
static func bag_food(w,inventory:Dictionary,goods:Dictionary,thirst:bool,actor:Dictionary={})->String:
	var best:="";var score:=0.0
	var catalog:Dictionary=w.Entities.Berries.rows();var profile:Dictionary={};var demand:=0.0
	for id in inventory:
		if inventory[id]<=0:continue
		var effects:Dictionary=goods.get(id,{}).get("use",{})
		var value:float=effects.get("thirst" if thirst else "hunger",0.0)
		if effects.is_empty() and catalog.has(id) and bool(catalog[id].get("wild_food",true)):
			var row:Dictionary=catalog[id]
			if actor.is_empty():
				value=clampf(float(row.hydration)*0.6,0.0,18.0) if thirst else clampf(float(row.nutrition)*0.8,2.0,24.0)
			else:
				if profile.is_empty():
					profile=w.Profiles.get_profile(actor);demand=Size.food_demand(actor,profile)
				value=minf(30.0,float(inventory[id])*float(row.hydration)/demand) if thirst else minf(Size.MEAL_HUNGER,Size.food_satiation(actor,float(inventory[id]),float(row.nutrition),profile,demand))
		if value>score:score=value;best=id
	return best
# Reserve is measured by the original actual nutrition and hydration
# units, not raw item count. No new stock or consumption is introduced.
static func food_budget(w,a:Dictionary,inventory:Dictionary,goods:Dictionary)->Dictionary:
	var p:Dictionary=w.Profiles.get_profile(a)
	var demand:=Size.food_demand(a,p)
	var total:Dictionary={"food":0.0,"water":0.0}
	var catalog:Dictionary=w.Entities.Berries.rows()
	for id in inventory:
		var n:int=int(inventory[id])
		if n<=0:continue
		var effects:Dictionary=goods.get(id,{}).get("use",{})
		if catalog.has(id) and bool(catalog[id].get("wild_food",true)):
			var row:Dictionary=catalog[id]
			total.food+=Size.food_satiation(a,n,float(row.nutrition),p,demand)
			total.water+=n*float(row.hydration)/demand
		else:
			total.food+=n*float(effects.get("hunger",0))
			total.water+=n*float(effects.get("thirst",0))
	return total

static func travel_deficit(w,a:Dictionary,stock:Dictionary,distance:int)->Dictionary:
	var profile:Dictionary=w.Profiles.get_profile(a)
	var steps:=float(distance)*2.0/5.0
	var work:float=float(distance)*0.16*Size.inertia(a,profile)*w.movement_energy_factor()
	return {"energy":maxf(0.0,50.0+work-float(a.energy)),"food":maxf(0.0,steps*Size.hunger_step(profile)+work*Size.EXERTION_HUNGER+8.01-float(stock.food)-35.0+float(a.hunger)),"water":maxf(0.0,steps*float(profile.thirst_rate)*0.55+8.01-float(stock.water)-30.0+float(a.thirst))}

static func travel_ready(w,a:Dictionary,stock:Dictionary,distance:int)->bool:
	var missing:=travel_deficit(w,a,stock,distance)
	return missing.energy<=0.0 and missing.food<=0.0 and missing.water<=0.0

static func food_stock(w,inventory:Dictionary,goods:Dictionary)->int:
	var n:=0
	for id in inventory:
		if w.Entities.Berries.wild_food(id) or goods.get(id,{}).get("use",{}).get("hunger",0)>0:n+=int(inventory[id])
	return n
# Biological needs advance in five-minute steps. Never postpone a paid action.
static func idle_until(w,a:Dictionary,deadline:int)->int:
	var p:Dictionary=w.Profiles.get_profile(a)
	var hunger:=maxf(0.0001,Size.hunger_step(p))
	var thirst:=maxf(0.0001,float(p.thirst_rate)*w.need_factor())
	# After a failed search, retry at the next physiological boundary.
	var food_limit:=35.0 if a.hunger<35 else 45.0 if a.hunger<45 else 65.0
	var water_limit:=30.0 if a.thirst<30 else 45.0 if a.thirst<45 else 65.0
	var steps:=ceili(minf((food_limit-a.hunger)/hunger,(water_limit-a.thirst)/thirst))
	return maxi(w.minute+5,mini(deadline,w.minute+5*maxi(1,steps)))

static func need_goal(s:Dictionary,previous:String="",factor:float=0.55)->String:
	if previous=="water" and s.thirst<=18:previous=""
	if previous=="food" and s.hunger<=22:previous=""
	var thirsty:bool=s.thirst>=30 or previous=="water"
	var hungry:bool=s.hunger>=35 or previous=="food"
	if thirsty and hungry:return "water" if FoodSearch.critical_water(s,Size.hunger_step(Human.PROFILE),float(Human.PROFILE.thirst_rate)*factor) else "food"
	return "water" if thirsty else "food" if hungry else ""
# Weigh the same evidence for every vacancy. Work history expires with memory.
const VOCATIONS={"industry":["industry","craft:","industry_supply:","industry_collect:","repair:"],"merchant":["sociability","sold:","procurement_ready:","employment:"],"medical":["sociability","medical:","craft:dressing"],"research":["curiosity","lesson:","study:","prospect"],"trainer":["ambition","training","challenge:","capture:"]}
static var vocation_index:Dictionary={}
static func interests(mind:Dictionary,region:String,now:int)->Dictionary:
	var scores:Dictionary={}
	if vocation_index.is_empty():
		for role in VOCATIONS:
			for prefix in VOCATIONS[role].slice(1):
				var key:String=prefix.left(1)
				if not vocation_index.has(key):vocation_index[key]=[]
				vocation_index[key].append([role,prefix])
	for role in VOCATIONS:scores[role]=12.0*float(mind.traits[VOCATIONS[role][0]])
	for m in mind.memories:
		if m.region!=region or now-int(m.minute)>2880:continue
		var key:String=m.task.left(1)
		if not vocation_index.has(key):continue
		for signal_row in vocation_index[key]:
			if m.task.begins_with(signal_row[1]):scores[signal_row[0]]+=2.0 if m.ok else -1.0
	return scores

# Rank optional work only after survival, existing commitments and urgent upkeep.
# Occupation biases a choice, it does not grant permission to execute it.
const WORK_INTEREST={"shelter":"industry","equip":"","farm":"industry","prospect":"research","negotiate":"merchant","supply":"","housing":"","industry":"industry","trade":"merchant","shop":"merchant","commute":"","practice":"trainer","learn":"research","travel":"","service":"medical","livelihood":"industry"}
static func equipment_choice(state:Dictionary,goods:Dictionary,material:String="")->String:
	var best:=""
	var score:=-1.0
	for item in state.wear:
		var spec:Dictionary=goods[item]
		if material=="":
			if state.slots.has(spec.slot):continue
		elif spec.get("work","")!=material:continue
		var value:=float(spec.get("work_damage",0))/maxf(0.01,float(spec.get("work_cost",1)))+float(spec.get("protection",0))+float(spec.get("light_scale",0))+1.0-float(spec.get("move_cost",1))
		if value>score or value==score and item<best:
			score=value;best=item
	return best

static func rank_work(a:Dictionary,region:String,now:int,offers:Dictionary)->Array:
	var mind:Dictionary=a.human_mind
	var role:String=mind.get("occupation",{}).get("role","resident")
	var weights:=interests(mind,region,now)
	var order:Array=offers.keys()
	for key in order:
		var interest:String=WORK_INTEREST[key]
		if interest=="":interest=role
		var bias:float=clampf(float(weights.get(interest,0)),0.0,20.0)
		offers[key]+=bias+(5.0 if interest==role and weights.has(role) else 0.0)
	order.sort_custom(func(x,y):return offers[x]>offers[y] if offers[x]!=offers[y] else str(x)<str(y))
	return order

static func retry_projects(mind:Dictionary,region:String,minute:int)->Dictionary:
	var out:Dictionary={}
	for m in mind.memories:
		if m.region!=region or m.ok or not m.task.begins_with("project:") or int(m.minute)+90<=minute:continue
		out[m.task.trim_prefix("project:")]=int(m.minute)+90
	return out
static func talent_goal(mind:Dictionary,talents:Dictionary,options:Array)->String:
	# Retain the existing specialization after serialization reorders keys.
	for t in options:
		if talents.has(t):return t
	var signature:=""
	for t in TRAITS:signature+=t+":"+str(roundi(float(mind.traits[t])*1000))+";"
	return options[posmod(hash(signature+":talent"),options.size())]
static func rest_goal(a:Dictionary,previous:String,health:float)->String:
	if previous=="sleep" and (a.sleep_pressure>8 or a.energy<80):return "sleep"
	if previous=="rest" and a.sleep_pressure<60 and (a.energy<80 or health<75):return "rest"
	if a.sleep_pressure>=60 or a.energy<22 and a.sleep_pressure>=35:return "sleep"
	if a.energy<40 or health<65:return "rest"
	return ""
static func recipe_index(recipes:Dictionary)->Dictionary:
	var result:Dictionary={}
	for id in recipes:
		var r:Dictionary=recipes[id]
		if r.get("quantity",0)>0 and r.has("out"):
			if not result.has(r.out):result[r.out]=[]
			result[r.out].append(id)
	return result
static func invested_station(bag:Dictionary,facilities:Dictionary,retry:Dictionary,minute:int,exclude:Array=[])->String:
	var B=load("res://runtime/ecology/ecology_buildings.gd")
	var best:=""
	var missing:=2147483647
	for item in bag:
		if int(bag[item])<=0 or not B.TYPES.has(item) or facilities.has(item) or item in exclude or int(retry.get(item,-1))>minute:continue
		var key:String=B.station_key(item)
		if key=="" or facilities.has(key) or key in exclude:continue
		for recipe in B.recipe_stations[key]:
			var cost:=shortage(recipe,bag)
			if cost<missing or cost==missing and item<best:
				best=item
				missing=cost
			if cost==0:break
	return best
# Base preference, personality weight, and interchangeable supplies.
const PROJECTS=[
	[70,"caution",15,["ECO_SLEEPING_BAG"]],
	[60,"industry",15,["ECO_STONE_BLADE","ECO_STONE_HAMMER"]],
	[64,"caution",10,["ECO_CANTEEN"]],
	[48,"curiosity",10,["ECO_TORCH"]],
	[40,"industry",10,["ECO_BUILD_FIRE","ECO_BUILD_BENCH"]],
	[30,"caution",10,["ECO_BUILD_TENT","ECO_BUILD_CHEST","ECO_BUILD_BARREL","ECO_BUILD_BED"]],
	[10,"ambition",12,["ECO_BUILD_SMELTER","ECO_BUILD_ANVIL","ECO_FORGED_HAMMER"]]]
const ALTERNATE={"ECO_CANTEEN":"ECO_CANTEEN_FULL","ECO_TORCH":"ECO_LANTERN"}
static func choose_project(mind:Dictionary,bag:Dictionary,facilities:Dictionary,retry:Dictionary,minute:int,goods:Dictionary,exclude:Array=[])->String:
	var invested:=invested_station(bag,facilities,retry,minute,exclude)
	if invested!="":return invested
	var best:="";var best_score:=-INF
	for row in PROJECTS:
		var score:float=row[0]+mind.traits[row[1]]*row[2]
		if score<=best_score:continue
		for item in row[3]:
			if item in exclude or facilities.has(item) or int(retry.get(item,-1))>minute:continue
			if (goods.get(item,{}).has("slot") or ALTERNATE.has(item)) and bag.get(item,0)>0:continue
			if ALTERNATE.has(item) and bag.get(ALTERNATE[item],0)>0:continue
			best=item;best_score=score;break
	return best

static func next_step(item:String,n:int,inventory:Dictionary,facilities:Dictionary,recipes:Dictionary,goods:Dictionary,types:Dictionary,offers:Dictionary={},index:Dictionary={},unavailable:Dictionary={},actor:Dictionary={},world:Variant=null)->Dictionary:
	var ctx={"actor":actor,"world":world,"inventory":inventory,"facilities":facilities,"recipes":recipes,"goods":goods,"types":types,"index":recipe_index(recipes) if index.is_empty() else index,"nodes":0,"stack":{},"offers":offers,"unavailable":unavailable}
	return require_item(item,n,ctx,0)
static func shortage(recipe:Dictionary,bag:Dictionary)->int:
	var count:=0
	for input in recipe["in"]:count+=maxi(0,int(recipe["in"][input])-int(bag.get(input,0)))
	return count

# Match only declared station capabilities. Exact inventory goals stay exact.
static func station_kit(station:String,stock:Dictionary,types:Dictionary,claimed:Dictionary={})->String:
	if int(stock.get(station,0))>0:return station
	for kit in stock:
		if int(stock[kit])>int(claimed.get(kit,0)) and types.get(kit,{}).get("station","")==station:return kit
	return station

static func needs_heat(recipe:Dictionary)->bool:
	return recipe.get("hot",false) or recipe.get("station","")=="ECO_BUILD_FIRE"

static func work_minutes(c:Dictionary,id:String,state:Dictionary)->int:
	var minutes:int=c.recipes[id].minutes
	if c.actor.is_empty():return minutes
	if int(state.get("distance",2))<=1:
		return c.world.HumanNPC.craft_duration(c.world,c.actor,id)
	return maxi(5,ceili(float(minutes)*craft_efficiency(c.actor.human_mind,id)))

static func require_item(item:String,n:int,c:Dictionary,depth:int)->Dictionary:
	c.nodes+=1
	if depth>MAX_DEPTH or c.nodes>MAX_NODES or c.stack.has(item):return {"kind":"blocked","item":item,"reason":"cyclic_or_bounded"}
	var deficit_count:int=n-int(c.inventory.get(item,0))
	if deficit_count<=0:return {"kind":"ready","item":item}
	if c.unavailable.has(item):return {"kind":"blocked","item":item,"reason":"no_observed_supply"}
	if int(c.offers.get(item,0))>0:return {"kind":"share","item":item,"quantity":deficit_count}
	var options:Array=c.index.get(item,[])
	if options.is_empty() or (not preload("res://runtime/ecology/ecology_player_survival.gd").material_sources(item).is_empty() and not options.any(func(id):return shortage(c.recipes[id],c.inventory)==0)):
		return {"kind":"collect","item":item,"quantity":deficit_count}
	# Single recipes go directly to dependency resolution. Alternatives
	# compare funded batches first, then deficits and elapsed labor per unit.
	if options.size()>1:
		var ranked:Array=[]
		for recipe_id in options:
			var recipe:Dictionary=c.recipes[recipe_id]
			var station:String=recipe.get("station","")
			var state:Dictionary=c.facilities.get(station,{})
			var missing:=shortage(recipe,c.inventory)
			var duration:=work_minutes(c,recipe_id,state)
			var minutes:=float(duration)
			if not c.actor.is_empty():
				var mind:Dictionary=c.actor.human_mind
				var site:Dictionary=c.world.resources.get(state.get("uid",""),{})
				if not site.is_empty() and c.world.Defense.hazard_memory(c.world,c.actor,c.world.pos(site.cell)):
					minutes+=60.0*float(mind.traits.caution)
			minutes+=2.0*float(state.get("distance",0))
			if station!="" and state.is_empty():
				missing+=1
				if int(c.inventory.get(station_kit(station,c.inventory,c.types),0))<=0:
					var deficit:=100000
					for id in c.index.get(station,[]):deficit=mini(deficit,shortage(c.recipes[id],c.inventory))
					missing+=deficit
			elif station!="" and not state.get("reachable",true):missing+=100000
			elif station!="" and needs_heat(recipe) and int(state.get("remaining",0))<=duration:
				missing+=0 if state.get("external_heat",false) else 1
				minutes+=5.0
			var units:int=maxi(1,mini(deficit_count,int(recipe.get("quantity",1))))
			ranked.append({"id":recipe_id,"missing":missing,"cost":minutes/units,"order":ranked.size()})
		ranked.sort_custom(func(x,y):
			if x.missing!=y.missing:return x.missing<y.missing
			return x.cost<y.cost if x.cost!=y.cost else x.order<y.order)
		options=ranked.map(func(row):return row.id)
	c.stack[item]=true
	var answer:Dictionary={"kind":"blocked","item":item,"reason":"no_recipe"}
	for recipe_id in options:
		var r:Dictionary=c.recipes[recipe_id]
		var step:Dictionary={}
		var station:String=r.get("station","")
		if station!="":
			var station_state:Dictionary=c.facilities.get(station,{})
			if station_state.is_empty():
				var kit:=station_kit(station,c.inventory,c.types)
				step=require_item(kit,1,c,depth+1)
				if step.kind=="ready":step={"kind":"place","item":kit}
			elif not station_state.get("reachable",true):
				step={"kind":"blocked","item":station,"reason":"inaccessible"}
			elif needs_heat(r) and int(station_state.get("remaining",0))<=work_minutes(c,recipe_id,station_state):
				var f:Dictionary=c.types.get(station_state.get("type",station),{})
				var fuel:String=f.get("fuel_item","ECO_WOOD")
				var units:=0 if station_state.get("external_heat",false) else int(f.get("fuel",2))
				step=require_item(fuel,units+int(r["in"].get(fuel,0)),c,depth+1)
				if step.kind=="ready":
					step={"kind":"fuel","item":station,"recipe":recipe_id,"uid":station_state.get("uid","")}
					if units==0:step.external_heat=true
					if int(station_state.get("remaining",0))>0:step.replace_heat=true
				elif units>0 and step.kind=="collect" and step.item==fuel and int(c.inventory.get(fuel,0))>=int(r["in"].get(fuel,0)) and station_state.get("uid","")!="":
					step.heat_site=station_state.uid
		# A known unavailable supply permits preparing another ingredient.
		# Otherwise honor the first prerequisite in recipe order.
		var alternatives:bool=not c.unavailable.is_empty()
		if step.is_empty() or alternatives and step.kind=="blocked":
			for k in r["in"]:
				var need:int=int(r["in"][k])
				if int(c.inventory.get(k,0))>=need:continue
				var candidate:=require_item(k,need,c,depth+1)
				if alternatives and candidate.kind=="blocked":
					if step.is_empty():step=candidate
					continue
				step=candidate;break
		if step.is_empty():
			step={"kind":"craft","item":item,"recipe":recipe_id,"station":station}
			if station!="":step.uid=c.facilities[station].get("uid","")
		answer=step
		if step.kind!="blocked":break
	c.stack.erase(item)
	return answer
