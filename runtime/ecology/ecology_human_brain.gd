extends RefCounted
## Actor-independent production decisions. No scene, player id, inventory mutation
## or per-frame simulation here. Executor supplies observed state and receipts.
const VERSION=1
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
static func bag_food(w,inventory:Dictionary,goods:Dictionary,thirst:bool)->String:
	var best:="";var score:=0.0
	for id in inventory:
		if inventory[id]<=0:continue
		var effects:Dictionary=goods.get(id,{}).get("use",{})
		var value:float=effects.get("thirst" if thirst else "hunger",0.0)
		if effects.is_empty() and w.Entities.Berries.wild_food(id):
			var row:Dictionary=w.Entities.Berries.rows()[id]
			value=clampf(float(row.hydration)*0.6,0.0,18.0) if thirst else clampf(float(row.nutrition)*0.8,2.0,24.0)
		if value>score:score=value;best=id
	return best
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
static func choose_project(mind:Dictionary,bag:Dictionary,facilities:Dictionary,retry:Dictionary,minute:int,goods:Dictionary,exclude:Array=[])->String:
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
static func next_step(item:String,n:int,inventory:Dictionary,facilities:Dictionary,recipes:Dictionary,goods:Dictionary,types:Dictionary,offers:Dictionary={})->Dictionary:
	var ctx={"inventory":inventory.duplicate(),"facilities":facilities,"recipes":recipes,"goods":goods,"types":types,"index":recipe_index(recipes),"nodes":0,"stack":{},"offers":offers}
	return require_item(item,n,ctx,0)
static func require_item(item:String,n:int,c:Dictionary,depth:int)->Dictionary:
	c.nodes+=1
	if depth>MAX_DEPTH or c.nodes>MAX_NODES or c.stack.has(item):return {"kind":"blocked","item":item,"reason":"cyclic_or_bounded"}
	if int(c.inventory.get(item,0))>=n:return {"kind":"ready","item":item}
	if int(c.offers.get(item,0))>0:return {"kind":"share","item":item,"quantity":n-int(c.inventory.get(item,0))}
	# Stone is also a direct native quarry product, not only a recipe output.
	if item=="ECO_STONE" and int(c.inventory.get("ECO_RAW_STONE",0))<3:return {"kind":"collect","item":item,"quantity":n-int(c.inventory.get(item,0))}
	var options:Array=c.index.get(item,[])
	if options.is_empty():
		return {"kind":"collect","item":item,"quantity":n-int(c.inventory.get(item,0))}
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
				if step.kind=="ready":step={"kind":"fuel","item":station}
		if step.is_empty() and station!="": 
			if not c.facilities.get(station,{}).get("reachable",true):step={"kind":"blocked","item":station,"reason":"inaccessible"}
		if step.is_empty():
			for k in r["in"]:
				var need:int=int(r["in"][k])
				if int(c.inventory.get(k,0))<need:
					step=require_item(k,need,c,depth+1);break
		if step.is_empty():step={"kind":"craft","item":item,"recipe":recipe_id,"station":station}
		answer=step
		if step.kind!="blocked":break
	c.stack.erase(item)
	return answer
