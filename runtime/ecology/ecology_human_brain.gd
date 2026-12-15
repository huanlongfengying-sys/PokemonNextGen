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
		if not contract is Dictionary or contract.size()!=4+int(contract.has("payroll"))+int(contract.has("wage_item"))+int(contract.has("wage_rate")) or not contract.get("region") is String or contract.region=="" or not contract.get("facility") is String or contract.facility.length()>100:return false
		for k in ["remaining","minute"]:
			var v:Variant=contract.get(k)
			if not (v is int or v is float) or not is_finite(float(v)) or v!=floor(v) or v<0:return false
		if contract.remaining<1 or contract.remaining>8:return false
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
static func knows_lesson(mind:Dictionary,recipe:String)->bool:
	return mind.memories.any(func(m):return m.ok and m.task=="lesson:"+recipe)
static func craft_efficiency(mind:Dictionary,recipe:String)->float:
	return 0.80 if craft_experience(mind,recipe)>=3 else 0.90 if craft_experience(mind,recipe)>=2 or knows_lesson(mind,recipe) else 1.0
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
static func need_goal(s:Dictionary,previous:String="",factor:float=0.55)->String:
	if previous=="water" and s.thirst<=18:previous=""
	if previous=="food" and s.hunger<=22:previous=""
	var thirsty:bool=s.thirst>=30 or previous=="water"
	var hungry:bool=s.hunger>=35 or previous=="food"
	if thirsty and hungry:return "water" if FoodSearch.critical_water(s,Size.hunger_step(Human.PROFILE),float(Human.PROFILE.thirst_rate)*factor) else "food"
	return "water" if thirsty else "food" if hungry else ""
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
	for item in ["ECO_BUILD_SMELTER","ECO_BUILD_FIRE","ECO_BUILD_BENCH","ECO_BUILD_ANVIL","ECO_BUILD_KILN","ECO_BUILD_LOOM","ECO_BUILD_DRY_RACK"]:
		if int(bag.get(item,0))>0 and not facilities.has(item) and item not in exclude and int(retry.get(item,-1))<=minute:return item
	return ""
static func choose_project(mind:Dictionary,bag:Dictionary,facilities:Dictionary,retry:Dictionary,minute:int,goods:Dictionary,exclude:Array=[])->String:
	var invested:=invested_station(bag,facilities,retry,minute,exclude)
	if invested!="":return invested
	var goals:Array=[]
	var t:Dictionary=mind.traits
	for item in ["ECO_SLEEPING_BAG","ECO_STONE_BLADE","ECO_STONE_HAMMER","ECO_CANTEEN","ECO_TORCH","ECO_BUILD_FIRE","ECO_BUILD_BENCH","ECO_BUILD_TENT","ECO_BUILD_CHEST","ECO_BUILD_BARREL","ECO_BUILD_BED","ECO_BUILD_SMELTER","ECO_BUILD_ANVIL","ECO_FORGED_HAMMER"]:
		if item in exclude:continue
		if facilities.has(item) or goods.get(item,{}).has("slot") and bag.get(item,0)>0 or item=="ECO_CANTEEN" and (bag.get("ECO_CANTEEN",0)>0 or bag.get("ECO_CANTEEN_FULL",0)>0) or item=="ECO_TORCH" and bag.get("ECO_LANTERN",0)>0:continue
		if int(retry.get(item,-1))>minute:continue
		var score:=25.0
		match item:
			"ECO_SLEEPING_BAG":score=70+t.caution*15
			"ECO_STONE_BLADE","ECO_STONE_HAMMER":score=60+t.industry*15
			"ECO_CANTEEN":score=64+t.caution*10
			"ECO_TORCH":score=48+t.curiosity*10
			"ECO_BUILD_FIRE","ECO_BUILD_BENCH":score=40+t.industry*10
			"ECO_BUILD_TENT","ECO_BUILD_CHEST","ECO_BUILD_BARREL","ECO_BUILD_BED":score=30+t.caution*10
			_:score=10+t.ambition*12
		goals.append({"item":item,"score":score})
	goals.sort_custom(func(a,b):return a.score>b.score)
	return "" if goals.is_empty() else goals[0].item
static func next_step(item:String,n:int,inventory:Dictionary,facilities:Dictionary,recipes:Dictionary,goods:Dictionary,types:Dictionary,offers:Dictionary={},index:Dictionary={},unavailable:Dictionary={})->Dictionary:
	var ctx={"inventory":inventory.duplicate(),"facilities":facilities,"recipes":recipes,"goods":goods,"types":types,"index":recipe_index(recipes) if index.is_empty() else index,"nodes":0,"stack":{},"offers":offers,"unavailable":unavailable}
	return require_item(item,n,ctx,0)
static func require_item(item:String,n:int,c:Dictionary,depth:int)->Dictionary:
	c.nodes+=1
	if depth>MAX_DEPTH or c.nodes>MAX_NODES or c.stack.has(item):return {"kind":"blocked","item":item,"reason":"cyclic_or_bounded"}
	if int(c.inventory.get(item,0))>=n:return {"kind":"ready","item":item}
	if c.unavailable.has(item):return {"kind":"blocked","item":item,"reason":"no_observed_supply"}
	if int(c.offers.get(item,0))>0:return {"kind":"share","item":item,"quantity":n-int(c.inventory.get(item,0))}
	# Stone is also a direct native quarry product, not only a recipe output.
	if item=="ECO_STONE" and int(c.inventory.get("ECO_RAW_STONE",0))<3:return {"kind":"collect","item":item,"quantity":n-int(c.inventory.get(item,0))}
	var options:Array=c.index.get(item,[])
	if options.is_empty():
		return {"kind":"collect","item":item,"quantity":n-int(c.inventory.get(item,0))}
	# Prefer a recipe whose actual materials and station already exist.
	# Avoid sending a worker to collect inputs for an inferior alternative.
	for recipe_id in options:
		var recipe:Dictionary=c.recipes[recipe_id]
		var station:String=recipe.get("station","")
		var state:Dictionary=c.facilities.get(station,{})
		if station!="" and (state.is_empty() or not state.get("reachable",true)):continue
		if station!="" and (recipe.get("hot",false) or station=="ECO_BUILD_FIRE") and int(state.get("remaining",0))<=int(recipe.minutes):continue
		var funded:bool=true
		for input in recipe["in"]:
			if int(c.inventory.get(input,0))<int(recipe["in"][input]):funded=false;break
		if funded:return {"kind":"craft","item":item,"recipe":recipe_id,"station":station}
	# Rank alternative dependency routes by real missing inputs. A
	# funded campfire must beat an unfunded industrial kiln, even when
	# the latter happens to be declared first in the shared catalog.
	var ranked:Array=[]
	for recipe_id in options:
		var recipe:Dictionary=c.recipes[recipe_id]
		var station:String=recipe.get("station","")
		var state:Dictionary=c.facilities.get(station,{})
		var missing:int=0
		for input in recipe["in"]:missing+=maxi(0,int(recipe["in"][input])-int(c.inventory.get(input,0)))
		if station!="" and state.is_empty() and int(c.inventory.get(station,0))==0:
			var build_missing:int=100000
			for build_id in c.index.get(station,[]):
				var build:Dictionary=c.recipes[build_id]
				var deficit:int=0
				for input in build["in"]:deficit+=maxi(0,int(build["in"][input])-int(c.inventory.get(input,0)))
				build_missing=mini(build_missing,deficit)
			missing+=1+build_missing
		elif station!="" and not state.get("reachable",true):missing+=100000
		ranked.append({"id":recipe_id,"missing":missing,"order":ranked.size()})
	ranked.sort_custom(func(a,b):return a.missing<b.missing if a.missing!=b.missing else a.order<b.order)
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
				step=require_item(station,1,c,depth+1)
				if step.kind=="ready":step={"kind":"place","item":station}
			elif (r.get("hot",false) or station=="ECO_BUILD_FIRE") and int(station_state.get("remaining",0))<=int(r.minutes):
				var f:Dictionary=c.types.get(station,{})
				step=require_item(str(f.get("fuel_item","ECO_WOOD")),int(f.get("fuel",2)),c,depth+1)
				if step.kind=="ready":step={"kind":"fuel","item":station,"recipe":recipe_id}
		if step.is_empty() and station!="": 
			if not c.facilities.get(station,{}).get("reachable",true):step={"kind":"blocked","item":station,"reason":"inaccessible"}
		if c.unavailable.is_empty():
			if step.is_empty():
				for k in r["in"]:
					var need:int=int(r["in"][k])
					if int(c.inventory.get(k,0))<need:
						step=require_item(k,need,c,depth+1);break
		elif step.is_empty() or step.kind=="blocked":
			# A temporarily unavailable ingredient or station must not
			# prevent preparing another real prerequisite. Never craft
			# until every original input and the original station exist.
			var deferred:Dictionary=step
			step={}
			for k in r["in"]:
				var need:int=int(r["in"][k])
				if int(c.inventory.get(k,0))>=need:continue
				var candidate:=require_item(k,need,c,depth+1)
				if candidate.kind=="blocked":
					if deferred.is_empty():deferred=candidate
					continue
				step=candidate;break
			if step.is_empty():step=deferred
		if step.is_empty():step={"kind":"craft","item":item,"recipe":recipe_id,"station":station}
		answer=step
		if step.kind!="blocked":break
	c.stack.erase(item)
	return answer
