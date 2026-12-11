extends RefCounted
## A human settlement is an ordinary social group. Its public project owns
## a worker assignment, never a second inventory or a second biological clock.
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const PUBLIC=["ECO_BUILD_BENCH","ECO_BUILD_TENT","ECO_BUILD_CHEST","ECO_BUILD_BARREL","ECO_BUILD_FIRE","ECO_BUILD_SMELTER","ECO_BUILD_ANVIL"]
const MATERIALS=["ECO_WOOD","ECO_STONE","ECO_RAW_METAL","ECO_RAW_STONE","ECO_FIBER","ECO_PLANK","ECO_CORD","ECO_CLOTH","ECO_CHARCOAL","ECO_REFINED_METAL"]
static func owner(a:Dictionary)->String:return "trainer:player" if a.get("player_avatar",false) else "trainer:human:"+str(a.uid)
static func eligible(w,a:Dictionary)->bool:
	return w.get_meta("direct_control_uid","")!=a.uid and a.get("species_id","")=="HUMAN" and a.alive and a.hp>0 and a.custody=="wild" and not a.has("underground") and not a.is_egg and a.hunger<35 and a.thirst<30 and a.energy>=50 and a.sleep_pressure<60 and not w.Climate.rest_window(w,a) and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air") and w.duel_of(a.uid)=="" and not w.Defense.active(a) and not w.rampage_ids.has(a.uid) and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty()
static func inventory(w,a:Dictionary)->Dictionary:return E.counts(w,owner(a))
static func facilities(w,center:Vector2i)->Dictionary:
	return w.Entities.Buildings.station_catalog(w,center,16)
static func plan(w,g:Dictionary,ids:Array)->Dictionary:
	if g.family!="human" or g.members.size()<2 or ids.is_empty():return {}
	var prior:Dictionary=g.get("human_work",{})
	var center:Vector2i=w.pos(w.animals[ids[0]].cell)
	if g.leader!="" and w.animals.has(g.leader):center=w.pos(w.animals[g.leader].cell)
	if not g.has("territory"):g.territory=w.xy(center)
	center=w.pos(g.territory)
	var observed:=facilities(w,center)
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
	for item in PUBLIC:
		if not observed.has(item):goal=item;break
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
	if not w.Tribes.bond(donor,worker,w.minute) or not w.Tribes.bond(worker,donor,w.minute):return false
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
static func offers(w,g:Dictionary,worker:Dictionary,ids:Array)->Dictionary:
	var result:Dictionary={}
	if not worker.human_job.is_empty():return result
	for uid in ids:
		if uid==worker.uid:continue
		var a:Dictionary=w.animals[uid]
		if not eligible(w,a) or not a.human_job.is_empty() or not w.Tribes.bond(a,worker,w.minute) or not w.Tribes.bond(worker,a,w.minute) or w.distance(w.pos(a.cell),w.pos(worker.cell))>1:continue
		var bag:=inventory(w,a)
		for item in MATERIALS:
			var n:=maxi(0,int(bag.get(item,0))-material_reserve(item))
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
		a.human_job=j
		w.event("human_settlement_resume",a.uid,{"recipe":recipe,"prior_minutes":job.progress,"remaining":remaining})
	clear_progress(job)
	return ok
static func carried_supply(w,a:Dictionary,minutes:int)->int:
	if minutes<5 or a.get("species_id","")!="HUMAN" or a.hp<=0 or not a.alive:return 0
	var bag:=inventory(w,a)
	if bag.is_empty():return 0
	var item:=""
	if a.thirst>=40:
		item=Brain.bag_food(w,bag,E.GOODS,true)
		if E.GOODS.get(item,{}).get("use",{}).get("thirst",0)<=0 and a.hunger<25 and a.thirst<65:item=""
	if item=="" and a.hunger>=30:item=Brain.bag_food(w,bag,E.GOODS,false)
	if item=="" or not (E.use_item(w,a,item,owner(a)) if E.usable(item) else S.eat(w,a,item,owner(a))):return 0
	w.event("remote_human_reserve",a.uid,{"item":item,"minutes":5})
	return 5
static func integer(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v)) and v==floor(v)
static func valid_work(g:Dictionary,now:int,bounds:Vector2i)->bool:
	var j:Variant=g.get("human_work",{})
	if not j is Dictionary:return false
	if j.is_empty():return true
	if g.family!="human" or j.get("goal") not in PUBLIC or not j.get("worker") is String or not g.members.has(j.worker) or not integer(j.get("minute")) or j.minute<g.created or j.minute>now:return false
	if not integer(j.get("last",j.minute)) or int(j.get("last",j.minute))<int(j.minute) or int(j.get("last",j.minute))>now:return false
	if not j.has("progress"):return not j.has("recipe") and not j.has("duration") and not j.has("cell") and not j.has("station") and not j.has("heat_until")
	if not E.RECIPES.has(j.get("recipe")) or not integer(j.get("progress")) or not integer(j.get("duration")) or j.progress<=0 or j.progress>=j.duration or j.duration<5 or j.duration>int(E.RECIPES[j.recipe].minutes):return false
	var p:Variant=j.get("cell")
	if not p is Array or p.size()!=2 or not integer(p[0]) or not integer(p[1]) or p[0]<0 or p[1]<0 or p[0]>=bounds.x or p[1]>=bounds.y:return false
	if j.has("station") and not j.station is String:return false
	if j.has("heat_until") and (not integer(j.heat_until) or j.heat_until<0):return false
	var r:Dictionary=E.RECIPES[j.recipe]
	if r.has("station")!=j.has("station") or (r.get("station","")=="ECO_BUILD_FIRE" or r.get("hot",false))!=j.has("heat_until"):return false
	return true
