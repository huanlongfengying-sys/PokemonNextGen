extends RefCounted
## Native human executor. The canonical actor owns HP, position and needs;
## its trainer ledger owns the bag. Same planner and conversion owners as
## player autopilot. No extra time, fabricated materials or per-frame AI.
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
const H=preload("res://runtime/ecology/ecology_human_skill.gd")
const Settlement=preload("res://runtime/ecology/ecology_human_settlement.gd")
const PREFIX="trainer:human:"
const Accounts=preload("res://runtime/ecology/ecology_enterprise_accounts.gd")
const Adventure=preload("res://runtime/ecology/ecology_adventure.gd")
static func owner(a:Dictionary)->String:return Settlement.owner(a)
static func initialize(w,a:Dictionary)->bool:
	if not w.Trainer.register(w,owner(a),0):return false
	a.human_mind=Brain.fresh(owner(a))
	a.human_equipment=E.fresh()
	a.human_job={}
	a.human_due=w.minute
	return true
static func valid(w,a:Dictionary,trainers:Dictionary,minute:int)->bool:
	if a.has("player_avatar") and (a.player_avatar!=true or a.species_id!="HUMAN" or a.get("custody")!="wild"):return false
	if a.species_id!="HUMAN":return not a.has("human_mind") and not a.has("human_equipment") and not a.has("human_job") and not a.has("human_due")
	if a.is_egg or not Brain.valid(a.get("human_mind")) or not trainers.has(owner(a)):return false
	if not load("res://runtime/ecology/ecology_human_family.gd").valid(a,trainers,minute) or not Adventure.valid(a,minute):return false
	if a.human_mind.get("blocked_need","") not in ["","food","water"]:return false
	if int(a.human_mind.get("study_due",0))>minute+240:return false
	# A detached worker can have committed the next five-minute slice
	# before its region advances. Only paid time can extend the review bound.
	var idle:bool=a.human_mind.get("idle_review",-1)==a.get("human_due")
	if not w.Combat.integral(a.get("human_due")) or a.human_due<0 or a.human_due>minute+(1440 if idle else 180):return false
	for key in ["idle_review","career_review","family_review"]:
		var through:=minute if key=="idle_review" else clampi(int(a.human_due),minute,minute+5)
		if a.human_mind.has(key) and (not w.Combat.integral(a.human_mind[key]) or a.human_mind[key]<0 or a.human_mind[key]>(int(a.human_due) if idle and key=="idle_review" else through+60)):return false
	var contract:Dictionary=a.human_mind.get("employment",{})
	if not contract.is_empty() and int(contract.minute)>minute:return false
	if contract.has("issuer") and (contract.input not in Settlement.MATERIALS or contract.issuer==owner(a)):return false
	var order:Dictionary=a.human_mind.get("procurement",{})
	if not order.is_empty() and (int(order.minute)>minute or not w.individual.catalog.has_record("items",order.item) or order.region==str(w.get_meta("region_id","local")) and not w.inside(w.pos(order.pickup))):return false
	if not E.valid(a.get("human_equipment"),trainers[owner(a)].get("bag",{})):return false
	var personal:Variant=a.human_mind.get("personal_work",{})
	if not personal is Dictionary:return false
	if not personal.is_empty():
		if personal.get("region")!=str(w.get_meta("region_id","local")) or not Settlement.integer(personal.get("last")) or personal.last<0 or personal.last>minute or not Settlement.valid_progress(personal,Vector2i(w.map_width,w.map_height)):return false
		if personal.size()!=6+int(personal.has("station"))+int(personal.has("heat_until")):return false
		if not a.get("human_job",{}).is_empty():return false
	var j:Variant=a.get("human_job")
	if not j is Dictionary:return false
	if j.is_empty():return true
	if not E.RECIPES.has(j.get("recipe")) or not j.get("cell") is Array or j.cell.size()!=2 or not j.cell.all(func(n):return w.Combat.integral(n)) or not w.inside(w.pos(j.cell)):return false
	for n in [j.get("started"),j.get("due")]:
		if not w.Combat.integral(n) or n<0:return false
	if j.started>minute or j.due<=j.started or j.due-j.started>int(E.RECIPES[j.recipe].minutes):return false
	var recipe:Dictionary=E.RECIPES[j.recipe]
	if recipe.has("station")!=j.has("station"):return false
	if Brain.needs_heat(recipe)!=j.has("heat_until"):return false
	if j.has("station") and (not j.station is String or j.station==""):return false
	if j.has("heat_until") and (not w.Combat.integral(j.heat_until) or j.heat_until<=j.due):return false
	return true
static func near_player(w,a:Dictionary)->bool:
	if a.get("player_avatar",false) or not a.get("human_job",{}).is_empty():return true
	if w.inside(w.player_obstacle) and w.distance(w.pos(a.cell),w.player_obstacle)<=40:return true
	return not w.Trainer.team(w,owner(a)).is_empty()
static func available(w,a:Dictionary,continue_command:bool=false)->bool:
	if w.get_meta("direct_control_uid","")==a.uid and not (continue_command and a.get("player_avatar",false)):return false
	return a.get("species_id","")=="HUMAN" and a.alive and a.hp>0 and not a.is_egg and not w.Trainer.contained(a) and not a.has("underground") and (a.attached=="" or w.Entities.Buildings.deck_supported(w,a)) and w.duel_of(a.uid)=="" and not w.Defense.active(a) and not w.rampage_ids.has(a.uid) and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty()
static func ready(w,a:Dictionary)->bool:
	return available(w,a) and not w.Climate.rest_window(w,a) and a.hunger<45 and a.thirst<45 and a.energy>=40 and a.sleep_pressure<60
# Only an idle review can be interrupted. Paid deadlines are never advanced.
static func wait_for_change(w,a:Dictionary,deadline:int=-1)->void:
	if deadline<0:deadline=w.minute+1440
	var review:int=a.human_mind.get("family_review",0)
	if review>w.minute:deadline=mini(deadline,review)
	var birth:int=a.human_mind.get("family_expectation",{}).get("due",-1)
	if birth>w.minute:deadline=mini(deadline,birth)
	a.human_due=Brain.idle_until(w,a,deadline)
	a.human_mind.erase("blocked_need")
	a.human_mind.idle_review=a.human_due

static func wake(w,uid:String)->void:
	if uid=="":return
	uid=uid.trim_prefix(PREFIX)
	var a:Dictionary=preload("res://runtime/ecology/ecology_human_family.gd").lookup(w,uid)
	if a.is_empty() or not a.alive or not a.has("human_mind") or not a.human_job.is_empty():return
	var mind:Dictionary=a.human_mind
	if "changed_record" in w and w.changed_record.is_valid() and native_goal(a,w.trainers):w.changed_record.call(uid)
	if not mind.has("idle_review") or int(mind.idle_review)!=int(a.human_due) or mind.has("personal_work"):return
	mind.erase("idle_review")
	mind.erase("blocked_need")
	mind.erase("career_review")
	mind.erase("family_review")
	a.human_due=mini(int(a.human_due),w.minute+5)
	if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(uid)

const CHANGE_PEER={
	"human_wallet_succession":"owner","human_facility_succession":"owner",
	"trainer_trade":"actor","human_hired":"issuer","human_contract_closed":"issuer",
	"human_facility_sale":"owner","human_parley":"other","tribe_formed":"partner",
	"household_supply":"recipient","human_settlement_supply":"worker","commercial_supply":"seller","human_craft_mentored":"teacher"
}
static func wake_supply(w,who:String)->void:
	if who=="":return
	var uid:=who.trim_prefix(PREFIX)
	wake(w,uid)
	var group:String=w.Tribes.group_of(w,uid)
	if group!="":
		var worker:String=w.tribes.get(group,{}).get("human_work",{}).get("worker","")
		if worker!=uid:wake(w,worker)

static func notify_change(w,kind:String,uid:String,d:Dictionary)->void:
	if kind in ["human_material_collected","building_energy_captured","human_procurement_ready"]:
		wake_supply(w,d.get("owner",w.resources.get(d.get("id",""),{}).get("building",{}).get("builder",uid)))
		return
	if CHANGE_PEER.has(kind):
		wake(w,uid)
		wake(w,d.get(CHANGE_PEER[kind],""))
		return
	match kind:
		"human_storage_transfer","player_storage_transfer","building_item_flow":
			wake_supply(w,d.get("owner",""))
			for key in (["from","to"] if kind=="building_item_flow" else ["id"]):
				wake_supply(w,w.resources.get(d.get(key,""),{}).get("building",{}).get("builder",""))
		"building_automatic_craft","human_building_damaged","building_heat_captured","tribe_joined","tribe_left","wound_received","infection_started","human_payroll_default","human_payroll_restored","human_payroll_inherited":
			wake(w,uid)
			wake_supply(w,d.get("issuer",d.get("owner","")))

static func wants_work(w,a:Dictionary)->bool:
	if not a.has("human_mind") or not available(w,a):return false
	if not a.human_job.is_empty():return ready(w,a)
	var need:=Brain.need_goal(a)
	if need!="" and a.human_mind.get("idle_review",-1)==a.human_due and (a.human_mind.get("blocked_need","")!=need or maxf(a.hunger,a.thirst)>=65):
		a.human_due=w.minute
		a.human_mind.erase("idle_review")
	if w.minute<int(a.human_due):return false
	# A detailed off-camera human still uses human nutrition, not the
	# animal fruit-only fallback. Archived residents retain the macro owner.
	if need!="":return true
	return ready(w,a) or Brain.rest_goal(a,a.human_mind.get("rest_mode",""),w.Vitals.percent(a))!="" or (a.cleanliness<=55 or float(a.get("infection_load",0))>=10.0) and a.energy>=45 and a.sleep_pressure<75
static func receipt(w,a:Dictionary,kind:String,ok:bool)->void:
	Brain.remember(a.human_mind,kind,ok,str(w.get_meta("region_id","local")),w.minute)
	w.event("human_task_receipt",a.uid,{"task":kind,"ok":ok,"owner":owner(a)})
static func move_to(w,a:Dictionary,p:Vector2i,radius:int=24,obstacles:Variant=null,query:Dictionary={})->bool:
	var here:Vector2i=w.pos(a.cell)
	if here==p:return false
	# WEST/EAST are presentation partitions of one navigable native world.
	# Real atlas transitions are still owned by the regional session.
	if w.distance(here,p)>radius or not w.walkable(p):return false
	if w.has_method("coarse_human_move"):return w.coarse_human_move(a,p,radius)
	if query.get("resident_supply",false):w.RegionalMigration.Reach.supply_scope(w,a,query)
	var blocked:Dictionary=query.raw_blocked.duplicate() if query.get("resident_supply",false) else w.ground_blockers(a.uid) if obstacles==null else obstacles
	if int(a.get("space_ground_retry",-1))>w.minute and a.has("space_ground_reject"):blocked[w.key(w.pos(a.space_ground_reject))]=true
	var route:Array[Vector2i]=w.RegionalMigration.Reach.actor_route(w,a,p,blocked,Rect2i(),query)
	return begin_route(w,a,p,route)

static func begin_route(w,a:Dictionary,p:Vector2i,route:Array)->bool:
	if route.is_empty() or not w.Motor.queue_ground(w,a,route[0],"crawl"):return false
	# Reuse the same transient native route cursor; the serialized motor
	# keeps only a destination and the urgent need that authorized it.
	w.remember_route(a,route,{"human_goal":w.xy(p)})
	a.rt_walk.human_goal=w.xy(p)
	a.rt_walk.human_need=Brain.need_goal(a)
	return true

static func continue_move(w,a:Dictionary,job:Dictionary)->void:
	var goal:Vector2i=w.pos(job.human_goal);var here:Vector2i=w.pos(a.cell)
	if here==goal or not available(w,a,true) or a.energy<8.0 or Brain.need_goal(a)!=job.get("human_need",""):
		w.journey_paths.erase(a.uid);a.human_due=mini(int(a.human_due),w.minute);return
	var cache:Dictionary=w.journey_paths.get(a.uid,{})
	if cache.get("human_goal",[])==job.human_goal:
		if w.advance_route(a,cache,"crawl"):
			a.rt_walk.human_goal=job.human_goal.duplicate();a.rt_walk.human_need=job.human_need
			w.totals.continuous_route_links=int(w.totals.get("continuous_route_links",0))+1
			return
	w.journey_paths.erase(a.uid)
	if not move_to(w,a,goal,maxi(24,w.distance(here,goal))):a.human_due=mini(int(a.human_due),w.minute)

static func approach_site(w,a:Dictionary,p:Vector2i,radius:int=24,query:Dictionary={})->bool:
	var here:Vector2i=w.pos(a.cell)
	var stands:Array[Vector2i]=[]
	for d in w.DIRS:
		var q:Vector2i=p+d
		if w.inside(q) and w.walkable(q) and w.distance(here,q)<=radius:stands.append(q)
	stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	if query.get("resident_supply",false):w.RegionalMigration.Reach.supply_scope(w,a,query)
	var blocked:Variant=null if w.has_method("coarse_human_move") else query.raw_blocked if query.get("resident_supply",false) else w.ground_blockers(a.uid)
	for q in stands:
		if blocked!=null and blocked.has(w.key(q)):continue
		if move_to(w,a,q,radius,blocked,query):return true
	return false
static func stations(w,a:Dictionary)->Dictionary:
	return w.Entities.Buildings.station_catalog(w,w.pos(a.cell),24,false,a)
static func target_resource(w,a:Dictionary,item:String,radius:int=24,skip:Dictionary={})->Array:
	var here:Vector2i=w.pos(a.cell);var candidates:Array=[]
	var rejects:Dictionary=w.FoodSearch.rejection_index(w,a)
	var prior:String=""
	var task_prefix:="work:"+item+":"
	var region:String=str(w.get_meta("region_id",""))
	var material:bool=item.begins_with("ECO_")
	for i in range(a.human_mind.memories.size()-1,-1,-1):
		var m:Dictionary=a.human_mind.memories[i]
		if w.minute-int(m.minute)>720:break
		if m.ok and m.region==region and m.task.begins_with(task_prefix):
			prior=m.task.trim_prefix(task_prefix);break
	var kinds:Array=S.material_sources(item) if material else ["berry","shrub"]
	for kind in kinds:
		for id in w.indexed_resource_ids(kind,here,radius):
			if skip.has(id):continue
			var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell)
			var distance:int=w.distance(here,p)
			if distance>radius or w.FoodSearch.indexed_rejected(rejects,id,p):continue
			if item=="ECO_FIBER" and r.kind=="grass":
				if r.stock<=0 or r.environment.health<15:continue
			elif material:
				if S.material_item(w,r)!=item or not r.get("occupants",[]).is_empty() or w.Caves.near_portal(w,p,1):continue
				if not (r.kind in ["tree","rock"] and r.environment.health>0) and w.Materials.source_stock(w,r,S.material_kind(r))<=0:continue
			else:
				var berries=w.Entities.Berries
				if berries.id_of(r)!=item or not (r.kind=="berry" and r.stock>0 or berries.is_plant(r) and r.environment.health>0 and r.environment.products.fruit>0):continue
			var work:float=float(r.environment.get("health",0.0))/25.0 if r.kind in ["rock","tree"] and material and not (r.kind=="rock" and w.Materials.source_stock(w,r,"stone")>0) else 0.0
			# Existing damaged or loose material needs less real labor.
			# Remember paid partial work, not imaginary collected stock.
			var cost:float=distance+work*3.0-(8.0 if id==prior else 0.0)
			if skip.is_empty() and candidates.size()==4 and cost>candidates.back().cost:continue
			if w.Defense.hazard_memory(w,a,p):cost+=30.0*float(a.human_mind.traits.caution)
			# Only a failed first shortlist needs the remaining ordered sources.
			if not skip.is_empty():
				candidates.append({"uid":id,"distance":distance,"cost":cost});continue
			var at:=candidates.size()
			while at>0:
				var previous:Dictionary=candidates[at-1]
				if cost>previous.cost or (cost==previous.cost and id>=previous.uid):break
				at-=1
			if at>=4:continue
			candidates.insert(at,{"uid":id,"distance":distance,"cost":cost})
			if candidates.size()>4:candidates.pop_back()
	if not skip.is_empty():candidates.sort_custom(func(x,y):return x.cost<y.cost if x.cost!=y.cost else x.uid<y.uid)
	return candidates
static func collect(w,a:Dictionary,item:String,radius:int=24,query:Dictionary={})->bool:
	for entry in target_resource(w,a,item,radius):
		var r:Dictionary=w.resources[entry.uid]
		if collect_from(w,a,item,r,radius,3,query if w.get_meta("exact_human_route_context",true) else {}):return true
		if entry.distance>1:w.FoodSearch.reject(w,a,r.id,w.pos(r.cell),"human_material_route")
	return false

# One physical gathering operation, selected directly by both a work
# dependency and the actual available food source. Avoid a second search
# by item type which could repeatedly choose the same unreachable plant.
static func collect_from(w,a:Dictionary,item:String,r:Dictionary,radius:int,quantity:int=3,query:Dictionary={})->bool:
	var here:Vector2i=w.pos(a.cell);var who:=owner(a);var p:Vector2i=w.pos(r.cell)
	var inventory=w.Trainer.bag(w,who)
	if inventory==null or not inventory.can_add(item,1) or not w.resources.has(r.id) or not is_same(w.resources[r.id],r):return false
	if item.begins_with("ECO_") and item!="ECO_WILD_SEED" and r.kind!="grass" and not S.safe_work(w,r):return false
	if w.distance(here,p)>1:return approach_site(w,a,p,radius+1,query)
	var ok:=false
	if item=="ECO_WILD_SEED" and r.kind=="seed":ok=S.gather_seed(w,a,r,here,who,quantity)>0
	elif item=="ECO_FIBER" and r.kind=="grass":ok=S.fiber(w,a,r,here,who)>0
	elif item.begins_with("ECO_"):
		var material:=S.material_kind(r)
		var tool:=E.work(w,a.human_equipment,material,who)
		var break_it:bool=r.kind in ["tree","rock"] and r.environment.health>0 and not (r.kind=="rock" and w.Materials.source_stock(w,r,"stone")>0)
		var result:=S.gather(w,a,r,here,break_it,tool,who)
		ok=result.ok
		if ok and result.get("tool_used",false):E.damage(w,a.human_equipment,tool.id,1,who)
		if ok and int(result.get("amount",0))==0:
			a.activity="observe";receipt(w,a,"work:"+item+":"+r.id,true);return true
	elif r.kind=="berry":ok=w.Entities.Berries.pickup(w,r,here,who,quantity)>0
	else:
		var drop:String=w.Entities.Berries.harvest(w,r,here,who,mini(quantity,inventory.capacity(item)-inventory.quantity(item)))
		if drop!="":
			ok=w.Entities.Berries.pickup(w,w.resources[drop],here,who,quantity)>0
			if not ok:
				receipt(w,a,"harvest:"+item,true);return true
	if ok:
		a.activity="observe";receipt(w,a,"collect:"+item,true)
	return ok

static func prospect(w,a:Dictionary)->bool:
	var legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
	var here:Vector2i=w.pos(a.cell)
	var lead:Dictionary=legacy.local_clue(w,here,10)
	if lead.is_empty():
		var relic:Dictionary=legacy.relic_clue(w,here,10)
		if relic.is_empty():return false
		if w.distance(here,relic.p)>1:return approach_site(w,a,relic.p,11)
		var box:Dictionary=w.resources.get(relic.id,{})
		if box.is_empty() or a.energy<2 or box.building.storage.is_empty():return false
		var item:String=box.building.storage.keys()[0]
		if not w.Entities.Buildings.transfer(w,box,here,item,1,false,owner(a)):return false
		S.spend(a,2);receipt(w,a,"relic_recovery",true);return true
	var r:Dictionary=w.resources.get(lead.id,{})
	if r.is_empty() or not S.safe_work(w,r):return false
	var who:=owner(a)
	var b=w.Trainer.bag(w,who)
	if b==null or not b.can_add(legacy.inclusion(w,r),1):return false
	if w.distance(here,lead.p)>1:return approach_site(w,a,lead.p,11)
	var result:=S.gather(w,a,r,here,false,{},who)
	if result.ok:receipt(w,a,"prospect",true)
	return result.ok
static func food_source(w,a:Dictionary)->bool:
	# A failed approach may change a rejection or a live body, but all
	# candidates in this synchronous decision use the same solid geometry.
	# Native geometry mutations already invalidate this derived mask.
	var scoped:bool=w.has_method("advance_realtime") and w.bio_stage<0 and w.get_meta("exact_human_route_context",true)
	var profiled:bool=w.has_method("perf_add") and w.get_meta("detailed_city_perf",false)
	if scoped:
		w.biological_solid_mask_cache.clear();w.set_meta("human_food_mask_scope",true)
	var stamp:=Time.get_ticks_usec() if profiled else 0
	var result:bool=_profile_impl_food_source(w,a)
	if scoped:
		w.remove_meta("human_food_mask_scope");w.biological_solid_mask_cache.clear()
	if profiled:w.perf_add("human_food_source",stamp)
	return result
static func _profile_impl_food_source(w,a:Dictionary)->bool:
	# Widen to the real regional extent only in a serious emergency.
	# Real ordinary fruit and honey are alternatives to imported berries.
	# Do not walk past an actual adjacent meal while searching a distant
	# imported berry. The same finite stocks and nutrition are debited.
	var query:Dictionary={"resident_supply":true} if w.has_method("advance_realtime") and w.get_meta("exact_human_route_context",true) else {}
	if food_within(w,a,1,false,50.0,0.0,query) or seed_within(w,a,1,query):return true
	if w.has_method("advance_realtime") and w.SpecialFood.ordinary_fruit(w,a,{},1,true,query):return true
	for radius in [8,24,64,128]:
		if food_within(w,a,radius,false,50.0,0.0,query):return true
		if seed_within(w,a,radius,query):return true
		if w.has_method("advance_realtime") and w.SpecialFood.ordinary_fruit(w,a,{},radius,false,query):return true
		if collect(w,a,"ECO_HONEY",radius,query):return true
	if a.hunger>=85 and w.has_method("advance_realtime"):
		var radius:int=w.map_width+w.map_height
		if food_within(w,a,radius,false,50.0,0.0,query) or seed_within(w,a,radius,query) or w.SpecialFood.ordinary_fruit(w,a,{},radius,false,query):return true
	return false

# Existing edible seed stock is a fallback, not created food or a new bag.
static func seed_within(w,a:Dictionary,radius:int,query:Dictionary={})->bool:
	if a.hunger<30 or a.energy<1.0 or not w.Profiles.capability(a,"edible_seed"):return false
	var here:Vector2i=w.pos(a.cell);var candidates:Array=[]
	for id in w.indexed_resource_ids("seed",here,radius):
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell);var d:int=w.distance(here,p)
		if r.stock>0 and d<=radius and not w.FoodSearch.rejected(w,a,id,p):candidates.append({"uid":id,"distance":d})
	candidates.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.uid<y.uid)
	for entry in candidates.slice(0,6):
		var r:Dictionary=w.resources[entry.uid];var p:Vector2i=w.pos(r.cell)
		if entry.distance>1:
			if approach_site(w,a,p,radius+1,query):return true
			w.FoodSearch.reject(w,a,r.id,p,"human_seed_route");continue
		if not w.Entities.reachable(w,a,r):
			w.FoodSearch.reject(w,a,r.id,p,"human_seed_contact");continue
		var n:int=w.SpecialFood.ordinary_debit(w,a,r,"seed")
		if n<=0:continue
		S.spend(a,0.5);w.event("eat_seed",a.uid,{"resource":r.id,"amount":n,"source_kind":"seed"});receipt(w,a,"eat:seed",true)
		return true
	return false

static func food_within(w,a:Dictionary,radius:int,stock_up:bool=false,reserve_goal:float=50.0,water_goal:float=0.0,query:Dictionary={})->bool:
	var here:Vector2i=w.pos(a.cell);var candidates:Array=[]
	var profile:Dictionary=w.Profiles.get_profile(a)
	var demand:float=w.Profiles.Size.food_demand(a,profile)
	var berries=w.Entities.Berries
	var catalog:Dictionary=berries.rows()
	var bag=w.Trainer.bag(w,owner(a))
	if bag==null:return false
	var reserve:=Brain.food_budget(w,a,bag.snapshot(),E.GOODS)
	var wanted:float=maxf(0.0,reserve_goal-reserve.food) if stock_up else minf(float(a.hunger),w.Profiles.Size.MEAL_HUNGER)
	var hydration:float=maxf(0.0,water_goal-reserve.water) if stock_up else 0.0
	if wanted<=0.0 and hydration<=0.0:return false
	var rejects:Dictionary=w.FoodSearch.rejection_index(w,a)
	if wanted>0.0 and w.Profiles.capability(a,"edible_seed"):
		var unit:float=w.Profiles.Size.food_satiation(a,1,8.0,profile,demand)
		var item:="ECO_WILD_SEED"
		for id in w.indexed_resource_ids("seed",here,radius):
			var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell);var dist:int=w.distance(here,p)
			if r.stock<=0 or dist>radius or w.FoodSearch.indexed_rejected(rejects,id,p):continue
			var n:int=mini(int(r.stock),mini(bag.capacity(item)-bag.quantity(item),ceili(wanted/maxf(0.001,unit))))
			if n<=0:continue
			var gain:float=minf(wanted,n*unit)
			candidates.append({"uid":id,"item":item,"distance":dist,"score":-gain/(1.0+dist*0.12),"quantity":n})
	for kind in ["berry","shrub"]:
		for id in w.indexed_resource_ids(kind,here,radius):
			var r:Dictionary=w.resources[id]
			var dist:int=w.distance(here,w.pos(r.cell))
			if dist>radius or w.FoodSearch.indexed_rejected(rejects,id,w.pos(r.cell)):continue
			var item:String=berries.id_of(r)
			if not catalog.has(item) or not bool(catalog[item].get("wild_food",true)):continue
			if not (kind=="berry" and r.stock>0 or kind=="shrub" and r.environment.health>0 and r.environment.products.fruit>0):continue
			var count:int=int(r.stock if kind=="berry" else r.environment.products.fruit)
			var unit:float=w.Profiles.Size.food_satiation(a,1,float(catalog[item].nutrition),profile,demand)
			var water_unit:float=float(catalog[item].hydration)/demand
			var portions:=maxi(ceili(wanted/maxf(0.001,unit)),ceili(hydration/water_unit) if water_unit>0 else 0)
			var quantity:int=mini(berries.STACK,mini(count,mini(bag.capacity(item)-bag.quantity(item),portions)))
			if quantity<=0:continue
			var value:float=minf(wanted,quantity*unit)+minf(hydration,quantity*water_unit)
			if value<=0.0:continue
			var score:float=-value/(1.0+float(dist)*0.12)
			candidates.append({"uid":id,"item":item,"distance":dist,"score":score,"quantity":quantity})
	candidates.sort_custom(func(x,y):return x.score<y.score if x.score!=y.score else x.uid<y.uid)
	for entry in candidates.slice(0,12):
		var r:Dictionary=w.resources[entry.uid]
		if collect_from(w,a,entry.item,r,radius,entry.quantity,query):return true
		if entry.distance>1:w.FoodSearch.reject(w,a,r.id,w.pos(r.cell),"human_food_route")
	return false

# Healthy residents establish a small actual pantry before their next
# meal; they do not wait until hunger becomes an emergency.
# A shared residence is a physical destination, not a teleport or a
# relationship grant. Leave sufficient daylight for a real return trip.
# Missing travel resources cause actual preparation, not another distant
# elective project. Use the same local inventory, recipes and water source.
static func prepare_trip(w,a:Dictionary,distance:int,budget:int=-1,budgets:Variant=null)->int:
	if budget>=0 and budget<5 or not Settlement.eligible(w,a):return 0
	var bag:=Settlement.free_stock(w,a,E.counts(w,owner(a)))
	var reserves:=Brain.food_budget(w,a,bag,E.GOODS)
	var missing:=Brain.travel_deficit(w,a,reserves,distance)
	# Eat a real carried meal before departure when near the ordinary
	# needs threshold; a full bag is not a full stomach.
	if a.hunger>=20.0 and reserves.food>0.0 and consume(w,a,Brain.bag_food(w,bag,E.GOODS,false,a)):return 5
	if a.thirst>=18.0 and reserves.water>0.0 and consume(w,a,Brain.bag_food(w,bag,E.GOODS,true,a)):return 5
	if missing.energy>0.0 or a.energy<65.0:
		rest_here(w,a,false);return 5
	if missing.water>0.0:
		if a.thirst>8.0 and water_source(w,a,false):return 5
		if (budgets!=null or w.has_method("advance_realtime")) and buy_career_supply(w,a,"ECO_CANTEEN_FULL",1,budgets):return 5
		if bag.get("ECO_CANTEEN",0)>0 and water_source(w,a,true):return 5
		if bag.get("ECO_CANTEEN_FULL",0)==0:
			var duration:=supply_project(w,a,"ECO_CANTEEN",budget)
			if duration>0:return duration
	if missing.food>0.0 or missing.water>0.0:
		var duration:=pantry_craft(w,a,budget)
		if duration>0:return duration
		if food_within(w,a,16,true,reserves.food+missing.food,reserves.water+missing.water):return 5
		if food_within(w,a,48,true,reserves.food+missing.food,reserves.water+missing.water):return 5
	return 0

static func shelter_work(w,a:Dictionary,budget:int,budgets:Variant)->int:
	var B=w.Entities.Buildings
	var here:Vector2i=w.pos(a.cell)
	var region:String=str(w.get_meta("region_id","local"))
	var home:Dictionary=a.human_mind.home
	if home.get("region","")==region:
		var center:Vector2i=w.pos(home.cell)
		if B.housing(w,center)>0 or B.indoor(w,center):return 0
		if w.totals.get("kanto_urban_v1",[]).any(func(row):return row.entry==home.cell and open_room(w,row)):return 0
	for uid in w.indexed_resource_ids("structure",here,12):
		var site:Dictionary=w.resources[uid]
		if not B.live(w,site) or site.building.get("builder","")!=owner(a) or B.upper(site):continue
		var p:Vector2i=w.pos(site.cell)
		if B.housing(w,p)<=0:continue
		if not B.near(w,site,here):return 5 if approach_site(w,a,p) else 0
		w.get_meta("human_contacts",{}).get("occupancy",{}).clear()
		a.human_mind.home={"region":region,"cell":site.cell.duplicate()}
		receipt(w,a,"residence_arrival",true)
		w.event("human_settled",a.uid,{"site":uid,"region":region})
		return 5
	if not work_horizon(w,a,5):return 0
	for item in Settlement.PUBLIC:
		if int(B.TYPES.get(item,{}).get("housing",0))<=0:continue
		if int(E.counts(w,owner(a)).get(item,0))>0:return 5 if place(w,a,item) else 0
		var spent:=obtain(w,a,item,budget,budgets)
		if spent>0:return spent
	return 0

static func homecoming(w,a:Dictionary,budget:int=-1,budgets:Variant=null)->int:
	if budget>=0 and budget<5 or not Settlement.eligible(w,a) or a.hunger>=25 or a.thirst>=20 or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return 0
	var home:Dictionary=a.human_mind.home
	if home.is_empty() or home.region!=str(w.get_meta("region_id","")):return 0
	var here:Vector2i=w.pos(a.cell);var center:Vector2i=w.pos(home.cell)
	var row:Dictionary={}
	for r in w.totals.get("kanto_urban_v1",[]):
		if r.use=="\u4f4f\u5b85" and w.pos(r.entry)==center:row=r;break
	if row.is_empty():
		if w.Entities.Buildings.housing(w,center)==0:return 0
		var dusk:int=w.Climate.daily(w).dusk
		var left:int=dusk-posmod(w.minute,1440)
		if left<=0 or left>90 or w.distance(here,center)<=1:return 0
		return 5 if approach_site(w,a,center,24) else 0
	var box:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3])).grow(-1)
	var distance:int=w.distance(here,w.pos(row.door))
	var day:Dictionary=w.Climate.daily(w)
	var now:=posmod(w.minute,1440);var until:int=int(day.dusk)-now
	if until<=0 or until>clampi(60+distance*3,90,300):return 0
	var reserves:=Brain.food_budget(w,a,E.counts(w,owner(a)),E.GOODS)
	if not box.has_point(here) or distance<=1:
		if distance>12 and not Brain.travel_ready(w,a,reserves,distance):return prepare_trip(w,a,distance,budget,budgets)
		if urban_access(w,a,row):return 5
		return 0
	# Late in the day, remain in the actual household rather than leave
	# for another elective project. Approach a willing co-resident only
	# through normal movement. The existing hourly family transaction
	# alone can settle mutual contact, its two labor budgets and birth.
	if until>90:return 0
	if reserves.food+35.0-a.hunger<12.0 or reserves.water+30.0-a.thirst<12.0:return 0
	var Family=load("res://runtime/ecology/ecology_human_family.gd")
	for uid in occupancy(w,str(home.region)).homes.get(w.pos(home.cell),[]):
		var peer:Dictionary=w.animals.get(uid,{})
		if peer.is_empty() or peer.uid==a.uid or peer.gender==a.gender or peer.human_mind.home!=home or not box.has_point(w.pos(peer.cell)):continue
		if not Family.adult_ready(w,a) or not Family.adult_ready(w,peer) or w.Courtship.related(a,peer) or not w.Tribes.Traits.willing(a,peer,"social") or not w.Tribes.Traits.willing(peer,a,"social"):continue
		if w.distance(here,w.pos(peer.cell))>2 and approach_site(w,a,w.pos(peer.cell),12):return 5
	a.activity="rest";a.target=""
	return 5

# Same ordered household/public infrastructure decisions for detailed
# and archived residents. A failed branch never reserves time; hunger,
# thirst and active contracts keep their original higher priority.
# The caller settles the active resident. A successful exchange, lesson
# or household transfer also occupies exactly one interval of the peer.
static func settle_work(w,budgets:Dictionary,a:Dictionary,minutes:int=5,before:int=-1)->void:
	# Moving and staged production may have already spent the interval.
	var left:int=budgets[a.uid]
	if before<0:before=left
	if left==before:budgets[a.uid]=before-minutes
	a.human_due=maxi(int(a.human_due),w.minute+before-int(budgets[a.uid]))
	preload("res://runtime/ecology/ecology_needs.gd").normalize(a)
	if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(a.uid)

static func pay_peer(w,budgets:Variant,uid:String)->void:
	if budgets!=null:settle_work(w,budgets,w.animals[uid])

static func paid_commercial_work(w,a:Dictionary,budget:int=-1,budgets:Variant=null,requested:String="",quantity:int=1,seller:String="")->int:
	if budget>=0 and (budget<5 or budgets==null):return 0
	var purchase:=Settlement.commercial_exchange(w,a,budgets,requested,quantity,seller)
	if purchase.is_empty():return 0
	pay_peer(w,budgets,purchase.seller)
	return 5

# Shared survival gate for detailed and remote residents. It measures
# actual food/water stock and physiological need, never a virtual ration.
static func provision_deficit(w,a:Dictionary)->Dictionary:
	if a.hunger<20 and a.thirst<20:return {}
	var reserve:=Brain.food_budget(w,a,E.counts(w,owner(a)),E.GOODS)
	return {"food":a.hunger>=20 and reserve.food<20.0,"water":a.thirst>=20 and reserve.water<5.0}
static func provision_blocked(w,a:Dictionary)->bool:
	var need:=provision_deficit(w,a)
	return need.get("food",false) or need.get("water",false)
# The detached owner already settles peer trades against both time budgets.
static func seek_supply(w,a:Dictionary,need:String,peer_trade:bool)->bool:
	var thirst:=need=="water"
	var bag:=E.counts(w,owner(a))
	var food:=Brain.bag_food(w,bag,E.GOODS,thirst,a)
	if Settlement.need_gain(w,a,food,thirst) and consume(w,a,food):return true
	if peer_trade and consume(w,a,Settlement.buy_need(w,a,thirst)):return true
	if retail_need(w,a,thirst):return true
	if thirst:
		if water_source(w,a,false) or a.thirst>=65 and consume(w,a,food):return true
		return a.hunger>=35 and (consume(w,a,Brain.bag_food(w,bag,E.GOODS,false,a)) or food_source(w,a))
	if food_source(w,a):return true
	return a.thirst>=30 and (consume(w,a,Brain.bag_food(w,bag,E.GOODS,true,a)) or water_source(w,a,false))

static func provision_work(w,a:Dictionary,need:Dictionary={})->bool:
	if need.is_empty():need=provision_deficit(w,a)
	if need.get("water",false) and water_source(w,a,false):return true
	if need.get("food",false):
		var stock:=E.counts(w,owner(a))
		var item:=Brain.bag_food(w,stock,E.GOODS,false,a)
		if consume(w,a,item):return true
		if food_within(w,a,48,true):return true
		if food_source(w,a):return true
	return false

# Resolve a witnessed loss against the current cell before spending anything.
# The memory is a hint, never a claim on a site, item or worker.
static func maintenance(w,a:Dictionary,bag:Dictionary,budget:int,budgets:Variant)->int:
	var region:String=str(w.get_meta("region_id","local"))
	var B=w.Entities.Buildings
	var history:Array=a.human_mind.memories
	for i in range(history.size()-1,-1,-1):
		var m:Dictionary=history[i]
		if m.region!=region or not (m.task.begins_with("lost:") or m.task.begins_with("worn:")):continue
		if not work_horizon(w,a,5):return 0
		var fields:PackedStringArray=m.task.split(":")
		if fields.size()!=4 or not B.TYPES.has(fields[1]) or not fields[2].is_valid_int() or not fields[3].is_valid_int():continue
		var item:String=fields[1]
		var p:=Vector2i(int(fields[2]),int(fields[3]))
		var here:Vector2i=w.pos(a.cell)
		var distance:int=w.distance(here,p)
		if not w.inside(p) or distance>24 or B.actor_upper(w,owner(a)):continue
		var site:Dictionary=B.layer_at(w,p,B.layer(item))
		var rebuild:bool=fields[0]=="lost"
		if rebuild:
			if not site.is_empty():history.remove_at(i);continue
			item=Brain.station_kit(item,Settlement.free_stock(w,a,bag),B.TYPES)
			if not B.safe_cell(w,p,item):continue
		elif B.type_of(site)!=item or site.building.get("builder","")!=owner(a) or int(site.building.hp)*2>int(B.TYPES[item].hp):
			history.remove_at(i);continue
		var paid:=restore_site(w,a,item,p,site,bag,budget,budgets)
		if paid>0:
			if rebuild and B.type_of(B.layer_at(w,p,B.layer(item)))==item or not rebuild and int(site.building.hp)*2>int(B.TYPES[item].hp):history.erase(m)
			return paid
	return 0

# Callers establish ownership and choose a legal site. Private and public
# jobs then pay for the same material, approach and operation.
static func restore_site(w,a:Dictionary,item:String,p:Vector2i,site:Dictionary,bag:Dictionary,budget:int,budgets:Variant,survey:Dictionary={},local_only:bool=false)->int:
	var B=w.Entities.Buildings
	var rebuild:=site.is_empty()
	var public_job:=survey.has("room")
	var material:String=item if rebuild else B.TYPES[item].get("salvage","")
	if budget>=0 and budget<5 or material=="":return 0
	if not rebuild and (site.building.has("production_job") or station_busy(w,a,site.id)):return 0
	var held:=Settlement.committed_stock(a,material,w.minute)
	if int(bag.get(material,0))<=held:
		return 0 if local_only else obtain(w,a,material,budget,budgets,1,survey)
	var here:Vector2i=w.pos(a.cell)
	var distance:int=w.distance(here,p)
	var near:bool=distance<=1 and (distance>0 or B.layer(item)!=2) if rebuild else B.near(w,site,here)
	if public_job and rebuild:near=near and survey.box.grow(-1).has_point(here)
	if not near:
		if local_only:return 0
		if not Brain.travel_ready(w,a,Brain.food_budget(w,a,bag,E.GOODS),distance):return prepare_trip(w,a,distance,budget,budgets)
		if public_job and urban_access(w,a,survey.room):return 5
		return 5 if approach_site(w,a,p,48 if public_job else 24) else 0
	var done:bool=B.place(w,a,item,p,here,false,owner(a),public_job) if rebuild else B.operate(w,a,site,here,"repair",owner(a))
	if not done:return 0
	var action:String=("public_replace:" if public_job else "place:") if rebuild else ("utility_repair:" if public_job else "repair:")
	receipt(w,a,action+item,true)
	return 5

static func livelihood_work(w,a:Dictionary,budget:int=-1,budgets:Variant=null)->int:
	if budget>=0 and budget<5 or not Settlement.eligible(w,a):return 0
	var duration:=homecoming(w,a,budget,budgets)
	if duration>0:return duration
	var reserve:=Brain.food_budget(w,a,E.counts(w,owner(a)),E.GOODS)
	# A real installed investment must not depend on an hourly solar
	# deficit or an arbitrary pantry window. The actual funded recipe,
	# travel/heat, predicted needs and remaining labor authorize each step.
	var survey:Dictionary={}
	duration=utility_work(w,a,budget,budgets,true,survey)
	if duration>0:return duration
	duration=funded_industry(w,a,budget,budgets,survey)
	if duration>0:return duration
	# Proactive real food exchange before discretionary commercial work.
	# The remote caller supplies both residents' finite labor budgets.
	if reserve.food<20.0 or reserve.water<5.0:
		var purchased:=Settlement.need_exchange(w,a,reserve.water<5.0,budgets)
		if not purchased.is_empty():
			pay_peer(w,budgets,purchased.uid)
			return 5
	# Use the existing physical shelf transaction for both native and archived work.
	if reserve.food>=20.0 and reserve.water>=5.0 and retail_production(w,a):return 5
	# Score only feasible goals using this decision's inventory and survey.
	var choices:Dictionary={}
	var mind:Dictionary=a.human_mind
	var supplied:bool=reserve.food>=20.0 and reserve.water>=5.0
	if supplied and survey.has("room") and (not survey.sites.is_empty() or not survey.missing.is_empty()):
		choices.utility=4.0+float(mind.traits.industry)*3.0
	if Settlement.unassigned(a):
		if not mind.get("crops",[]).is_empty():choices.harvest=4.0+maxf(0.0,20.0-reserve.food)
		if not mind.home.is_empty():
			if reserve.food<30.0 or reserve.water<30.0:choices.ration=5.0+maxf(0.0,20.0-minf(reserve.water,reserve.food))
			choices.pantry=3.0+maxf(0.0,20.0-reserve.food)+float(a.hunger)*0.1
			if a.hunger<25 and a.thirst<20:
				choices.water=2.0+maxf(0.0,15.0-reserve.water)+float(a.thirst)*0.2
				choices.orchard=2.0+float(mind.traits.industry)*4.0
	var priority:Array=choices.keys()
	priority.sort_custom(func(x,y):return choices[x]>choices[y] if choices[x]!=choices[y] else x<y)
	for choice in priority:
		match choice:
			"ration":duration=pantry_craft(w,a,budget,reserve)
			"orchard":duration=orchard_work(w,a,budget)
			"harvest":duration=5 if farm(w,a) else 0
			"pantry":duration=5 if pantry_work(w,a,reserve) else 0
			"water":duration=household_water_work(w,a,budget)
			"utility":duration=utility_work(w,a,budget,budgets,false,survey)
		if duration>0:return duration
	return 0

static func pantry_craft(w,a:Dictionary,budget:int=-1,reserve:Dictionary={})->int:
	if not Settlement.eligible(w,a) or a.human_mind.home.is_empty() or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return 0
	var stock:=E.counts(w,owner(a))
	if reserve.is_empty():reserve=Brain.food_budget(w,a,stock,E.GOODS)
	if reserve.food>=30.0 and reserve.water>=30.0:return 0
	var candidates:Array=[]
	for recipe_id in ["fruit_drink","cooked_fruit","fruit_salad","dried_fruit"]:
		var r:Dictionary=E.RECIPES[recipe_id]
		if int(stock.get(r.out,0))>=2:continue
		var ready:=true
		for item in r["in"]:
			if int(stock.get(item,0))<int(r["in"][item]):ready=false;break
		if not ready:continue
		var cost:=Brain.food_budget(w,a,r["in"],E.GOODS)
		var benefit:=Brain.food_budget(w,a,{r.out:r.quantity},E.GOODS)
		# Respect both actual supplies; do not trade away needed hydration
		# for food unless the existing reserve covers the lost water.
		if reserve.water+benefit.water-cost.water<minf(reserve.water,15.0):continue
		var gain:float=benefit.food-cost.food+maxf(0.0,30.0-reserve.water)/30.0*(benefit.water-cost.water)
		if gain>0:candidates.append({"recipe":recipe_id,"score":gain/float(r.minutes)})
	candidates.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.recipe<y.recipe)
	for row in candidates:
		var duration:=paid_craft(w,a,row.recipe,budget)
		if duration>0:return duration
	return 0

static func pantry_work(w,a:Dictionary,reserve:Dictionary={})->bool:
	if not Settlement.eligible(w,a) or a.human_mind.home.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return false
	if reserve.is_empty():reserve=Brain.food_budget(w,a,E.counts(w,owner(a)),E.GOODS)
	# Reserve half a real basal day, not a fixed number of berries.
	var goal:float=w.Profiles.Size.DAILY_MEALS*w.Profiles.Size.MEAL_HUNGER*0.5
	if reserve.food>=goal*0.4 and a.hunger<20 and a.thirst<20:
		if farm(w,a,true):return true
	if reserve.food>=goal:return false
	if food_within(w,a,16,true):return true
	return food_within(w,a,32,true)

static func water_source(w,a:Dictionary,fill:bool,natural_only:bool=false)->bool:
	var query:Dictionary={"resident_supply":true} if w.has_method("advance_realtime") and w.get_meta("exact_human_route_context",true) else {}
	for radius in ([24,48,128] if natural_only else [24,64,128] if fill else [24,64,128,w.map_width+w.map_height] if a.thirst>=75 else [24,64,128]):
		if water_within(w,a,fill,radius,natural_only,query):return true
	return false
static func household_access(w,a:Dictionary,r:Dictionary)->bool:
	var title:String=r.building.get("builder","")
	if title==owner(a) or title=="trainer:public_works":return true
	if not title.begins_with(PREFIX):return false
	var peer:Dictionary=load("res://runtime/ecology/ecology_human_family.gd").lookup(w,title.trim_prefix(PREFIX))
	return not peer.is_empty() and peer.alive and Settlement.same_household(w,a,peer)

static func can_pump(w,a:Dictionary,r:Dictionary,amount:int)->bool:
	var B=w.Entities.Buildings
	if not B.TYPES.get(B.type_of(r),{}).get("well",false) or not B.same_level(w,r,owner(a)) or not household_access(w,a,r):return false
	return int(B.spring_source(w,w.pos(r.cell)).get("stock",0))>=amount and B.network_room(B.network_stores(w,r))>=amount

static func water_within(w,a:Dictionary,fill:bool,radius:int,natural_only:bool=false,query:Dictionary={})->bool:
	var here:Vector2i=w.pos(a.cell);var who:=owner(a);var B=w.Entities.Buildings
	var fixtures:Array=[]
	for id in ([] if natural_only else w.indexed_resource_ids("structure",here,mini(radius,32))):
		var r:Dictionary=w.resources[id]
		var d:int=w.distance(here,w.pos(r.cell))
		if d>mini(radius,32) or B.upper(r) or B.water_capacity(B.type_of(r))<=0:continue
		var shortage:int=(5 if fill else 1)-B.network_water(w,r)
		if shortage>0 and not can_pump(w,a,r,shortage):continue
		fixtures.append({"uid":id,"distance":maxi(0,d-1)+int(shortage>0),"pump":shortage>0})
	var options:Array=[]
	for q in w.indexed_banks(here,radius):
		if not w.walkable(q) or w.distance(here,q)>radius or w.FoodSearch.rejected(w,a,"",q):continue
		for d in w.DIRS:
			var source:Vector2i=q+d
			if not w.Entities.potable_at(w,source):continue
			if w.Entities.Basins.at(w,source).get("stock",0)<(5 if fill else 1):continue
			options.append({"stand":q,"source":source,"distance":w.distance(here,q)});break
	for id in w.indexed_resource_ids("spring",here,radius):
		var r:Dictionary=w.resources[id]
		if r.stock<(5 if fill else 1):continue
		var source:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var q:Vector2i=source+d
			if w.walkable(q) and w.distance(here,q)<=radius and not w.FoodSearch.rejected(w,a,id,q):options.append({"stand":q,"source":source,"distance":w.distance(here,q)})
	options.sort_custom(func(x,y):return x.distance<y.distance)
	# Preserve the bounded natural search, and rank both source types
	# on walking distance to contact instead of privileging buildings.
	var candidates:Array=options.slice(0,6)+fixtures
	candidates.sort_custom(func(x,y):return x.distance<y.distance)
	for q in candidates:
		if q.has("uid"):
			var r:Dictionary=w.resources[q.uid]
			var p:Vector2i=w.pos(r.cell)
			if B.near(w,r,here):
				if B.operate(w,a,r,here,"water_pump" if q.pump else "water_fill" if fill else "water_drink",who):
					receipt(w,a,"pump" if q.pump else "fill" if fill else "drink",true);return true
			elif approach_site(w,a,p,radius,query):return true
			continue
		if w.distance(here,q.source)<=1:
			var ok:bool=E.fill_canteen(w,here,q.source,who) if fill else S.drink(w,a,here,q.source,who)
			if ok:
				if not fill:w.FoodSearch.fulfilled(a,true);w.FoodSearch.remember(w,a,"water",q.source)
				a.activity="drink" if not fill else "observe";receipt(w,a,"fill" if fill else "drink",true);return true
		elif move_to(w,a,q.stand,radius,null,query):return true
		else:w.FoodSearch.reject(w,a,"",q.stand,"human_water_route")
	return false
static func consume(w,a:Dictionary,id:String)->bool:
	if id=="":return false
	var quantity:=1
	# A five-minute food action represents a meal, not one nutritional
	# unit. Keep the same original bag, actual per-unit nutrition and
	# physiological meal cap in both detailed and dormant execution.
	if w.Entities.Berries.wild_food(id) and not E.usable(id) and (a.hunger>0 or a.thirst>0):
		var profile:Dictionary=w.Profiles.get_profile(a)
		var row:Dictionary=w.Entities.Berries.rows()[id]
		var demand:float=w.Profiles.Size.food_demand(a,profile)
		var food:float=w.Profiles.Size.food_satiation(a,1,float(row.nutrition),profile,demand)
		var water:float=float(row.hydration)/demand
		var portions:int=maxi(1,maxi(ceili(minf(float(a.hunger),w.Profiles.Size.MEAL_HUNGER)/maxf(food,0.001)),ceili(minf(float(a.thirst),30.0)/water) if water>0.0 else 0))
		var bag=w.Trainer.bag(w,owner(a))
		if bag==null:return false
		quantity=mini(bag.quantity(id),portions)
	var ok:bool=E.use_item(w,a,id,owner(a)) if E.usable(id) else S.eat(w,a,id,owner(a),quantity)
	if ok:
		a.activity="drink" if E.GOODS.get(id,{}).get("use",{}).get("thirst",0)>30 else "eat_seed"
		receipt(w,a,"consume:"+id,true)
	return ok
## Underground human tasks use the same bag/needs and native cave motor.
## No surface resource lookup is valid for a cave-local cell.
static func cave_execute(w,a:Dictionary)->void:
	if w.biology_pending() or w.get_meta("direct_control_uid","")==a.uid or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="" or w.minute<int(a.human_due):return
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or u.has("local_point"):return
	var c:Dictionary=w.caves.get(u.cave,{})
	if c.is_empty():return
	var bag:=E.counts(w,owner(a));var need:=Brain.need_goal(a)
	a.human_due=w.minute+5
	if need!="":
		var food:=Brain.bag_food(w,bag,E.GOODS,need=="water",a)
		if need=="food" and consume(w,a,food):return
		if need=="water":
			if E.GOODS.get(food,{}).get("use",{}).get("thirst",0)>0 and consume(w,a,food):return
			if w.Caves.seep_drink(w,a,c):return
			if consume(w,a,food):return
	else:
		var mode:=Brain.rest_goal(a,a.human_mind.get("rest_mode",""),w.Vitals.percent(a))
		a.human_mind.rest_mode=mode
		if mode!="":rest_here(w,a,mode=="sleep");return
	var here:Vector2i=w.pos(u.cell);var options:Array=[]
	for i in range(c.portals.size()):
		var e:Dictionary=c.portals[i]
		if e.get("aquatic",false) or not e.open or float(e.width)<w.Caves.required_width(a):continue
		var route:Array=w.Caves.actor_path(w,c,a,here,w.pos(e.inside))
		if not route.is_empty():options.append({"index":i,"route":route})
	options.sort_custom(func(x,y):return x.route.size()<y.route.size())
	for q in options:
		var e:Dictionary=c.portals[q.index]
		if here==w.pos(e.inside):
			if w.Caves.leave(w,a,q.index):return
		else:
			w.Caves.request_move(w,a,w.pos(e.inside))
			if u.has("motion"):return
static func rest_action(w,a:Dictionary,sleeping:bool)->bool:
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var site:Dictionary=B.furniture_at(w,a)
	var factor:float=B.sleep_bonus(site) if sleeping else B.rest_bonus(site)
	if factor<=1.0 and a.energy>=8:
		var choices:Array=[]
		for id in w.indexed_resource_ids("structure",here,12):
			var r:Dictionary=w.resources[id]
			var bonus:float=B.sleep_bonus(r) if sleeping else B.rest_bonus(r)
			if bonus>1.0:choices.append({"p":w.pos(r.cell),"upper":B.upper(r),"score":w.distance(here,w.pos(r.cell))/bonus})
		choices.sort_custom(func(x,y):return x.score<y.score)
		for q in choices.slice(0,3):
			if q.upper:
				if B.navigate_upper(w,a,q.p):return true
			elif B.deck_supported(w,a):
				if B.navigate_upper(w,a,q.p,true):return true
			elif move_to(w,a,q.p):return true
	rest_here(w,a,sleeping)
	w.Vitals.recover(w,a)
	return true
static func rest_here(w,a:Dictionary,sleeping:bool)->void:
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var underground:bool=a.has("underground")
	var site:Dictionary={} if underground else B.furniture_at(w,a)
	var factor:float=B.sleep_bonus(site) if sleeping else B.rest_bonus(site)
	if sleeping:
		var bed:=E.equipped(w,a.human_equipment,"camp",owner(a))
		if not bed.is_empty() and factor<float(bed.sleep_bonus):
			factor=float(bed.sleep_bonus)
			E.damage(w,a.human_equipment,bed.id,1,owner(a))
		if not underground and B.indoor(w,here):factor=maxf(factor,1.15)
	a.activity="sleep" if sleeping else "rest";a.target=""
	w.Vitals.restore_energy(a,(1.5 if sleeping else 0.75)*factor,sleeping)
	if sleeping:a.sleep_pressure=maxf(0.0,float(a.sleep_pressure)-1.6*(factor-1.0))
static func camp_tick(w,a:Dictionary)->void:
	if not a.alive or a.hp<=0 or not a.has("human_equipment"):return
	var who:=owner(a)
	if E.torch_lit(w,a.human_equipment,a,a.has("underground"),w.minute-5,who):
		var torch:=E.equipped(w,a.human_equipment,"offhand",who)
		E.damage(w,a.human_equipment,torch.id,1,who)
static func boots_factor(w,a:Dictionary)->float:
	if not a.has("human_equipment"):return 1.0
	var B=w.Entities.Buildings
	var terrain:float=1.0 if a.has("underground") or B.deck_supported(w,a) else B.surface_cost(w,w.pos(a.cell))
	return float(E.equipped(w,a.human_equipment,"feet",owner(a)).get("move_cost",1.0))*terrain
static func boots_step(w,a:Dictionary)->void:
	if not a.has("human_equipment"):return
	var boots:=E.equipped(w,a.human_equipment,"feet",owner(a))
	if not boots.is_empty():E.damage(w,a.human_equipment,boots.id,1,owner(a))
# Tend existing edible plants, including wild orchards near a home.
# No ownership claim, free crop, new timer, or invented irrigation water.
# One existing hourly maintenance opportunity. A shared reservoir is
# real building stock, never an invented household inventory.
static func household_water_work(w,a:Dictionary,budget:int=-1)->int:
	if (budget>=0 and budget<5) or not Settlement.eligible(w,a) or a.hunger>=25 or a.thirst>=20 or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return 0
	var home:Dictionary=a.human_mind.home
	if home.is_empty() or home.region!=str(w.get_meta("region_id","local")):return 0
	var here:Vector2i=w.pos(a.cell);var center:Vector2i=w.pos(home.cell)
	var B=w.Entities.Buildings;var who:=owner(a);var bag:=E.counts(w,who);var sites:Array=[]
	var distance:int=w.distance(here,center)
	var bottles:int=int(bag.get("ECO_CANTEEN_FULL",0))
	# A remote resident can manufacture a portable water container where
	# it actually finds material, not only within twelve cells of home.
	if distance>12 and bottles<=0 and int(bag.get("ECO_CANTEEN",0))<=0:
		return supply_project(w,a,"ECO_CANTEEN",budget)
	if distance>12 and bottles<=0:return 5 if water_source(w,a,true,true) else 0
	for id in w.indexed_resource_ids("structure",center,8):
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell)
		if B.upper(r) or not B.live(w,r) or B.water_capacity(B.type_of(r))<=0 or w.distance(center,p)>8:continue
		if not household_access(w,a,r):continue
		sites.append(r)
	sites.sort_custom(func(x,y):return w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)) if x.cell!=y.cell else x.id<y.id)
	if not sites.is_empty():
		# A full canteen must not be sourced from the same empty reservoir.
		var r:Dictionary=sites[0]
		if B.network_water(w,r)>=10:return 0
		for pump in B.network_stores(w,r):
			if not can_pump(w,a,pump,1):continue
			if B.near(w,pump,here):
				if B.operate(w,a,pump,here,"water_pump",who):
					receipt(w,a,"pump",true);return 5
			elif w.distance(here,w.pos(pump.cell))<=24 and approach_site(w,a,w.pos(pump.cell),24):return 5
		if int(bag.get("ECO_CANTEEN_FULL",0))>0:
			if not B.near(w,r,here):return 5 if approach_site(w,a,w.pos(r.cell),maxi(24,w.distance(here,w.pos(r.cell))+1)) else 0
			if not B.operate(w,a,r,here,"water_store",who):return 0
			S.spend(a,0.5);receipt(w,a,"household_water_store",true);return 5
		if int(bag.get("ECO_CANTEEN",0))>0:return 5 if water_source(w,a,true,true) else 0
		return supply_project(w,a,"ECO_CANTEEN",budget)
	# Build rain collectors only on real exposed soil. No weather is
	# created; the existing precipitation settlement fills the structure.
	var item:="ECO_BUILD_RAIN_COLLECTOR"
	var step:=Settlement.next_step(w,a,item,{},24)
	# A completed barrel or its immediately craftable kit is a legitimate
	# alternative to waiting for missing cloth. Both use the same real water network.
	var barrel:=Settlement.next_step(w,a,"ECO_BUILD_BARREL",{},24)
	if step.kind not in ["ready","craft"] and (barrel.kind=="ready" or barrel.kind=="craft" and barrel.item=="ECO_BUILD_BARREL"):
		item="ECO_BUILD_BARREL";step=barrel
	if distance>12:
		# Assemble the portable kit where real materials are available.
		# Only transport the completed kit toward home; avoid commuting
		# back empty-handed and then leaving again for each ingredient.
		if step.kind!="ready":return supply_step(w,a,step,budget)
		if not Brain.travel_ready(w,a,Brain.food_budget(w,a,bag,E.GOODS),distance):return 0
		return 5 if approach_site(w,a,center,distance+8) else 0
	if step.kind=="ready":
		var spots:Array=[]
		for radius in [4,8]:
			for y in range(-radius,radius+1):
				for x in range(-radius,radius+1):
					var p:=center+Vector2i(x,y)
					if w.distance(center,p)>radius or not B.safe_cell(w,p,item):continue
					if item=="ECO_BUILD_RAIN_COLLECTOR" and (not B.layer_at(w,p,0).is_empty() or w.Entities.soil_at(w,p).is_empty()):continue
					spots.append(p)
			if not spots.is_empty():break
		spots.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
		for p in spots.slice(0,6):
			if w.distance(here,p)==1:
				if B.place(w,a,item,p,here,false,who):receipt(w,a,"household_water_build",true);return 5
			elif approach_site(w,a,p,16):return 5
	else:return supply_step(w,a,step,budget)
	return 0

static func orchard_work(w,a:Dictionary,budget:int=-1)->int:
	if budget>=0 and budget<5 or not Settlement.eligible(w,a) or a.hunger>=25 or a.thirst>=20 or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return 0
	var mind:Dictionary=a.human_mind;var region:String=str(w.get_meta("region_id","local"));var home:Dictionary=mind.home
	if home.is_empty() or home.region!=region:return 0
	var here:Vector2i=w.pos(a.cell);var center:Vector2i=w.pos(home.cell)
	var berries=w.Entities.Berries;var options:Array=[]
	for id in w.indexed_resource_ids("shrub",here,16):
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell)
		if w.distance(here,p)>16 or not berries.is_plant(r) or r.environment.health<=0:continue
		var crop:String=berries.id_of(r)
		var commercial:bool=berries.apricorn(crop) and (mind.aim in CAREER_BALLS or not w.Trainer.team(w,owner(a)).is_empty() or mind.memories.any(func(m):return m.ok and m.region==region and m.task=="sold:"+crop and w.minute-int(m.minute)<=1440))
		if not berries.wild_food(crop) and not commercial:continue
		if not commercial and w.distance(center,p)>8 and (mind.get("crop_region",region)!=region or id not in mind.get("crops",[])):continue
		var soil:Dictionary=w.Entities.soil_at(w,p)
		if soil.is_empty() or soil.moisture>40:continue
		options.append({"uid":id,"distance":w.distance(here,p),"moisture":soil.moisture})
	if options.is_empty():return 0
	options.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.uid<y.uid)
	var bag:=E.counts(w,owner(a))
	if bag.get("ECO_CANTEEN_FULL",0)>0:
		for opt in options.slice(0,4):
			var r:Dictionary=w.resources[opt.uid]
			if opt.distance>1:
				if approach_site(w,a,w.pos(r.cell),17):return 5
			elif berries.tend(w,r,here,a,true,owner(a)):
				receipt(w,a,"farm_water",true);return 5
		return 0
	if bag.get("ECO_CANTEEN",0)>0:return 5 if water_source(w,a,true) else 0
	var step:=Settlement.next_step(w,a,"ECO_CANTEEN",{},24)
	if step.kind=="craft" and step.station=="":return paid_craft(w,a,step.recipe,budget)
	if step.kind=="collect":return 5 if collect(w,a,step.item) else 0
	return 0

static func farm(w,a:Dictionary,staple_only:bool=false)->bool:
	var mind:Dictionary=a.human_mind;var who:=owner(a);var bag:=E.counts(w,who)
	var here:Vector2i=w.pos(a.cell);var berries=w.Entities.Berries
	var region:String=str(w.get_meta("region_id","local"))
	# Coordinate-named crops in another region are not this farmer's plants.
	if mind.get("crop_region",region)!=region:mind.crops=[]
	mind.crop_region=region
	var crops:Array=mind.get("crops",[])
	crops=crops.filter(func(id):return berries.is_plant(w.resources.get(id,{})) and w.resources[id].environment.health>0)
	mind.crops=crops
	var food:int=Brain.food_stock(w,bag,E.GOODS)
	var reserve:=Brain.food_budget(w,a,bag,E.GOODS)
	var staple_goal:float=w.Profiles.Size.DAILY_MEALS*w.Profiles.Size.MEAL_HUNGER*0.5
	var native_bag=w.Trainer.bag(w,who)
	if native_bag==null:return false
	for id in crops:
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell)
		var soil:Dictionary=w.Entities.soil_at(w,p)
		var crop:String=berries.id_of(r)
		if staple_only and not berries.wild_food(crop):continue
		var limit:int=8
		# Recover actual loose harvests before cutting another ripe fruit.
		# The pile is shared with the ecology and can be taken by other actors.
		for drop_id in w.indexed_resource_ids("berry",p,2):
			var pile:Dictionary=w.resources[drop_id]
			var output:String=berries.id_of(pile)
			if pile.get("source","")!=id or pile.stock<=0 or native_bag.capacity(output)<=native_bag.quantity(output) or a.energy<1.0:continue
			if w.distance(here,w.pos(pile.cell))<=1:
				var take:int=mini(berries.STACK,native_bag.capacity(output)-native_bag.quantity(output))
				if berries.wild_food(output):
					var unit:float=Brain.food_budget(w,a,{output:1},E.GOODS).food
					take=mini(take,ceili(maxf(0.0,staple_goal-reserve.food)/maxf(0.001,unit)))
				if take>0 and berries.pickup(w,pile,here,who,take)>0:
					S.spend(a,1.0);receipt(w,a,"farm_pickup",true);return true
			elif approach_site(w,a,w.pos(pile.cell)):return true
		if r.environment.products.fruit>0 and (reserve.food<staple_goal if berries.wild_food(crop) else int(bag.get(crop,0))<limit):
			var output:String=berries.harvest_id(r)
			var count:int=mini(berries.STACK,native_bag.capacity(output)-native_bag.quantity(output)) if berries.wild_food(crop) else mini(3,native_bag.capacity(output)-native_bag.quantity(output))
			if berries.wild_food(crop):
				var unit:float=Brain.food_budget(w,a,{output:1},E.GOODS).food
				count=mini(count,ceili(maxf(0.0,staple_goal-reserve.food)/maxf(0.001,unit)))
			if count>0 and a.energy>=1.0:
				if w.distance(here,p)<=1:
					var drop:String=berries.harvest(w,r,here,who,count)
					if drop!="":
						var received:int=berries.pickup(w,w.resources[drop],here,who,count)
						S.spend(a,1.0);receipt(w,a,"farm_harvest" if received>0 else "farm_pickup_pending",true);return true
				elif approach_site(w,a,p):return true
		if soil.is_empty():continue
		if soil.moisture<30 and w.has_method("advance_realtime") and w.distance(here,p)<=1:
			var skill=preload("res://runtime/ecology/ecology_skill_work.gd")
			for uid in w.Trainer.team(w,who):
				var partner:Dictionary=w.animals.get(uid,{})
				if partner.is_empty() or w.Trainer.contained(partner) or not w.Trainer.contact(w,who,here,partner,2) or not w.Tribes.Traits.willing(partner,a,"social"):continue
				if skill.irrigate(w,partner,id):
					receipt(w,a,"farm_water",true);return true
		var water:bool=soil.moisture<=55 and bag.get("ECO_CANTEEN_FULL",0)>0 and a.thirst<20
		var compost:bool=soil.fertility<=65 and bag.get("ECO_COMPOST",0)>0
		if (water or compost) and r.environment.health>0:
			if w.distance(here,p)>1:
				if approach_site(w,a,p):return true
			elif berries.tend(w,r,here,a,water,who):
				receipt(w,a,"farm_water" if water else "farm_compost",true);return true
	if crops.size()>=(8 if staple_only else 4) or food<2 or a.energy<55 or a.hunger>=25 or a.thirst>=25:return false
	if not crops.is_empty() and not mind.home.is_empty() and mind.home.region==region and w.distance(here,w.pos(mind.home.cell))>8 and not crops.any(func(id):return w.distance(here,w.pos(w.resources[id].cell))<=8):return false
	# Seeds and apricorns use the same physical crop owner as ordinary food.
	# Prioritize scarce nonfood varieties while actual staple reserves suffice.
	var seeds:Array=[]
	for item in bag:
		if not berries.plantable(item) or int(bag[item])-Settlement.committed_stock(a,item,w.minute)<(2 if berries.wild_food(item) else 1):continue
		if staple_only and (not berries.wild_food(item) or reserve.food-Brain.food_budget(w,a,{item:1},E.GOODS).food<staple_goal*0.25):continue
		var variety:String=berries.crop_id(item)
		if not berries.wild_food(variety) and crops.any(func(id):return berries.id_of(w.resources[id])==variety):continue
		seeds.append(item)
	seeds.sort_custom(func(x,y):
		if staple_only:
			var nx:float=berries.rows()[x].nutrition;var ny:float=berries.rows()[y].nutrition
			return nx>ny if nx!=ny else x<y
		return not berries.wild_food(x) if berries.wild_food(x)!=berries.wild_food(y) else x<y)
	for item in seeds:
		for d in w.DIRS:
			var p:Vector2i=here+d
			if not berries.can_plant(w,item,p):continue
			if berries.plant_selected(w,item,here,p,who):
				S.spend(a,2);crops.append(w.resource_at(p));receipt(w,a,"farm_sow",true);return true
	# Buildings may occupy every adjacent square. Search a bounded local
	# ring, then walk normally to the first legal cultivation site.
	if staple_only and not seeds.is_empty() and not mind.memories.any(func(m):return m.task=="farm_site" and not m.ok and m.minute+60>w.minute):
		var seed:String=seeds[0]
		for radius in [2,3,4,5,6]:
			for dx in range(-radius,radius+1):
				var dy:int=radius-absi(dx)
				for sign_y in ([1] if dy==0 else [1,-1]):
					var p:=here+Vector2i(dx,dy*sign_y)
					if not w.inside(p) or not berries.can_plant(w,seed,p):continue
					if approach_site(w,a,p,8):return true
		Brain.remember(mind,"farm_site",false,region,w.minute)
	return false
static func craft_duration(w,a:Dictionary,recipe:String)->int:
	var duration:=E.station_duration(w,w.pos(a.cell),E.RECIPES[recipe],owner(a))
	return maxi(5,ceili(float(duration)*Brain.craft_efficiency(a.human_mind,recipe)))

static func study(w,a:Dictionary)->bool:
	return not study_offer(w,a).is_empty()

static func lesson_available(w,a:Dictionary)->bool:
	return not a.is_empty() and Settlement.eligible(w,a) and Settlement.time_available(w,a)

static func teach_idle_peer(w,a:Dictionary,budgets:Variant)->bool:
	if not lesson_available(w,a) or Brain.craft_history(a.human_mind).is_empty():return false
	for uid in Settlement.contacts(w,w.pos(a.cell)):
		if uid==a.uid or budgets!=null and int(budgets.get(uid,0))<5:continue
		var peer:Dictionary=w.animals.get(uid,{})
		if not lesson_available(w,peer) or not peer.human_mind.has("idle_review"):continue
		if not study_offer(w,peer,budgets,"",a.uid).is_empty():
			pay_peer(w,budgets,uid)
			return true
	return false

static func study_offer(w,a:Dictionary,paid_teachers:Variant=null,mentor:String="",instructor:String="")->Dictionary:
	if not a.human_job.is_empty():return {}
	if mentor!="":
		if w.minute<int(a.human_due) or not Brain.Human.child(a) or int(a.age)<Brain.Human.MATURITY/2 or not ready(w,a) or Brain.need_goal(a)!="" or not load("res://runtime/ecology/ecology_human_family.gd").can_care(w,a,w.animals.get(mentor,{})):return {}
	elif not Settlement.eligible(w,a) or a.human_mind.traits.curiosity<0.55:return {}
	var mind:Dictionary=a.human_mind
	if mind.memories.any(func(m):return m.task.begins_with("lesson:") and int(m.minute)+240>w.minute):return {}
	var here:Vector2i=w.pos(a.cell)
	var learned:Variant=null
	# Existing sparse human trainer registry; check proximity before bags or memories.
	for uid in ([mentor] if mentor!="" else [instructor] if instructor!="" else Settlement.contacts(w,here)):
		if uid==a.uid or paid_teachers!=null and int(paid_teachers.get(uid,0))<5:continue
		var b:Dictionary=w.animals.get(uid,{})
		if not lesson_available(w,b):continue
		if not w.Tribes.Diplomacy.available(w,a,b) or not w.Tribes.Traits.willing(b,a,"social"):continue
		if mentor=="" and not (w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute)):continue
		var taught:=Brain.craft_history(b.human_mind)
		if taught.is_empty():continue
		if learned==null:
			learned=Brain.craft_history(mind)
			for m in mind.memories:
				if m.ok and m.task.begins_with("lesson:"):learned[m.task.trim_prefix("lesson:")]=true
		for recipe in taught:
			if taught[recipe].size()<2 or learned.has(recipe) or not E.RECIPES.has(recipe):continue
			if not S.spend(a,2.0) or not S.spend(b,2.0):return {}
			a.human_mind.erase("idle_review");b.human_mind.erase("idle_review")
			a.human_due=w.minute+15;b.human_due=w.minute+15
			receipt(w,a,"lesson:"+recipe,true)
			w.event("human_craft_mentored",a.uid,{"teacher":uid,"recipe":recipe,"region":str(w.get_meta("region_id","local")),"cell":a.cell.duplicate()})
			return {"teacher":uid,"recipe":recipe}
	return {}
static func train_talent(w,a:Dictionary,talent:String,interval:int=60)->bool:
	# Caller owns its transaction boundary (scene input or native biology).
	if a.get("species_id")!="HUMAN" or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="" or interval not in [60,240]:return false
	var mind:Dictionary=a.human_mind
	if w.minute<int(mind.get("study_due",0)):return false
	var state={"talents":mind.get("talents",{}),"practice_wait":0}
	if not H.train(state,a,talent):return false
	mind.talents=state.talents;mind.study_due=w.minute+interval
	receipt(w,a,"study:"+talent,true);return true
static func negotiate(w,a:Dictionary,budgets:Variant)->bool:
	var group:String=w.Tribes.group_of(w,a.uid)
	for uid in Settlement.contacts(w,w.pos(a.cell)):
		if uid==a.uid or budgets!=null and int(budgets.get(uid,0))<5:continue
		var peer:Dictionary=w.animals.get(uid,{})
		if peer.is_empty() or peer.get("player_avatar",false) or not Settlement.project_ready(w,peer):continue
		var other:String=w.Tribes.group_of(w,uid)
		if group!="" and group==other:continue
		if group!="" and other!="" and (w.tribes[group].leader!=a.uid or w.tribes[other].leader!=uid):continue
		if w.Relations.interaction_attitude(a,uid,w.minute)<0 or w.Relations.interaction_attitude(peer,a.uid,w.minute)<0:continue
		if not w.Tribes.Diplomacy.parley(w,a,peer,5):continue
		if budgets==null:peer.human_due=w.minute+5
		else:pay_peer(w,budgets,uid)
		if group=="" or other=="":w.Tribes.recruit(w,a,peer)
		else:w.Tribes.Diplomacy.autonomous_union(w,a,peer)
		return true
	return false

static func feed_partner(w,a:Dictionary,p:Dictionary,stock:Dictionary,care:bool)->bool:
	if p.is_empty() or p.hp<=0 or a.energy<0.5 or p.has("rt_walk") or p.has("rt_space") or p.has("rt_air") or int(p.get("special_food_minute",-1))==w.minute:return false
	if p.hunger<30 and p.thirst<38 or w.Defense.active(p) or w.duel_of(p.uid)!="":return false
	var who:=owner(a)
	var spare:Dictionary={}
	for id in stock:
		if not w.Entities.Berries.wild_food(id) or w.Entities.Berries.rows()[id].get("forage_only",false):continue
		spare[id]=int(stock[id])-Settlement.committed_stock(a,id,w.minute)
	var item:=Brain.bag_food(w,spare,{},p.thirst>=38,p)
	if item=="":return false
	if Brain.food_budget(w,a,stock,E.GOODS).food<20.0 and (a.hunger>=30 or p.hunger<45 or care and a.human_mind.traits.sociability<0.55):return false
	if not w.Trainer.contained(p) and not w.Trainer.contact(w,who,w.pos(a.cell),p,3):
		return care and approach_site(w,a,w.pos(p.cell),18)
	if not w.Entities.Berries.feed_from_bag(w,item,p.uid,who):return false
	S.spend(a,0.5)
	if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(p.uid)
	receipt(w,a,"service:food" if care else "social:feed",true)
	return true

static func social(w,a:Dictionary,check_team:bool=true)->bool:
	var who:=owner(a);var here:Vector2i=w.pos(a.cell)
	if check_team:
		var stock:=E.counts(w,who)
		for uid in w.Trainer.team(w,who):
			if feed_partner(w,a,w.animals.get(uid,{}),stock,false):return true
	for m in a.human_mind.memories:
		if m.task.begins_with("social:") and int(m.minute)+60>w.minute:return false
	var options:Array=[]
	for b in w.Birds.Life.Perception.candidates(w,a,160.0):
		if a.uid==b.uid or not b.alive or b.is_egg or b.hp<=0 or b.has("underground") or w.distance(here,w.pos(b.cell))>3:continue
		if w.Defense.active(b) or w.duel_of(b.uid)!="":continue
		if b.custody=="wild" and b.species_id!="HUMAN":
			options.append({"uid":b.uid,"score":w.Trainer.willingness(b,who)})
	options.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else x.uid<y.uid)
	for option in options.slice(0,6):
		var b:Dictionary=w.animals[option.uid]
		if not w.Trainer.contact(w,who,here,b,3):continue
		if w.Trainer.willingness(b,who)>=0.65 and E.counts(w,who).get("POKEBALL",0)>0 and w.Trainer.join(w,who,here,b.uid):
			w.Trainer.set_mode(w,who,b.uid,"follow")
			receipt(w,a,"social:join",true);return true
		if w.Trainer.greet(w,who,here,b.uid):receipt(w,a,"social:greet",true);return true
	# Even an empty observation gets a real retry deadline.
	receipt(w,a,"social:observe",false)
	return false
static func place_power(w,a:Dictionary,item:String,anchor:String,donate:bool=false)->bool:
	var B=w.Entities.Buildings
	var r:Dictionary=w.resources.get(anchor,{})
	if not B.live(w,r) or not B.power_connected(r):return false
	var here:Vector2i=w.pos(a.cell)
	var choices:Array=[]
	for d in w.DIRS:
		var p:Vector2i=w.pos(r.cell)+d
		if Settlement.power_site(w,p,item):choices.append(p)
	choices.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	for p in choices:
		if w.distance(here,p)==1:
			if B.place(w,a,item,p,here,false,owner(a),donate):
				receipt(w,a,"place:"+item,true);return true
		elif utility_approach(w,a,p):return true
	return false

static func utility_approach(w,a:Dictionary,p:Vector2i)->bool:
	var distance:int=w.distance(w.pos(a.cell),p)
	if distance>24 and not Brain.travel_ready(w,a,Brain.food_budget(w,a,E.counts(w,owner(a)),E.GOODS),distance):return false
	return approach_site(w,a,p,maxi(24,distance+8))

static func power_step(w,a:Dictionary,step:Dictionary)->bool:
	if step.kind=="place_power":return place_power(w,a,step.item,step.anchor)
	if step.kind!="power_fuel":return false
	var B=w.Entities.Buildings
	var r:Dictionary=w.resources.get(step.uid,{})
	if not B.live(w,r) or B.type_of(r)!=step.item or B.lit(w,r) or Settlement.access_cost(w,a,r)!=0:return false
	var here:Vector2i=w.pos(a.cell)
	if not B.near(w,r,here):return utility_approach(w,a,w.pos(r.cell))
	if station_busy(w,a,r.id):return false
	if not B.operate(w,a,r,here,"fuel",owner(a)):return false
	receipt(w,a,"fuel:"+step.item,true);return true

# Owners operate their own machines using the original building bag and
# configured recipe. Spare workers cannot confiscate another resident's goods.
# Shared physical public facility access. Only open the existing public
# door from contact; no teleport through a locked wall.
static func urban_access(w,a:Dictionary,row:Dictionary)->bool:
	var B=w.Entities.Buildings
	var box:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3]))
	var interior:=box.grow(-1);var here:Vector2i=w.pos(a.cell)
	var door:Vector2i=w.pos(row.door);var d:Vector2i=w.pos(row.entry)-w.pos(row.front)
	var inside:Vector2i=door+d
	# An arriving worker should not permanently occupy the only inner
	# landing. Move one or more real tiles deeper to free the entrance.
	if interior.has_point(here) and w.distance(here,door)>1:return false
	var gate:Dictionary=B.layer_at(w,door,2)
	if not B.live(w,gate) or gate.building.get("builder","")!="trainer:public_works" or not B.gate(B.type_of(gate)):return false
	if not gate.building.open:
		if B.near(w,gate,here):return B.operate(w,a,gate,here,"door",owner(a))
		return utility_approach(w,a,door) if w.distance(here,door)>48 else approach_site(w,a,door,48)
	# Prefer free interior destinations near the entrance; reserve actual
	# body space through the same path solver. No ghosting past residents.
	var occupied:Dictionary={}
	if w.has_method("ground_blockers"):occupied=w.ground_blockers(a.uid)
	else:
		for b in w.animals.values():
			if b.uid!=a.uid and b.alive and not w.Trainer.contained(b) and not b.has("underground") and interior.has_point(w.pos(b.cell)):occupied[w.key(w.pos(b.cell))]=true
	var choices:Array[Vector2i]=[]
	for y in range(interior.position.y,interior.end.y):
		for x in range(interior.position.x,interior.end.x):
			var p:=Vector2i(x,y)
			if p==here or w.distance(p,door)<2 or not w.walkable(p):continue
			if occupied.has(w.key(p)):continue
			choices.append(p)
	choices.sort_custom(func(x,y):return w.distance(x,inside)<w.distance(y,inside) if w.distance(x,inside)!=w.distance(y,inside) else w.key(x)<w.key(y))
	for p in choices.slice(0,6):
		if move_to(w,a,p,48):return true
	return move_to(w,a,inside,48) if not interior.has_point(here) else false

# A worker's finite contract is a task reference, not a new inventory.
# The actual player-owned machine holds both inputs and in-kind pay.
const WORK_WAGE="ECO_DRIED_FRUIT"
static func contract_wage(c:Dictionary)->String:return str(c.get("wage_item",WORK_WAGE))
static func contract_rate(c:Dictionary)->int:return int(c.get("wage_rate",1))
static func employment_payroll(w,r:Dictionary,item:String=WORK_WAGE,preferred:String="")->Dictionary:
	var B=w.Entities.Buildings
	if not B.live(w,r) or r.building.get("builder","")!=w.Trainer.PLAYER or B.upper(r):return {}
	var spec:Dictionary=B.TYPES[B.type_of(r)]
	if spec.get("automatic_recipe",false):return r if B.accepts_storage(w,r,item) and preferred in ["",r.id] else {}
	if not spec.get("feed",false):return {}
	# A feed-only container must never receive processed wages. Existing
	# player storage within one shared physical interaction cell supplies pay.
	var p:Vector2i=w.pos(r.cell);var choices:Array=[]
	for d in w.DIRS:
		var stand:Vector2i=p+d
		if not w.walkable(stand):continue
		for q in w.DIRS:
			var other:Dictionary=B.layer_at(w,stand+q,2)
			if other.is_empty() or other.id==r.id or other.building.get("builder","")!=w.Trainer.PLAYER or B.upper(other):continue
			if B.type_of(other)!="ECO_BUILD_CHEST" or not B.accepts_storage(w,other,item) or preferred!="" and other.id!=preferred:continue
			if not choices.any(func(x):return x.id==other.id):choices.append(other)
	choices.sort_custom(func(x,y):return x.id<y.id)
	return choices[0] if not choices.is_empty() else {}

static func employment_sites(w,a:Dictionary)->Array:
	var rows:Array=[]
	for r in w.Entities.Buildings.providers(w,"employment",w.pos(a.cell),24):
		if w.Entities.Buildings.out_of_service(r) or employment_payroll(w,r).is_empty():continue
		rows.append(r)
	rows.sort_custom(func(x,y):return w.distance(w.pos(a.cell),w.pos(x.cell))<w.distance(w.pos(a.cell),w.pos(y.cell)))
	return rows.slice(0,12)

# A reservation is derived from actual live contracts, never a second bag.
# Canonical trainer registry is sparse; no scan across wild Pokemon.
static func contract_payroll(w,c:Dictionary)->String:
	if c.has("payroll"):return str(c.payroll)
	return str(employment_payroll(w,w.resources.get(c.get("facility",""),{})).get("id",""))

# Keep only worker IDs on the existing contract calendar. Read live orders
# for every amount, expiry and payroll location, including archived workers.
static func index_order(w,a:Dictionary,remove:bool=false)->void:
	var phase:Dictionary=w.task_calendar.lane("human_contract")
	if not phase.has("issuers"):return
	var c:Dictionary=a.get("human_mind",{}).get("employment",{})
	if c.is_empty():return
	var issuer:String=c.get("issuer",w.Trainer.PLAYER)
	var index:Dictionary=phase.issuers
	if remove:
		if index.has(issuer):
			index[issuer].erase(a.uid)
			if index[issuer].is_empty():index.erase(issuer)
	else:
		if not index.has(issuer):index[issuer]={}
		index[issuer][a.uid]=true

static func wage_book(w,builder:String,except_uid:String="",before:int=-1,deliveries:Variant=null)->Dictionary:
	var book:Dictionary={}
	var region:String=str(w.get_meta("region_id","local"))
	var family=load("res://runtime/ecology/ecology_human_family.gd")
	var phase:Dictionary=w.task_calendar.lane("human_contract")
	if not phase.has("issuers"):
		phase.issuers={}
		for who in w.trainers:
			if who.begins_with(PREFIX):index_order(w,family.lookup(w,who.trim_prefix(PREFIX)))
	for uid in phase.issuers.get(builder,{}):
		if uid==except_uid:continue
		var a:Dictionary=family.lookup(w,uid)
		if a.is_empty() or not a.alive:continue
		var c:Dictionary=a.get("human_mind",{}).get("employment",{})
		if c.get("region","")!=region or c.get("issuer",w.Trainer.PLAYER)!=builder:continue
		if c.has("issuer") and w.minute>=Settlement.expires(c):continue
		if before>=0 and (c.minute>before or c.minute==before and uid>=except_uid):continue
		if deliveries!=null and c.has("issuer"):deliveries[c.facility]=c.input
		var site:=contract_payroll(w,c)
		var item:=contract_wage(c)
		if not book.has(site):book[site]={}
		book[site][item]=int(book[site].get(item,0))+int(c.remaining)*contract_rate(c)
	return book

static func delivery_book(w,who:String,query:Dictionary)->void:
	if query.has("deliveries"):return
	query.deliveries={}
	query.reserved=wage_book(w,who,"",-1,query.deliveries)

static func reserved_wages(w,r:Dictionary,except_uid:String="",item:String=WORK_WAGE,before:int=-1)->int:
	if item not in Brain.WAGE_GOODS:return 0
	var builder:String=r.get("building",{}).get("builder","")
	if builder!=w.Trainer.PLAYER and not builder.begins_with(PREFIX):return 0
	return int(wage_book(w,builder,except_uid,before).get(r.id,{}).get(item,0))

static func employment_wages(w,r:Dictionary,item:String=WORK_WAGE,query:Dictionary={})->int:
	if item not in Brain.WAGE_GOODS:return 0
	var payroll:=employment_payroll(w,r,item)
	if payroll.is_empty():return 0
	var held:int=int(payroll.building.storage.get(item,0))
	if held<=0:return 0
	if not query.has("book"):query.book=wage_book(w,w.Trainer.PLAYER)
	return maxi(0,held-int(query.book.get(payroll.id,{}).get(item,0)))
static func payroll_stock(w,r:Dictionary,query:Dictionary={})->Dictionary:
	var out:Dictionary={}
	for item in Brain.WAGE_GOODS:out[item]=employment_wages(w,r,item,query)
	return out

static func wage_withdrawal(w,r:Dictionary,item:String,n:int,who:String,paid_uid:String="",settling:bool=false)->bool:
	var reserved:int=w.Entities.Buildings.production_reserved(r,item)
	if reserved>0 and int(r.building.storage.get(item,0))-n<reserved:return false
	if item not in Brain.WAGE_GOODS:return paid_uid==""
	var total:int=int(r.building.storage.get(item,0))
	if paid_uid!="":
		var a:Dictionary=w.animals.get(paid_uid,{})
		if a.is_empty() or not a.alive or owner(a)!=who:return false
		var c:Dictionary=a.human_mind.get("employment",{})
		if c.get("issuer",w.Trainer.PLAYER)!=r.building.get("builder","") or c.get("region","")!=str(w.get_meta("region_id","local")) or contract_payroll(w,c)!=r.id or int(c.get("remaining",0))<1 or contract_wage(c)!=item or contract_rate(c)!=n:return false
		if settling:
			if w.events.is_empty():return false
			var last:Dictionary=w.events.back()
			var delivery:Dictionary=last.get("data",{})
			if last.kind!="human_storage_transfer" or last.minute!=w.minute or not delivery.get("deposit",false) or delivery.get("owner")!=who or delivery.get("id")!=c.facility:return false
			if c.has("issuer") and (delivery.get("item")!=c.input or delivery.get("amount")!=1):return false
		# Honor the oldest contracts even if an old save was overbooked.
		if c.has("issuer") and w.minute>=Settlement.expires(c):return false
		return total>=reserved_wages(w,r,paid_uid,item,int(c.minute))+n
	return total-n>=reserved_wages(w,r,"",item)

static func hire_supplier(w,at:Vector2i,uid:String,facility:String,n:int,item:String=WORK_WAGE,rate:int=1)->bool:
	if item not in Brain.WAGE_GOODS or rate<1 or rate>3:return false
	var a:Dictionary=w.animals.get(uid,{})
	if a.is_empty() or not w.trainers.has(w.Trainer.PLAYER) or w.Trainer.trade_owner(w,at,uid)=="" or not Settlement.eligible(w,a) or a.human_mind.has("employment") or a.human_mind.has("procurement") or n<1 or n>8:return false
	var B=w.Entities.Buildings
	var r:Dictionary=w.resources.get(facility,{})
	if r.is_empty() or not employment_sites(w,a).any(func(row):return row.id==facility) or employment_wages(w,r,item)<n*rate:return false
	var payroll:=employment_payroll(w,r,item)
	if payroll.is_empty():return false
	a.human_mind.employment={"region":str(w.get_meta("region_id","local")),"facility":facility,"remaining":n,"minute":w.minute,"payroll":payroll.id}
	if item!=WORK_WAGE or rate!=1:
		a.human_mind.employment.wage_item=item;a.human_mind.employment.wage_rate=rate
	index_order(w,a)
	w.event("human_hired",a.uid,{"facility":facility,"tasks":n,"wage":item,"wage_rate":rate})
	return true

static func cancel_employment(w,at:Vector2i,uid:String)->bool:
	var a:Dictionary=w.animals.get(uid,{})
	if a.is_empty() or w.Trainer.trade_owner(w,at,uid)=="" or not a.human_mind.has("employment") or a.human_mind.employment.has("issuer"):return false
	index_order(w,a,true)
	a.human_mind.erase("employment");return true

# One missing input, one locally negotiated delivery. Reserve only
# wages physically deposited in the issuing machine, never player stock.
static func commission(w,a:Dictionary,r:Dictionary,item:String,query:Dictionary)->bool:
	var B=w.Entities.Buildings
	var who:=owner(a)
	if item not in Settlement.MATERIALS or not who.begins_with(PREFIX) or r.building.get("builder","")!=who or not B.near(w,r,w.pos(a.cell)) or not B.accepts_storage(w,r,item):return false
	var recipe:Dictionary=E.RECIPES.get(B.setting(r).get("recipe",""),{})
	if recipe.is_empty() or not recipe["in"].has(item) or r.building.has("production_job"):return false
	var wage:=""
	var rate:=0
	var deposit:=0
	var shortage:int=int(recipe["in"][item])-int(r.building.storage.get(item,0))
	if shortage<=0:return false
	var value:int=w.Trainer.local_value(w.Trainer.trade_price(w,item,true),0,shortage)
	if value<=0:return false
	delivery_book(w,who,query)
	if query.deliveries.has(r.id) or not Accounts.distress(w,r).is_empty():return false
	var stock:=E.counts(w,who)
	var quotes:Array=[]
	for id in Brain.WAGE_GOODS:
		if recipe["in"].has(id) or recipe.get("out","")==id or not B.accepts_storage(w,r,id):continue
		var held:int=int(r.building.storage.get(id,0))
		var surplus:int=held+maxi(0,int(stock.get(id,0))-Settlement.sale_reserve(a,id,2))
		if surplus<=0:continue
		var price:int=w.Trainer.trade_price(w,id,true)
		if price<=0:
			var use:Dictionary=E.GOODS.get(id,{}).get("use",{})
			price=roundi(float(use.get("hunger",0))+float(use.get("thirst",0)))
		if price<=0:continue
		quotes.append({"id":id,"held":held,"limit":mini(3,surplus),"price":price,"cost":w.Trainer.local_value(price,surplus,1)})
	if quotes.is_empty():return false
	var region:String=str(w.get_meta("region_id","local"))
	var chosen:Dictionary={}
	var best:=-INF
	for uid in Settlement.contacts(w,w.pos(a.cell)):
		if uid==a.uid:continue
		var b:Dictionary=w.animals[uid]
		if not Settlement.unassigned(b) or not b.human_job.is_empty():continue
		var mind:Dictionary=b.human_mind
		var group:String=w.Tribes.group_of(w,b.uid)
		if group!="" and w.tribes[group].get("human_work",{}).get("worker","")==b.uid:continue
		if not Settlement.project_ready(w,b) or not w.Tribes.Diplomacy.available(w,a,b) or not w.Tribes.Traits.willing(b,a,"social"):continue
		var goods:=E.counts(w,owner(b))
		var surplus:int=int(goods.get(item,0))-Settlement.commercial_reserve(w,b,item)
		if surplus<=0:continue
		var distance:int=w.distance(w.pos(b.cell),w.pos(r.cell))
		var trusted:bool=w.Tribes.bond(b,a,w.minute) and w.Tribes.bond(a,b,w.minute)
		var risk:float=float(mind.traits.caution) if w.Defense.hazard_memory(w,b,w.pos(r.cell)) else 0.0
		var history:int=w.Relations.interaction_attitude(b,a.uid,w.minute)
		if history<0:risk+=float(mind.traits.caution)
		var ask:float=w.Trainer.local_value(w.Trainer.trade_price(w,item,true),surplus,0)*(1.0+0.05*distance+risk)
		if trusted:ask*=0.95
		for q in quotes:
			var held:int=goods.get(q.id,0)
			var benefit:int=w.Trainer.local_value(q.price,maxi(0,held-2),maxi(0,2-held))
			var units:=maxi(1,ceili(ask/benefit))
			if units>q.limit or units>ceili(float(value)/q.cost):continue
			var score:float=mini(surplus,3)+float(mind.traits.industry)-distance-risk-float(units*q.cost)/value
			if score<=best:continue
			var extra:=maxi(0,units-int(q.held))
			var incoming:Dictionary={item:1}
			if extra>0:incoming[q.id]=extra
			var box=B.storage_bag(w,r)
			if box==null or not box.exchange({},incoming,B.storage_capacity(B.type_of(r))):continue
			best=score;chosen=b;rate=units;wage=q.id;deposit=extra
	if chosen.is_empty():return false
	if deposit>0 and not B.transfer(w,r,w.pos(a.cell),wage,deposit,true,who):return false
	S.spend(a,0.5)
	chosen.human_mind.employment={"issuer":who,"input":item,"region":region,"facility":r.id,"payroll":r.id,"remaining":1,"minute":w.minute,"wage_item":wage,"wage_rate":rate}
	if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(chosen.uid)
	schedule_order(w,chosen)
	w.event("human_hired",chosen.uid,{"facility":r.id,"tasks":1,"wage":wage,"wage_rate":rate,"issuer":who})
	return true

static func schedule_order(w,a:Dictionary)->void:
	index_order(w,a)
	var order:Dictionary=a.get("human_mind",{}).get("employment",{})
	w.task_calendar.schedule("human_contract",a.uid,Settlement.expires(order))

static func expire_order(w,a:Dictionary)->void:
	var order:Dictionary=a.get("human_mind",{}).get("employment",{})
	var deadline:=Settlement.expires(order)
	if deadline<0 or w.minute<deadline:return
	close_contract(w,a,"expired")
	if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(a.uid)

static func close_contract(w,a:Dictionary,reason:String)->bool:
	var c:Dictionary=a.human_mind.employment
	index_order(w,a,true)
	a.human_mind.erase("employment")
	w.task_calendar.cancel("human_contract",a.uid)
	w.event("human_contract_closed",a.uid,{"facility":c.facility,"issuer":c.get("issuer",w.Trainer.PLAYER),"reason":reason,"remaining":c.remaining})
	return false

static func employment_work(w,a:Dictionary)->bool:
	var contract:Dictionary=a.human_mind.get("employment",{})
	if contract.is_empty():return false
	if contract.region!=str(w.get_meta("region_id","local")):
		return close_contract(w,a,"relocated") if contract.has("issuer") else false
	var B=w.Entities.Buildings;var who:=owner(a);var here:Vector2i=w.pos(a.cell)
	var r:Dictionary=w.resources.get(contract.facility,{})
	var wage:=contract_wage(contract);var rate:=contract_rate(contract)
	var commissioned:bool=contract.has("issuer")
	var payroll:Dictionary=r if commissioned else employment_payroll(w,r,wage,contract_payroll(w,contract))
	if commissioned and (not w.trainers.has(contract.issuer) or r.get("building",{}).get("builder","")!=contract.issuer or not B.TYPES.get(B.type_of(r),{}).get("automatic_recipe",false)):
		return close_contract(w,a,"facility_lost")
	if payroll.is_empty() or contract_payroll(w,contract)!=payroll.id:return close_contract(w,a,"payroll_lost")
	if commissioned:
		if w.minute>=Settlement.expires(contract):return close_contract(w,a,"expired")
		var held:int=int(payroll.building.storage.get(wage,0))
		var liability:int=rate+reserved_wages(w,payroll,a.uid,wage,int(contract.minute))
		if held<liability:
			var employer:Dictionary=B.owner_body(w,contract.issuer)
			if not employer.is_empty():
				w.Relations.interaction(a,employer.uid,"unfunded", -1,w.minute)
				receipt(w,employer,"default:"+r.id,false)
				if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(employer.uid)
			w.event("human_payroll_default",a.uid,{"issuer":contract.issuer,"facility":r.id,"item":wage,"since":w.minute,"shortfall":liability-held,"required":liability,"held":held,"accounted":1})
			return close_contract(w,a,"unfunded")
	if not Settlement.eligible(w,a) or not a.human_job.is_empty() or provision_blocked(w,a):return false
	var box=B.storage_bag(w,r);var bag=w.Trainer.bag(w,who);var wages=B.storage_bag(w,payroll)
	if box==null or bag==null or wages==null or not bag.can_add(wage,rate):return false
	if not commissioned and not wage_withdrawal(w,payroll,wage,rate,who,a.uid):return false
	var spec:Dictionary=B.TYPES[B.type_of(r)]
	var inputs:Dictionary={}
	if spec.get("feed",false):
		var total:=0
		for id in box.counts:total+=int(box.counts[id])
		if total>=8:return false
		# A hired feeder preserves two edible fruits for their own needs.
		var ids:Array=bag.counts.keys();ids.sort()
		for id in ids:
			if not w.Entities.Berries.wild_food(id):continue
			var reserve:int=maxi(0,bag.quantity(id)-2)
			if reserve>0:inputs[id]=box.quantity(id)+mini(4,mini(8-total,reserve));break
		if inputs.is_empty():return food_within(w,a,24)
	else:
		var recipe:Dictionary=E.RECIPES.get(B.setting(r).get("recipe",""),{})
		if recipe.is_empty() or commissioned and (not recipe["in"].has(contract.input) or recipe["in"].has(wage) or recipe.out==wage):
			return close_contract(w,a,"recipe_changed") if commissioned else false
		inputs=recipe["in"]
	for item in inputs:
		if item==wage or commissioned and item!=contract.input:continue
		var missing:int=int(inputs[item])-box.quantity(item)
		if missing<=0:continue
		var n:int=mini(missing,bag.quantity(item))
		if commissioned:
			if bag.quantity(item)<=Settlement.material_reserve(item):continue
			n=1
		if n<=0:
			if collect(w,a,item,48):return true
			continue
		if not B.near(w,r,here) or not B.near(w,payroll,here):
			var p:Vector2i=w.pos(r.cell);var stands:Array=[]
			for d in w.DIRS:
				var q:Vector2i=p+d
				if w.walkable(q) and B.near(w,payroll,q):stands.append(q)
			stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
			for q in stands:
				if move_to(w,a,q,48):return true
			continue
		if not B.same_level(w,r,who) or not B.same_level(w,payroll,who) or not B.accepts_storage(w,r,item):continue
		# Same bounded storage transaction for industry and animal feeding.
		if not bag.exchange({item:n},{wage:rate}):continue
		if payroll.id==r.id:
			if not box.exchange({wage:rate},{item:n},B.storage_capacity(B.type_of(r))):continue
		else:
			if not box.exchange({},{item:n},B.storage_capacity(B.type_of(r))) or not wages.exchange({wage:rate},{}):continue
		if not B.transfer(w,r,here,item,n,true,who,"",true):continue
		if not B.transfer(w,payroll,here,wage,rate,false,who,a.uid):
			B.transfer(w,r,here,item,n,false,who);return false
		S.spend(a,0.5)
		contract.remaining=int(contract.remaining)-1
		if commissioned:
			var employer:Dictionary=B.owner_body(w,contract.issuer)
			if not employer.is_empty():
				w.Relations.interaction(a,employer.uid,"paid_delivery",1,w.minute)
				w.Relations.interaction(employer,a.uid,"received_delivery",1,w.minute)
				if "changed_record" in w and w.changed_record.is_valid():w.changed_record.call(employer.uid)
		w.event("human_employment_paid",a.uid,{"facility":r.id,"input":item,"amount":n,"wage":wage,"wage_rate":rate,"remaining":contract.remaining,"accounted":1})
		B.automatic_craft(w,r)
		receipt(w,a,"employment:"+item,true)
		if contract.remaining==0:
			index_order(w,a,true)
			a.human_mind.erase("employment")
			w.task_calendar.cancel("human_contract",a.uid)
		return true
	return close_contract(w,a,"order_unavailable") if commissioned else false

const PROCUREMENT_ITEMS=["ECO_WOOD","ECO_STONE","ECO_FIBER","ECO_SHELL","ECO_HONEY","ORANBERRY","SITRUSBERRY","REDAPRICORN"]
static func procurement_items(w,a:Dictionary)->Array:
	if not a.has("human_mind") or Brain.Human.child(a) or not a.human_mind.has("procurement") and not Settlement.unassigned(a):return []
	return (PROCUREMENT_ITEMS+S.MineralCatalog.ROWS.values().map(func(row):return row.item)).filter(func(id):return w.Trainer.trade_price(w,id,true)>0)

static func request_procurement(w,at:Vector2i,uid:String,item:String,n:int)->bool:
	var a:Dictionary=w.animals.get(uid,{})
	if a.is_empty() or not w.trainers.has(w.Trainer.PLAYER) or w.Trainer.trade_owner(w,at,uid)=="" or a.human_mind.has("employment") or not a.human_mind.get("procurement",{}).is_empty() or n<1 or n>8 or item not in procurement_items(w,a):return false
	var region:String=str(w.get_meta("region_id","local"))
	if not Settlement.eligible(w,a):return false
	if E.counts(w,owner(a)).get(item,0)<n and resource_option(w,a,item,48).is_empty():return false
	# Delivery uses the original physical place where this order was agreed.
	a.human_mind.procurement={"region":region,"item":item,"quantity":n,"minute":w.minute,"pickup":a.cell.duplicate()}
	wake(w,uid)
	w.event("human_procurement_requested",uid,{"item":item,"quantity":n,"region":region})
	return true

static func cancel_procurement(w,at:Vector2i,uid:String)->bool:
	var a:Dictionary=w.animals.get(uid,{})
	if a.is_empty() or w.Trainer.trade_owner(w,at,uid)=="" or not a.human_mind.has("procurement"):return false
	a.human_mind.erase("procurement");return true

static func procurement_work(w,a:Dictionary)->bool:
	var order:Dictionary=a.human_mind.get("procurement",{})
	if order.is_empty() or order.region!=str(w.get_meta("region_id","local")) or not Settlement.eligible(w,a):return false
	if E.counts(w,owner(a)).get(order.item,0)>=int(order.quantity):
		# A ready order is stock, not money. No debit until the original
		# two-party player trade actually commits.
		var pickup:Vector2i=w.pos(order.pickup)
		var here:Vector2i=w.pos(a.cell)
		if not w.inside(pickup):return false
		if w.distance(here,pickup)>1:
			if move_to(w,a,pickup,48):return true
			return approach_site(w,a,pickup,48)
		if not a.human_mind.memories.any(func(m):return m.task=="procurement_ready:"+order.item and int(m.minute)>=int(order.minute)):
			receipt(w,a,"procurement_ready:"+order.item,true)
			w.event("human_procurement_ready",a.uid,{"item":order.item,"quantity":order.quantity,"cell":a.cell.duplicate()})
			return true
		return false
	return collect(w,a,order.item,48)

static func retail_enabled(w,r:Dictionary)->bool:
	var B=w.Entities.Buildings
	return B.live(w,r) and not B.upper(r) and r.building.get("builder","")==w.Trainer.PLAYER and B.setting(r).get("retail",false) and w.trainers.has(w.Trainer.PLAYER)

# Optional material payment uses the exact existing buy/sell quote.
# Only surplus materials, no forced purchases or new money; the player
# explicitly opts in at the shelf. No change is taken from player cash.
static func retail_payment(w,a:Dictionary,r:Dictionary,item:String,n:int)->Dictionary:
	var T=w.Trainer;var B=w.Entities.Buildings;var who:=owner(a)
	var price:int=T.trade_price(w,item,false)
	if n<1 or n>8 or price<=0 or E.gear(item) or not wage_withdrawal(w,r,item,n,""):return {}
	var customer=T.bag(w,who)
	if customer==null or not customer.can_add(item,n) or int(r.building.storage.get(item,0))<n:return {}
	var total:=price*n;var cash:int=T.money(w,who)
	if cash>=total:return {"want":"","quantity":0,"cash":total}
	if not B.setting(r).get("barter",false):return {}
	var options:Array=customer.counts.keys();options.sort()
	var best:Dictionary={}
	for id in options:
		if id==item or id not in Settlement.MATERIALS or not B.accepts_storage(w,r,id):continue
		var ask:int=T.trade_price(w,id,true)
		if ask<=0:continue
		var m:=ceili(float(total-cash)/ask)
		if m<1 or m>8 or m>customer.quantity(id)-Settlement.sale_reserve(a,id,Settlement.material_reserve(id)) or m*ask>total:continue
		var box=B.storage_bag(w,r)
		if box==null or not box.exchange({item:n},{id:m},B.storage_capacity(B.type_of(r))):continue
		var net:=total-m*ask
		if best.is_empty() or net>best.cash:best={"want":id,"quantity":m,"cash":net}
	return best

static func enterprise_purchase_quote(w,at:Vector2i,uid:String,r:Dictionary,item:String,n:int)->Dictionary:
	var B=w.Entities.Buildings;var T=w.Trainer
	if n<1 or E.gear(item) or not B.live(w,r) or B.upper(r) or r.building.get("builder","")!=T.PLAYER or not B.near(w,r,at) or not B.same_level(w,r,T.PLAYER) or not B.accepts_storage(w,r,item) or not B.storage_policy(r).get("deposit",true) or B.TYPES[B.type_of(r)].get("belt",false):return {"ok":false,"reason":"facility"}
	var box=B.storage_bag(w,r)
	if box==null or not box.exchange({},{item:n},B.storage_capacity(B.type_of(r))):return {"ok":false,"reason":"facility_capacity"}
	return T.trade_quote(w,at,uid,item,n,"",0)
static func enterprise_purchase(w,at:Vector2i,uid:String,r:Dictionary,item:String,n:int)->Dictionary:
	var q:=enterprise_purchase_quote(w,at,uid,r,item,n)
	if not q.ok:return q
	var T=w.Trainer;var B=w.Entities.Buildings
	var paid:Dictionary=T.trade(w,at,uid,item,n,"",0)
	if not paid.ok:return paid
	# If an unexpected state change prevents deposit, the purchased item
	# stays in the original carried bag, never disappears or earns money.
	var deposited:bool=B.transfer(w,r,at,item,n,true,T.PLAYER)
	w.event("enterprise_purchase",uid,{"facility":r.id,"buyer":T.PLAYER,"item":item,"quantity":n,"cash":paid.net,"deposited":deposited,"accounted":1})
	return {"ok":true,"deposited":deposited,"net":paid.net}
static func retail_quantity(w,a:Dictionary,r:Dictionary,item:String,limit:int)->int:
	var T=w.Trainer;var B=w.Entities.Buildings
	var price:int=T.trade_price(w,item,false)
	if price<=0:return 0
	var cap:=mini(8,mini(limit,int(r.building.storage.get(item,0))))
	if not B.setting(r).get("barter",false):cap=mini(cap,T.money(w,owner(a))/price)
	for n in range(cap,0,-1):
		if not retail_payment(w,a,r,item,n).is_empty():return n
	return 0

static func retail_sale(w,a:Dictionary,r:Dictionary,item:String,n:int=1)->bool:
	var B=w.Entities.Buildings;var T=w.Trainer;var who:=owner(a)
	if not retail_enabled(w,r) or not available(w,a) or a.get("player_avatar",false) or not a.human_job.is_empty() or a.energy<0.5 or not B.near(w,r,w.pos(a.cell)) or not B.same_level(w,r,who):return false
	var payment:=retail_payment(w,a,r,item,n)
	if payment.is_empty():return false
	var price:int=T.trade_price(w,item,false)
	var box=B.storage_bag(w,r);var player=T.bag(w,T.PLAYER)
	var incoming:Dictionary={} if payment.want=="" else {payment.want:payment.quantity}
	if box==null or player==null or not box.exchange({item:n},incoming,B.storage_capacity(B.type_of(r))):return false
	var original:Dictionary=player.snapshot()
	w.trainers[T.PLAYER].bag={item:n}
	var quote:Dictionary=T.exchange_quote(w,T.PLAYER,who,payment.want,payment.quantity,item,n)
	if not quote.ok:
		w.trainers[T.PLAYER].bag=original;return false
	quote.retail=true
	var result:Dictionary=T.commit_exchange(w,T.PLAYER,a.uid,quote)
	w.trainers[T.PLAYER].bag=original
	if not result.ok:return false
	r.building.storage=box.snapshot()
	S.spend(a,0.5)
	w.event("retail_sale",a.uid,{"facility":r.id,"item":item,"quantity":n,"price":price,"seller":T.PLAYER,"cash":payment.cash,"material":payment.want,"material_quantity":payment.quantity,"accounted":1})
	receipt(w,a,"retail:"+item,true)
	return true

# Real production demand is resolved by the same dependency planner as
# resident-to-resident trade. Available stocked shelves advertise only
# affordable, unreserved goods. No remote cash transfer without its wallet.
static func retail_production(w,a:Dictionary,goal:String="")->bool:
	if not Settlement.eligible(w,a) or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement") or not w.trainers.has(w.Trainer.PLAYER):return false
	var who:=owner(a);var cash:int=w.Trainer.money(w,who)
	if cash<=0:
		var bag:=Settlement.inventory(w,a)
		if not Settlement.MATERIALS.any(func(id):return int(bag.get(id,0))>Settlement.material_reserve(id)):return false
	var B=w.Entities.Buildings;var here:Vector2i=w.pos(a.cell);var offers:Dictionary={};var sites:Array=[]
	for id in w.indexed_resource_ids("structure",here,18):
		var r:Dictionary=w.resources[id]
		if not retail_enabled(w,r) or r.building.storage.is_empty():continue
		var stock:Dictionary={}
		for item in r.building.storage:
			if item not in Settlement.MATERIALS and item not in Settlement.CAREER_SUPPLIES:continue
			var price:int=w.Trainer.trade_price(w,item,false)
			if price<=0 or not wage_withdrawal(w,r,item,1,""):continue
			var n:=retail_quantity(w,a,r,item,8)
			if n<=0:continue
			stock[item]=n;offers[item]=int(offers.get(item,0))+n
		if not stock.is_empty():sites.append({"site":r,"stock":stock,"distance":w.distance(here,w.pos(r.cell))})
	if offers.is_empty():return false
	var wants:Dictionary={}
	if (not w.Trainer.team(w,who).is_empty() or a.human_mind.aim in CAREER_BALLS) and offers.has("POKEBALL") and w.Trainer.slot(w,who)>=0:
		var owned_balls:int=Settlement.inventory(w,a).get("POKEBALL",0)
		if owned_balls<2:wants.POKEBALL=2-owned_balls
	if wants.is_empty():
		var region:=str(w.get_meta("region_id","local"))
		wants=Settlement.restock(w,a,Settlement.inventory(w,a),region,not market_post(w,a).is_empty())
	if wants.is_empty():
		if goal=="":goal=str(a.human_mind.get("aim",""))
		if goal=="":return false
		var step:=Settlement.next_step(w,a,goal,offers,18)
		if step.kind not in ["share","collect"] or not offers.has(step.item):return false
		wants[step.item]=mini(8,maxi(1,int(step.get("quantity",1))))
	sites.sort_custom(func(x,y):return x.distance<y.distance if x.distance!=y.distance else x.site.id<y.site.id)
	for opt in sites.slice(0,6):
		for item in wants:
			var n:=retail_quantity(w,a,opt.site,item,mini(int(wants[item]),int(opt.stock.get(item,0))))
			if n<=0:continue
			if B.near(w,opt.site,here):
				if retail_sale(w,a,opt.site,item,n):return true
			elif approach_site(w,a,w.pos(opt.site.cell),18):return true
	return false

static func retail_need(w,a:Dictionary,thirst:bool,travel:bool=true)->bool:
	var B=w.Entities.Buildings;var who:=owner(a);var here:Vector2i=w.pos(a.cell)
	if not w.trainers.has(w.Trainer.PLAYER):return false
	if w.Trainer.money(w,who)<=0:
		var bag:=Settlement.inventory(w,a)
		if not Settlement.MATERIALS.any(func(id):return int(bag.get(id,0))>Settlement.material_reserve(id)):return false
	var options:Array=[]
	for id in w.indexed_resource_ids("structure",here,18):
		var r:Dictionary=w.resources[id]
		if not retail_enabled(w,r):continue
		var affordable:Dictionary={}
		for item in r.building.storage:
			var price:int=w.Trainer.trade_price(w,item,false)
			if price>0 and Settlement.consumable_ready(w,a,item) and Settlement.need_gain(w,a,item,thirst) and retail_quantity(w,a,r,item,1)>0:affordable[item]=r.building.storage[item]
		var item:=Brain.bag_food(w,affordable,E.GOODS,thirst)
		if item!="":options.append({"site":r,"item":item,"distance":w.distance(here,w.pos(r.cell))})
	options.sort_custom(func(x,y):return x.distance<y.distance)
	for opt in options.slice(0,4):
		if B.near(w,opt.site,here):
			if retail_sale(w,a,opt.site,opt.item):
				consume(w,a,opt.item);return true
		elif travel and approach_site(w,a,w.pos(opt.site.cell),18):return true
	return false

# A merchant processes surplus with the same real recipe and paid time as
# other residents. No output grant, new skill counter or parallel inventory.
# Both private manufacturing and public utility maintenance use the
# same native job and recipe transaction. Dormant work must fund the
# entire recipe in its already granted labor slice.
static func continue_personal_craft(w,a:Dictionary,budget:int)->int:
	var job:Dictionary=a.human_mind.get("personal_work",{})
	if job.is_empty():return 0
	if job.region!=str(w.get_meta("region_id","local")) or job.cell!=a.cell:
		a.human_mind.erase("personal_work");return 0
	if budget<0:
		var remaining:int=int(job.duration)-int(job.progress)
		if w.Climate.rest_window(w,a,w.minute+remaining):return 0
		var resumed:=Settlement.resume_native(w,a,job)
		a.human_mind.erase("personal_work")
		return remaining if resumed else 0
	if budget<5 or int(job.last)>=w.minute:return 0
	var spend:=Settlement.resume_paid(w,a,job,budget)
	if job.has("progress"):job.last=w.minute
	else:a.human_mind.erase("personal_work")
	return spend

static func paid_craft(w,a:Dictionary,recipe_id:String,budget:int=-1,selected:Dictionary={})->int:
	if not E.RECIPES.has(recipe_id) or not a.human_job.is_empty():return 0
	var r:Dictionary=E.RECIPES[recipe_id];var who:=owner(a);var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	if budget>=0 and budget<5:return 0
	if a.human_mind.has("personal_work"):return continue_personal_craft(w,a,budget)
	var site:Dictionary=selected
	if r.has("station") and site.is_empty():site=B.nearby(w,here,r.station)
	if budget>=0:
		var job:Dictionary={"region":str(w.get_meta("region_id","local")),"last":w.minute}
		var spend:=Settlement.advance_paid_craft(w,a,job,recipe_id,site,budget)
		if job.has("progress"):a.human_mind.personal_work=job
		return spend
	if r.has("station") and (site.is_empty() or station_busy(w,a,site.id)):return 0
	if E.can_work(w,a.human_equipment,a,recipe_id,false,who,here,str(site.get("id","")))!="":return 0
	var duration:=craft_duration(w,a,recipe_id)
	if Brain.needs_heat(r) and int(site.building.fuel_until)<=w.minute+duration:return 0
	var food_due:float=35.0-ceilf(float(duration)/5.0)*w.Profiles.Size.hunger_step(w.Profiles.get_profile(a))
	var water_due:float=30.0-ceilf(float(duration)/5.0)*float(w.Profiles.get_profile(a).thirst_rate)*0.55
	var stock:=E.counts(w,who)
	if a.hunger>=food_due:
		if consume(w,a,Brain.bag_food(w,stock,E.GOODS,false,a)) or food_within(w,a,16,true,20.0):return 5
		if food_source(w,a):return 5
		return 0
	if a.thirst>=water_due:
		if consume(w,a,Brain.bag_food(w,stock,E.GOODS,true,a)) or water_source(w,a,false):return 5
		return 0
	if w.Climate.rest_window(w,a,w.minute+duration):return 0
	if not Settlement.admit_work(w,a,site,r,duration):return 0
	var task:Dictionary={"recipe":recipe_id,"cell":a.cell.duplicate(),"started":w.minute,"due":w.minute+duration}
	if not site.is_empty():
		task.station=site.id
		if Brain.needs_heat(r):task.heat_until=site.building.fuel_until
	start_job(w,a,task)
	w.event("human_work_started",a.uid,{"recipe":recipe_id,"due":task.due})
	return duration

const PROCESSING=["dried_fruit","cooked_fruit","fruit_drink","plank","cord","cloth"]
static func merchant_craft(w,a:Dictionary,budget:int=-1,demand:Variant=null)->int:
	if not Settlement.eligible(w,a) or not a.human_job.is_empty() or not Settlement.unassigned(a):return 0
	var stock:=E.counts(w,owner(a))
	var region:=str(w.get_meta("region_id","local"))
	var wants:Dictionary=Settlement.restock(w,a,stock,region,false) if demand==null else demand
	var job:Dictionary=a.human_mind.get("occupation",{})
	var shop:=processing_stock(w,a,stock)
	if not shop and wants.is_empty():return 0
	var index:=Settlement.recipe_index(w)
	var options:Array=[]
	for product in wants:
		for id in index.get(product,[]):options.append(id)
	if shop:
		for id in PROCESSING:
			if not wants.has(E.RECIPES[id].out):options.append(id)
	var ranked:Array=[]
	for id in options:
		var r:Dictionary=E.RECIPES[id]
		var held:int=stock.get(r.out,0)
		if not wants.has(r.out) and held>=4:continue
		var value:int=w.Trainer.stock_price(w.Trainer.trade_price(w,r.out,true),held+int(r.quantity),0)*int(r.quantity)
		var funded:=true
		for item in r["in"]:
			var keep:int=2 if w.Entities.Berries.wild_food(item) else Settlement.material_reserve(item) if item in Settlement.MATERIALS else 0
			var amount:int=r["in"][item]
			if int(stock.get(item,0))<amount+Settlement.sale_reserve(a,item,keep):funded=false;break
			value-=amount*w.Trainer.trade_price(w,item,false)
		if not funded or value<=0:continue
		var rate:=float(value)/maxi(1,int(r.minutes))
		ranked.append({"id":id,"rate":rate,"demand":int(wants.get(r.out,0))})
	ranked.sort_custom(func(x,y):return x.demand>y.demand if x.demand!=y.demand else x.rate>y.rate if x.rate!=y.rate else x.id<y.id)
	for plan in ranked:
		var recipe_id:String=plan.id
		var duration:=paid_craft(w,a,recipe_id,budget)
		if duration>0:return duration
	return 0

const CAREER_BALLS=["POKEBALL","GREATBALL","ULTRABALL"]
# Personal requests and observed sales share the same acquisition planner.
const SUPPLY_ITEMS=CAREER_BALLS+["POTION","ANTIDOTE","ECO_REFINED_METAL","ECO_RAW_METAL","ECO_DRESSING","ECO_CANTEEN","ECO_CANTEEN_FULL"]
static func career_due(w,a:Dictionary)->bool:
	return w.minute>=int(a.human_mind.get("career_review",0))

static func supply_work(w,a:Dictionary,bag:Dictionary,demand:Dictionary,budgets:Variant=null)->bool:
	var mind:Dictionary=a.human_mind
	var aim:String=mind.aim
	var pending:Dictionary={}
	if aim in SUPPLY_ITEMS:
		var held:int=ball_stock(bag) if aim in CAREER_BALLS else int(bag.get(aim,0))
		if held>0:mind.aim=""
		else:
			for item in (CAREER_BALLS if aim in CAREER_BALLS else [aim]):pending[item]=1
	elif aim=="":
		for item in demand:
			if item in SUPPLY_ITEMS:pending[item]=int(bag.get(item,0))+int(demand[item])
	if pending.has("ECO_CANTEEN_FULL") or pending.has("ECO_CANTEEN"):
		pending.erase("ECO_CANTEEN_FULL")
		if int(bag.get("ECO_CANTEEN_FULL",0))>0:
			pending.erase("ECO_CANTEEN")
			if aim in ["ECO_CANTEEN","ECO_CANTEEN_FULL"]:mind.aim=""
		elif int(bag.get("ECO_CANTEEN",0))>0:
			pending.erase("ECO_CANTEEN")
			if water_source(w,a,true):return true
		else:pending.ECO_CANTEEN=1
	if pending.is_empty():return false
	if career_supply(w,a,pending.keys(),1,budgets,pending):return true
	return aim in CAREER_BALLS and budgets==null and ball_stock(bag)==0 and visit_ball_market(w,a)

static func ball_stock(stock:Dictionary)->int:
	var total:=0
	for item in CAREER_BALLS:total+=int(stock.get(item,0))
	return total
# Team ownership is already protected by the native actor registry.
# Recruitment and travel may need the same executor before the first catch.
static func native_goal(a:Dictionary,trainers:Dictionary)->bool:
	if a.get("species_id","")!="HUMAN" or not a.alive or a.get("player_avatar",false):return false
	if a.has("region_journey"):return true
	return not Brain.Human.child(a) and ball_stock(trainers.get(owner(a),{}).get("bag",{}))>0

static func ball_for(w,b:Dictionary,stock:Dictionary)->String:
	for item in CAREER_BALLS:
		if int(stock.get(item,0))>0 and w.Trainer.Capture.compatible_ball(w.individual.species(b),item):return item
	return ""
# Make a real requested quantity using any already available legal recipe.
# No separate ball economy; ingredients, stations, labor and result are
# exclusively owned by the existing recipe/production transaction.
# One real route leg, using the same admission and route cursor as normal
# work. A distant resource remains a destination, not a teleport or free trip.
static func supply_path(w,a:Dictionary,site:Vector2i,radius:int,query:Dictionary)->Array:
	var here:Vector2i=w.pos(a.cell)
	var stands:Array=[]
	for d in w.DIRS:
		var q:Vector2i=site+d
		if w.inside(q) and w.walkable(q):stands.append(q)
	if stands.is_empty():return []
	if w.has_method("coarse_human_move"):return w.supply_path(a,stands,radius+1)
	w.RegionalMigration.Reach.supply_scope(w,a,query)
	var blocked:Dictionary=query.get("raw_blocked",{})
	stands.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	for stand:Vector2i in stands:
		if blocked.has(w.key(stand)):continue
		var path:Array=w.RegionalMigration.Reach.actor_route(w,a,stand,blocked,Rect2i(),query)
		if not path.is_empty():return path
	return []

static func resource_option(w,a:Dictionary,item:String,radius:int,query:Dictionary={"resident_supply":true})->Dictionary:
	var skip:Dictionary={}
	for limit in [mini(64,radius),radius]:
		for attempt in range(2):
			var fallback:=not skip.is_empty()
			var batch:=target_resource(w,a,item,limit,skip)
			for row in batch:
				skip[row.uid]=true
				if row.distance<=1:return row
				var path:=supply_path(w,a,w.pos(w.resources[row.uid].cell),limit,query)
				if path.is_empty():continue
				row.path=path;row.distance=path.size()+1
				return row
			if fallback or batch.size()<4:break
		if limit==radius:break
	return {}

static func supply_leg(w,a:Dictionary,site:Vector2i,radius:int,path:Array=[])->bool:
	if w.has_method("coarse_human_move"):return approach_site(w,a,site,radius)
	if path.is_empty():path=supply_path(w,a,site,radius,{"resident_supply":true})
	if path.is_empty():return false
	var count:int=mini(16,path.size())
	return begin_route(w,a,path[count-1],path.slice(0,count))

# Quotes are scoped to one decision. The execution path rechecks the
# actual seller, reserved stock, both wallets and paid time.
static func purchase_option(w,a:Dictionary,stock:Dictionary,item:String,count:int,goal:String,market:Dictionary,choices:Array,budgets:Variant)->void:
	var base:int=w.Trainer.trade_price(w,item,true)
	if base<=0 or count<1:return
	if not market.has("sellers"):
		market.sellers=[]
		market.cash=w.Trainer.money(w,owner(a))
		if market.cash>0 or Settlement.MATERIALS.any(func(id):return int(stock.get(id,0))>Settlement.sale_reserve(a,id,Settlement.material_reserve(id))):
			var here:Vector2i=w.pos(a.cell)
			for uid in Settlement.contacts(w,here,18):
				if uid==a.uid:continue
				var b:Dictionary=w.animals[uid]
				var distance:int=w.distance(here,w.pos(b.cell))
				if not Settlement.seller_available(w,a,b,budgets,distance):continue
				market.sellers.append({"actor":b,"distance":distance,"stock":E.counts(w,owner(b))})
	var key:=item+":"+str(count)
	if market.has(key):return
	market[key]=true
	for seller in market.sellers:
		var b:Dictionary=seller.actor
		var n:=mini(4,mini(count,Settlement.commercial_offer(w,b,seller.stock,item)))
		if n<1 or not Settlement.counter_open(w,b,item):continue
		var price:int=w.Trainer.stock_price(base,int(seller.stock[item]),int(stock.get(item,0)))
		var cost:=5.0+5.0*float(n*price)/maxi(price,market.cash)+2.0*maxi(0,seller.distance-3)
		if w.Defense.hazard_memory(w,a,w.pos(b.cell)):cost+=60.0*float(a.human_mind.traits.caution)
		if w.Tribes.bond(a,b,w.minute):cost-=0.05*float(a.human_mind.traits.sociability)
		choices.append({"step":{"item":item},"buy":n,"seller":b.uid,"rank":cost,"order":choices.size(),"goal":goal})

static func sort_choices(choices:Array)->void:
	choices.sort_custom(func(x,y):return x.rank<y.rank if x.rank!=y.rank else x.order<y.order)

static func career_supply(w,a:Dictionary,items:Array,desired:int=1,budgets:Variant=null,targets:Dictionary={})->bool:
	var budget:int=-1 if budgets==null else int(budgets[a.uid])
	var stock:=E.counts(w,owner(a))
	if items.all(func(item):return int(stock.get(item,0))>=int(targets.get(item,desired))):return false
	var choices:Array=[];var seen:Dictionary={}
	var reserve:=Brain.food_budget(w,a,stock,E.GOODS)
	var here:Vector2i=w.pos(a.cell)
	var B=w.Entities.Buildings
	# A region is a real supply market, not a 64-tile bubble. Public
	# production locations and mineral deposits use the existing world
	# index, and every distant visit still uses a paid physical leg.
	var radius:int=w.map_width+w.map_height
	var query:Dictionary=w.get_meta("human_contacts",{})
	if not query.has("workshops") or query.origin!=here or query.get("worker","")!=a.uid:
		query.worker=a.uid
		query.origin=here
		query.workshops=B.station_catalog(w,here,radius,true,a)
		query.materials={}
	var facilities:Dictionary=query.workshops
	# Only look for an ingredient after the recipe requests it. No local
	# crop is needed when a nearby seller can provide the missing input.
	var resource_queries:Dictionary=query.materials;var market:Dictionary={}
	var route_query:Dictionary={"resident_supply":true}
	for item in items:
		var target:int=targets.get(item,desired)
		if int(stock.get(item,0))>=target:continue
		purchase_option(w,a,stock,item,target-int(stock.get(item,0)),item,market,choices,budgets)
		var unavailable:Dictionary={}
		# Re-plan around real missing leaves; a crop still growing should
		# not freeze the rest of the production dependency chain.
		for attempt in range(8):
			var step:=Settlement.next_step(w,a,item,{},radius,target,unavailable,facilities)
			if step.kind in ["ready","blocked"]:break
			if step.kind=="power_wait":break
			var rank:=5.0
			var distance:=0;var site:=Vector2i(-1,-1)
			if step.kind=="collect":
				purchase_option(w,a,stock,step.item,maxi(1,int(step.get("quantity",1))),item,market,choices,budgets)
				if budgets==null and step.has("heat_site"):
					var key:String="heat:"+str(step.heat_site)
					if not seen.has(key):
						seen[key]=true
						choices.append({"step":{"kind":"service","heat_site":step.heat_site},"rank":5.0,"order":choices.size(),"leg":0,"distance":0,"goal":item})
					step.erase("heat_site")
				if not resource_queries.has(step.item):
					resource_queries[step.item]=resource_option(w,a,step.item,radius,route_query)
				var source:Dictionary=resource_queries[step.item]
				if source.is_empty():
					unavailable[step.item]=true;continue
				distance=int(source.distance);site=w.pos(w.resources[source.uid].cell)
				step.source=source.uid
				rank=5.0*maxi(1,int(step.get("quantity",1)))
			elif step.kind in ["craft","fuel"]:
				var station:String=step.item if step.kind=="fuel" else step.station
				if station!="" and facilities.has(station):
					distance=int(facilities[station].distance);site=w.pos(w.resources[facilities[station].uid].cell)
					rank+=5.0*maxi(0,int(facilities[station].get("fee",0)))
				if step.kind=="craft":
					rank+=float(E.RECIPES[step.recipe].minutes)*Brain.craft_efficiency(a.human_mind,step.recipe)-5.0
			rank+=2.0*maxi(0,distance-1)
			if site.x>=0 and w.Defense.hazard_memory(w,a,site):rank+=60.0*float(a.human_mind.traits.caution)
			var key:String=str(step.kind)+":"+str(step.get("recipe",step.item))
			if not seen.has(key):
				seen[key]=true
				choices.append({"step":step,"rank":rank,"order":choices.size(),"leg":mini(16,distance),"site":site,"distance":distance,"goal":item})
			break
	sort_choices(choices)
	var journey:Dictionary={}
	for row in choices:
		if row.has("buy"):
			if execute_purchase(w,a,row,budgets):
				a.human_mind.aim=row.goal;a.human_due=w.minute+5;return true
			continue
		if row.distance>1 and not Brain.travel_ready(w,a,reserve,row.leg):
			if journey.is_empty():journey=row
			continue
		if row.distance>18 and row.site.x>=0:
			var path:Array=resource_queries[row.step.item].path if row.step.has("source") else []
			if supply_leg(w,a,row.site,radius,path):
				a.human_mind.aim=row.goal;a.human_due=w.minute+5;receipt(w,a,"career_leg:"+row.step.item,true);return true
			continue
		var spent:=supply_step(w,a,row.step,budget,budgets,64,facilities)
		if spent>0:
			if budgets!=null and int(budgets[a.uid])==budget:budgets[a.uid]=budget-spent
			a.human_mind.aim=row.goal;a.human_due=w.minute+5;return true
		if row.step.kind=="place":
			# A crowded room is not a permanent placement veto: find an
			# actual legal adjacent building site, walk and retry.
			for d in w.DIRS:
				var q:Vector2i=here+d*2
				if not w.inside(q) or not w.walkable(q):continue
				if w.DIRS.any(func(e):return B.safe_cell(w,q+e,row.step.item)) and move_to(w,a,q,4):
					a.human_due=w.minute+5;return true
	if not journey.is_empty():
		var prep:=prepare_trip(w,a,journey.leg,budget,budgets)
		if prep>0:
			if budgets!=null and int(budgets[a.uid])==budget:budgets[a.uid]=budget-prep
			a.human_mind.aim=journey.goal;a.human_due=w.minute+5;return true
	return false

# An existing sellable finished ball is a service commitment. Keep the
# seller in the actual assigned shop outside the manufacturing window.
static func processing_stock(w,a:Dictionary,stock:Dictionary)->bool:
	for id in PROCESSING:
		var inputs:Dictionary=E.RECIPES[id]["in"]
		if inputs.keys().all(func(k):return int(stock.get(k,0))>=int(inputs[k])+Settlement.sale_reserve(a,k,2 if w.Entities.Berries.wild_food(k) else Settlement.material_reserve(k) if k in Settlement.MATERIALS else 0)):return true
	return false

static func workplace(w,job:Dictionary)->Dictionary:
	if job.get("region")!=str(w.get_meta("region_id","")) or not job.has("door"):return {}
	var door:Vector2i=w.pos(job.door)
	if not w.inside(door):return {}
	for row in w.totals.get("kanto_urban_v1",[]):
		if w.pos(row.door)==door:return row
	return {}

static func market_post(w,a:Dictionary)->Dictionary:
	var row:=workplace(w,a.human_mind.get("occupation",{}))
	var urban=preload("res://runtime/ecology/ecology_kanto_urban.gd")
	return row if not row.is_empty() and urban.JOBS.get(row.use)=="merchant" else {}

static func stocked_shop(w,a:Dictionary,stock:Dictionary,budgets:Variant=null)->bool:
	if not (ball_stock(stock)>0 or stock.get("POTION",0)>0 or stock.get("ANTIDOTE",0)>0):return false
	var room:=market_post(w,a)
	if room.is_empty():return false
	var here:Vector2i=w.pos(a.cell)
	var interior:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3])).grow(-1)
	if interior.has_point(here):
		rest_here(w,a,false);a.human_due=w.minute+5;return true
	var d:int=w.distance(here,w.pos(room.door))
	if d>18:
		if not Brain.travel_ready(w,a,Brain.food_budget(w,a,stock,E.GOODS),mini(16,d)):
			return prepare_trip(w,a,mini(16,d),-1 if budgets==null else int(budgets[a.uid]),budgets)>0
		if supply_leg(w,a,w.pos(room.door),64):return true
	return urban_access(w,a,room)

static func merchant_work(w,a:Dictionary,career_window:bool=false,budgets:Variant=null)->bool:
	if not Settlement.eligible(w,a):return false
	if a.human_mind.has("procurement"):return false
	var stock:=E.counts(w,owner(a))
	# Shop inventory is the original merchant's personal bag. Restock from
	# finite nearby resources; never fabricate sale stock.
	var reserve:=Brain.food_budget(w,a,stock,E.GOODS)
	var goal:float=w.Profiles.Size.DAILY_MEALS*w.Profiles.Size.MEAL_HUNGER
	if reserve.food<goal and not career_window:return food_within(w,a,32,true,goal)
	# The public gym/league is a known local customer, while visible
	# travellers provide specific live demand. Keep a small sellable stock
	# of any supported ball, not only the locally unavailable red apricorn.
	var demand_ball:=false
	for row in w.totals.get("kanto_urban_v1",[]):
		if row.use in ["道馆","联盟"]:demand_ball=true;break
	var demand_medicine:Dictionary={}
	var peers:Array=Settlement.contacts(w,w.pos(a.cell),18).map(func(uid):return w.animals[uid])
	var avatar:Dictionary=w.animals.get(w.get_meta("direct_control_uid",""),{})
	if avatar.get("player_avatar",false):peers.append(avatar)
	for peer in peers:
		if peer.species_id!="HUMAN" or peer.uid==a.uid or not peer.alive or peer.hp<=0:continue
		if not peer.get("player_avatar",false) and w.Trainer.team(w,owner(peer)).is_empty():continue
		if not w.Defense.human_visible(w,a,peer):continue
		var peer_stock:=E.counts(w,owner(peer))
		if w.Trainer.slot(w,owner(peer))>=0 and ball_stock(peer_stock)<2:demand_ball=true
		for uid in w.Trainer.team(w,owner(peer)):
			var partner:Dictionary=w.animals.get(uid,{})
			if partner.is_empty() or not partner.alive:continue
			if partner.hp>0 and w.Vitals.percent(partner)<85 and int(peer_stock.get("POTION",0))<1:demand_medicine.POTION=true
			if partner.status=="POISON" and int(peer_stock.get("ANTIDOTE",0))<1:demand_medicine.ANTIDOTE=true
	if not demand_medicine.is_empty() and career_supply(w,a,demand_medicine.keys(),3,budgets):return true
	if demand_ball and ball_stock(stock)==0 and career_supply(w,a,CAREER_BALLS,3,budgets):return true
	return stocked_shop(w,a,stock,budgets)

# A vacant public workplace is an ordinary occupation, not a new worker
# or a salary. Count detailed and parked incumbents by their original UID.
static func open_room(w,row:Dictionary)->bool:
	var B=w.Entities.Buildings
	var gate:Dictionary=B.layer_at(w,w.pos(row.door),2)
	return B.live(w,gate) and gate.building.get("builder","")=="trainer:public_works" and B.gate(B.type_of(gate))

# Scoped to one decision batch. Keep only ids, never actor or bag copies.
static func occupancy(w,region:String)->Dictionary:
	var scope:Dictionary=w.get_meta("human_contacts",{}).get("occupancy",{})
	if scope.has("homes"):return scope
	var family=load("res://runtime/ecology/ecology_human_family.gd")
	scope.homes={};scope.jobs={}
	for who in w.trainers:
		if not who.begins_with(PREFIX):continue
		var b:Dictionary=family.lookup(w,who.trim_prefix(PREFIX))
		if b.is_empty() or not b.alive:continue
		var address:Dictionary=b.human_mind.home
		if address.get("region","")==region:
			var at:Vector2i=w.pos(address.cell)
			if not scope.homes.has(at):scope.homes[at]=[]
			scope.homes[at].append(b.uid)
		var assigned:Dictionary=b.human_mind.get("occupation",{})
		if assigned.get("region","")==region and assigned.role!="resident":
			var door:Vector2i=w.pos(assigned.door)
			scope.jobs[door]=int(scope.jobs.get(door,0))+1
	return scope

static func vacant_workplaces(w,a:Dictionary)->Array:
	var region:String=str(w.get_meta("region_id",""))
	var rows:Array=w.totals.get("kanto_urban_v1",[])
	if rows.is_empty() or region=="":return []
	var job:Dictionary=a.human_mind.get("occupation",{})
	if job.get("region",region)!=region:job={}
	var roaming:bool=Adventure.room(w,a).is_empty() and not Adventure.committed(w,a) and not w.Trainer.team(w,owner(a)).is_empty()
	var home:Dictionary=a.human_mind.get("home",{})
	var housing:bool=home.get("region","")!=region or w.Entities.Buildings.housing(w,w.pos(home.cell))==0 and not rows.any(func(row):return row.use=="\u4f4f\u5b85" and row.entry==home.cell and open_room(w,row))
	var hiring:bool=job.get("role","resident")=="resident" or roaming
	var current:String=job.get("role","resident")
	var review:bool=not hiring and career_due(w,a) and not Adventure.committed(w,a)
	if review and a.human_mind.memories.any(func(m):return m.region==region and m.task.begins_with("career:") and int(m.minute)+1440>w.minute):review=false
	if not hiring and not housing and not review:return []
	var scores:=Brain.interests(a.human_mind,region,w.minute)
	var retained:=-INF
	if review and rows.any(func(r):return r.door==job.door and open_room(w,r)):
		retained=float(scores.get(current,0.0))+6.0-w.distance(w.pos(a.cell),w.pos(job.door))*0.25
	var grades:Dictionary={}
	if roaming and w.has_method("advance_realtime") and w.RegionalMigration.rival_destination(w,a)!="":return []
	var urban=load("res://runtime/ecology/ecology_kanto_urban.gd")
	var family=load("res://runtime/ecology/ecology_human_family.gd")
	var occupied:=occupancy(w,region)
	var here:Vector2i=w.pos(a.cell)
	var available:Array=[]
	for row in rows:
		var role:String=urban.JOBS.get(row.use,"resident")
		if w.distance(here,w.pos(row.door))>46:continue
		if row.use=="\u4f4f\u5b85":
			if not housing or occupied.homes.get(w.pos(row.entry),[]).size()>=urban.resident_capacity(row):continue
		else:
			if not (hiring or review) or role=="resident" or review and row.door==job.door:continue
			var capacity:int=urban.job_capacity(row)
			if int(occupied.jobs.get(w.pos(row.door),0))>=capacity:continue
		if not open_room(w,row):continue
		var door:Vector2i=w.pos(row.door)
		var grade:float=32.0 if role=="resident" else float(scores.get(role,0.0))
		if role=="resident":
			for uid in occupied.homes.get(w.pos(row.entry),[]):
				var b:Dictionary=family.lookup(w,uid)
				if b.is_empty() or uid==a.uid:continue
				if uid in a.parents or a.uid in b.parents or w.Tribes.bond(a,b,w.minute) and w.Tribes.bond(b,a,w.minute):
					grade+=12.0;break
		grade-=0.25*w.distance(here,door)+3.0*int(occupied.jobs.get(door,0))
		if w.Defense.hazard_memory(w,a,door):grade-=30.0*float(a.human_mind.traits.caution)
		if role!="resident" and grade<=retained:continue
		grades[door]=grade
		available.append(row)
	available.sort_custom(func(x,y):
		var dx:Vector2i=w.pos(x.door)
		var dy:Vector2i=w.pos(y.door)
		return grades[dx]>grades[dy] if grades[dx]!=grades[dy] else dx<dy)
	return available

static func vacant_work(w,a:Dictionary)->bool:
	if a.get("player_avatar",false) or int(a.age)<Brain.Human.MATURITY or not Settlement.eligible(w,a) or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return false
	var here:Vector2i=w.pos(a.cell)
	var vacancies:=vacant_workplaces(w,a)
	if vacancies.is_empty() and career_due(w,a) and a.human_mind.get("occupation",{}).get("role","resident")=="resident":
		var region:String=str(w.get_meta("region_id","local"))
		if not a.human_mind.memories.any(func(m):return m.region==region and m.task=="no_vacancy" and w.minute-int(m.minute)<60):
			Brain.remember(a.human_mind,"no_vacancy",false,region,w.minute)
	for row in vacancies:
		var box:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3]))
		if box.grow(-1).has_point(here) and w.distance(here,w.pos(row.door))>1:
			var urban=load("res://runtime/ecology/ecology_kanto_urban.gd")
			w.get_meta("human_contacts",{}).get("occupancy",{}).clear()
			if row.use=="\u4f4f\u5b85":
				a.human_mind.home={"region":str(w.get_meta("region_id","")),"cell":row.entry.duplicate()}
				receipt(w,a,"residence_arrival",true)
				return true
			var role:String=urban.JOBS[row.use]
			var old:String=a.human_mind.get("occupation",{}).get("role","resident")
			receipt(w,a,"career:"+role,true)
			if old!=role:w.event("human_career_change",a.uid,{"from":old,"to":role,"door":row.door.duplicate()})
			a.human_mind.occupation={"region":str(w.get_meta("region_id","")),"door":row.door.duplicate(),"role":role}
			receipt(w,a,"workplace:"+role,true)
			if role=="merchant":receipt(w,a,"market_arrival",true)
			w.event("urban_work_arrival",a.uid,{"role":role,"door":row.door.duplicate(),"cell":a.cell.duplicate()})
			return true
		if urban_access(w,a,row):return true
	return false

static func urban_work(w,a:Dictionary)->bool:
	var job:Dictionary=a.human_mind.get("occupation",{})
	var row:=workplace(w,job)
	if row.is_empty() or not open_room(w,row):return false
	# Continue a commute on ordinary work deadlines, even when not aligned
	# to the exact hour. A successful arrival suppresses redundant trips.
	if a.human_mind.memories.any(func(m):return m.task=="workplace:"+job.role and m.ok and int(m.minute)>w.minute-60):return false
	if urban_access(w,a,row):return true
	var here:Vector2i=w.pos(a.cell)
	var box:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3]))
	if not box.grow(-1).has_point(here):return false
	if not a.human_mind.memories.any(func(m):return m.task=="workplace:"+job.role and m.minute>=w.minute-60):
		receipt(w,a,"workplace:"+job.role,true)
		if preload("res://runtime/ecology/ecology_kanto_urban.gd").JOBS.get(row.use)=="merchant":receipt(w,a,"market_arrival",true)
		w.event("urban_work_arrival",a.uid,{"role":job.role,"door":job.door.duplicate(),"cell":a.cell.duplicate()})
	# Arrival is not production and pays no wages. Actual tasks follow.
	return false

# Trainer chooses from actual known moves and anatomical capabilities.
# Preference uses real individual stats/nature, not an assigned universal
# move or artificially awarded mastery.
static func training_choice(w,p:Dictionary)->Dictionary:
	return training_plan(w,p).get("recipe",{})

static func training_plan(w,p:Dictionary)->Dictionary:
	var P=w.Realtime.Program
	var active:Dictionary=p.get("skill_research",{})
	var current:Dictionary=active.get("recipe",{})
	var current_legal:bool=not current.is_empty() and P.target_recipe(current) and P.knows(w,p,current) and P.stage_ready(w,p,current)
	var all:Dictionary=P.records(p)
	var explore:bool=false
	if current_legal:
		var mastered:bool=int(active.hits)>=P.MASTERY_HITS
		var exhausted:bool=int(active.trials)>=12 and not mastered
		# A mastered learner first equips the actual learned skill. Only
		# paid performance and individual curiosity permit a new hypothesis.
		explore=(exhausted or mastered and active.equipped and w.Realtime.Traits.curiosity(p)>=58.0) and w.optional_due(p,60) and not P.target_cast_active(w,p.uid) and P.library_room(all)
		if not explore:return {"recipe":current,"method":""}
	if explore:
		var inherited:Dictionary=P.inherited_candidate(w,p)
		if P.target_recipe(inherited) and P.stage_ready(w,p,inherited):return {"recipe":inherited,"method":""}
		var lesson:Dictionary=P.mentor_offer(w,p)
		if not lesson.is_empty() and P.target_recipe(lesson.recipe) and P.stage_ready(w,p,lesson.recipe):return {"recipe":lesson.recipe,"method":"","mentor":true}
		var candidate:Dictionary=P.candidate_selection(w,p)
		if not candidate.is_empty() and P.target_recipe(candidate.recipe) and P.knows(w,p,candidate.recipe) and P.stage_ready(w,p,candidate.recipe):return candidate
	var candidates:Array=[]
	var stats:Dictionary=w.individual.stats(p)
	var preferred:String=P.Wisdom.dominant(p)
	for slot in p.moves:
		var recipe:Dictionary=P.training_recipe(w,p,slot.id)
		if recipe.is_empty() or not P.target_recipe(recipe) or P.attack_power(w,recipe)<=0 or not P.stage_ready(w,p,recipe) or explore and all.has(P.recipe_key(recipe)):continue
		var move:Dictionary=w.individual.catalog.get_record("moves",recipe.base)
		var attack:float=float(stats.get("SPECIAL_ATTACK" if int(move.get("category",0))==1 else "ATTACK",1))
		var familiarity:=1.15 if preferred!="" and P.Wisdom.style(recipe)==preferred else 1.0
		candidates.append({"recipe":recipe,"score":attack*sqrt(maxf(1.0,P.attack_power(w,recipe)))*familiarity})
	for part in w.Profiles.get_profile(p).get("parts",[]):
		var recipe:Dictionary=P.compile({"carrier":"part_contact","part":part,"mix":{"NORMAL":100}})
		if recipe.is_empty() or not P.target_recipe(recipe) or not P.knows(w,p,recipe) or P.attack_power(w,recipe)<=0 or not P.stage_ready(w,p,recipe) or explore and all.has(P.recipe_key(recipe)):continue
		candidates.append({"recipe":recipe,"score":float(stats.ATTACK)*sqrt(maxf(1.0,P.attack_power(w,recipe)))*(1.15 if preferred=="close" else 1.0)})
	candidates.sort_custom(func(x,y):return x.score>y.score if x.score!=y.score else P.recipe_key(x.recipe)<P.recipe_key(y.recipe))
	if not candidates.is_empty():return {"recipe":candidates[0].recipe,"method":""}
	return {"recipe":current,"method":""} if current_legal else {}

# Trainer rivalry is a resident task, not a separate combat engine.
# Reuse the real party, trainer command range, consent and native venue.
static func contest_people_ready(w,a:Dictionary,b:Dictionary)->bool:
	if not w.has_method("advance_realtime") or not w.Tribes.Diplomacy.available(w,a,b):return false
	if Brain.Human.child(a) or not Settlement.eligible(w,b) or b.get("player_avatar",false):return false
	if not a.get("player_avatar",false) and not Settlement.eligible(w,a):return false
	return not w.Trainer.team(w,owner(b)).is_empty() and w.Tribes.Traits.willing(a,b,"social") and w.Tribes.Traits.willing(b,a,"social")

static func contest_offer(w,a:Dictionary,b:Dictionary,selected:String="",official:bool=false,rematch:bool=false)->Dictionary:
	if not contest_people_ready(w,a,b):return {}
	var scope:Dictionary=Adventure.official(w,a,b,rematch) if official else {}
	if official and scope.is_empty():return {}
	if not official and (Adventure.committed(w,a) or Adventure.committed(w,b)):return {}
	if not scope.get("continuing",false) and (Adventure.recent_rival(a,b,w.minute) or Adventure.recent_rival(b,a,w.minute)):return {}
	var first:Array=w.Trainer.team(w,owner(a)) if selected=="" else [selected]
	if official:first=first.filter(func(uid):return uid in scope.first)
	var second:Array=[scope.foe] if official else w.Trainer.team(w,owner(b))
	var venue:Dictionary=Adventure.room(w,b) if official else {}
	var best:Dictionary={};var score:int=1000000
	for uid in first:
		var x:Dictionary=w.animals.get(uid,{})
		if x.is_empty() or not w.Realtime.Command.hear(w,owner(a),w.pos(a.cell),x) or not w.Combat.trainer_challenge_ready(w,x):continue
		for foe in second:
			var y:Dictionary=w.animals.get(foe,{})
			if y.is_empty() or not w.Realtime.Command.hear(w,owner(b),w.pos(b.cell),y) or not w.Combat.trainer_challenge_ready(w,y):continue
			if official and (not Adventure.inside_room(w,x,venue) or not Adventure.inside_room(w,y,venue)):continue
			var dist:int=w.distance(w.pos(x.cell),w.pos(y.cell))
			if dist>5 or not w.Tribes.Traits.willing(x,y,"social") or not w.Tribes.Traits.willing(y,x,"social"):continue
			var rank:int=absi(int(x.level)-int(y.level))*6+dist
			if rank<score:score=rank;best={"first":uid,"second":foe,"scope":scope}
	return best

static func contest_start(w,a:Dictionary,b:Dictionary,selected:String="",official:bool=false,rematch:bool=false)->bool:
	var offer:=contest_offer(w,a,b,selected,official,rematch)
	if offer.is_empty() or not w.Combat.start(w,offer.first,offer.second,false,owner(a)):return false
	var sid:String=w.duel_of(offer.first)
	if sid=="" or not w.duels.has(sid):return false
	Adventure.begin_round(w,a,b,sid,offer)
	w.event("trainer_contest_started",a.uid,{"session":sid,"other":b.uid,"first":offer.first,"second":offer.second,"scope":offer.scope.duplicate(true)})
	for h in [a,b]:
		receipt(w,h,"contest_start",true)
		h.human_due=maxi(int(h.human_due),w.minute+15)
	return true

static func contest_settle(w,s:Dictionary,result:String,rows:Dictionary)->Array:
	if s.get("trainer_bout","")=="" or s.ids.size()!=2:return []
	for e in w.recent_events("trainer_contest_started"):
		var d:Dictionary=e.data
		if d.get("session")!=s.id or d.get("first")!=s.ids[0] or d.get("second")!=s.ids[1]:continue
		var a:Dictionary=w.animals.get(e.uid,{});var b:Dictionary=w.animals.get(d.other,{})
		if a.is_empty() or b.is_empty() or not a.has("human_mind") or not b.has("human_mind"):return []
		if owner(a)!=s.trainer_bout or not w.Trainer.owned(w.animals[s.ids[0]],owner(a)) or not w.Trainer.owned(w.animals[s.ids[1]],owner(b)):return []
		if w.recent_events("trainer_contest_finished").any(func(q):return q.data.get("session")==s.id):return []
		if rows.is_empty():
			Adventure.settle_round(w,a,b,s,"",d.get("scope",{}));return []
		var winner: String=""
		if result=="knockout":
			for i in [0,1]:
				if rows.get(s.ids[i],{}).get("ko",false) and int(w.animals[s.ids[1-i]].hp)==0 and int(w.animals[s.ids[i]].hp)>0:winner=[a.uid,b.uid][i]
		w.event("trainer_contest_finished",a.uid,{"session":s.id,"other":b.uid,"winner":winner,"result":result})
		for h in [a,b]:
			var other:String=b.uid if h.uid==a.uid else a.uid
			receipt(w,h,("contest_practice:" if winner=="" else ("contest_win:" if winner==h.uid else "contest_loss:"))+other,true)
			if result in ["knockout","round_limit"]:Adventure.note(h,other,"draws" if winner=="" else "wins" if winner==h.uid else "losses",w.minute)
		Adventure.settle_round(w,a,b,s,winner,d.get("scope",{}))
		return [owner(a),owner(b)]
	return []

# Official challenges never teleport the opponent. The original party
# deployment/physical following owns movement, and player chooses own slot.
# A radius-two release from the interior staging area cannot select an
# outside tile. The ordinary ball release remains the only UID owner.
static func release_in_venue(w,h:Dictionary,member:Dictionary,venue:Dictionary)->bool:
	if member.is_empty() or not w.Trainer.contained(member) or member.hp<=0 or venue.is_empty():return false
	var inner:=Rect2i(int(venue.rect[0]),int(venue.rect[1]),int(venue.rect[2]),int(venue.rect[3])).grow(-1)
	var staging:=inner.grow(-2)
	if staging.size.x<=0 or staging.size.y<=0:return false
	var here:Vector2i=w.pos(h.cell)
	var spots:Array=[]
	for y in range(staging.position.y,staging.end.y):
		for x in range(staging.position.x,staging.end.x):
			var at:=Vector2i(x,y)
			if not w.walkable(at):continue
			var clear:=false
			for dy in range(-2,3):
				for dx in range(-2,3):
					if maxi(absi(dx),absi(dy))!=2:continue
					var p:=at+Vector2i(dx,dy)
					if w.SpatialMotion.landing_clear(w,member,p) and (not w.Profiles.aquatic_resident(member) or w.Entities.Basins.supports(w,member,p)):clear=true;break
				if clear:break
			if clear:spots.append(at)
	if here in spots:
		if not w.Trainer.release_actor(w,owner(h),here,member.uid):return false
		w.Trainer.set_mode(w,owner(h),member.uid,"follow")
		receipt(w,h,"challenge_deploy",true);return true
	# Never drive the actual player avatar without a movement command.
	if h.get("player_avatar",false) or h.has("rt_walk"):return false
	spots.sort_custom(func(x,y):return w.distance(here,x)<w.distance(here,y))
	for at in spots:
		if move_to(w,h,at,16):return true
	return false

static func prepare_challenge(w,a:Dictionary,b:Dictionary,rematch:bool=false,selected:String="")->bool:
	var scope:Dictionary=Adventure.official(w,a,b,rematch)
	if scope.is_empty() or Brain.Human.child(a) or not Settlement.eligible(w,b) or not w.Tribes.Traits.willing(a,b,"social") or not w.Tribes.Traits.willing(b,a,"social"):return false
	if not scope.continuing and (Adventure.recent_rival(a,b,w.minute) or Adventure.recent_rival(b,a,w.minute)):return false
	var p:Dictionary=w.animals.get(scope.foe,{})
	if p.is_empty() or p.hp<=0 or w.duel_of(p.uid)!="":return false
	var who:=owner(b)
	var venue:Dictionary=Adventure.room(w,b)
	if scope.continuing:
		for defeated in Adventure.active_series(w,a).get("second",[]):
			if defeated in scope.second:continue
			var old:Dictionary=w.animals.get(defeated,{})
			if old.is_empty() or not old.alive or old.hp>0 or w.Trainer.contained(old):continue
			if w.Trainer.recall(w,who,w.pos(b.cell),defeated):return true
	if selected!="" and selected in scope.first:
		var own:Dictionary=w.animals.get(selected,{})
		if not own.is_empty() and w.Trainer.contained(own):
			if release_in_venue(w,a,own,venue):return true
	if w.Trainer.contained(p):return release_in_venue(w,b,p,venue)
	if not Adventure.inside_room(w,p,venue):
		return w.Trainer.set_mode(w,who,p.uid,"follow")
	# Same native motor and route; no special tournament movement model.
	# Close the remaining gap inside the real room if the reserve is distant.
	if p.has("rt_walk") or p.has("rt_space"):return false
	var current:Vector2i=w.pos(p.cell)
	for uid in scope.first:
		if selected!="" and uid!=selected:continue
		var x:Dictionary=w.animals.get(uid,{})
		if x.is_empty() or not Adventure.inside_room(w,x,venue) or not w.Combat.trainer_challenge_ready(w,x):continue
		var target:Vector2i=w.pos(x.cell)
		if w.distance(current,target)<=5 and w.Realtime.Command.hear(w,who,w.pos(b.cell),p):continue
		var sites:Array=[]
		for d in w.DIRS:
			for n in [2,3]:
				var q:Vector2i=target+d*n
				if not Rect2i(int(venue.rect[0]),int(venue.rect[1]),int(venue.rect[2]),int(venue.rect[3])).grow(-1).has_point(q) or not w.walkable(q) or w.distance(q,w.pos(b.cell))>5:continue
				if w.SpatialMotion.landing_clear(w,p,q):sites.append(q)
		sites.sort_custom(func(q,r):return w.distance(current,q)<w.distance(current,r))
		var blockers:Dictionary=w.ground_blockers(p.uid)
		for q in sites.slice(0,3):
			var route:Array=w.route(current,q,false,blockers)
			if not route.is_empty() and w.Motor.queue_ground(w,p,route[0],"crawl"):return true
	return false

# Travelling trainers unpack one healthy companion using the existing ball
# release owner; the normal battle offer still requires physical contact.
# A challenge may be offered before the rival's party is outside its
# balls. Admission, native deployment, and actual combat remain distinct.
static func rival_ready(w,a:Dictionary,b:Dictionary,selected:String="")->bool:
	if not contest_people_ready(w,a,b) or Adventure.committed(w,a) or Adventure.committed(w,b) or Adventure.recent_rival(a,b,w.minute) or Adventure.recent_rival(b,a,w.minute):return false
	for h in [a,b]:
		var ids:Array=w.Trainer.team(w,owner(h))
		if h.uid==a.uid and selected!="":ids=ids.filter(func(uid):return uid==selected)
		if not ids.any(func(uid):
			var p:Dictionary=w.animals.get(uid,{})
			return not p.is_empty() and p.alive and p.hp>0 and not p.is_egg and not w.Trainer.stored(p) and w.duel_of(uid)=="" and int(p.get("spar_retry",0))<=w.minute):return false
	return true

static func prepare_rival(w,a:Dictionary,b:Dictionary,selected:String="")->bool:
	if not rival_ready(w,a,b,selected):return false
	if rival_deploy(w,b):return true
	var who:=owner(b)
	for uid in w.Trainer.team(w,who):
		var p:Dictionary=w.animals.get(uid,{})
		if p.is_empty() or not p.alive or p.hp<=0 or p.is_egg or w.Trainer.contained(p) or w.duel_of(uid)!="" or w.Defense.active(p):continue
		if not w.Realtime.Command.hear(w,who,w.pos(b.cell),p):
			if w.Trainer.set_mode(w,who,uid,"follow"):return true
		elif not p.has("rt_walk") and not p.has("rt_space"):
			for id in w.Trainer.team(w,owner(a)):
				if selected!="" and id!=selected:continue
				var x:Dictionary=w.animals.get(id,{})
				if x.is_empty() or not w.Combat.trainer_challenge_ready(w,x) or w.distance(w.pos(p.cell),w.pos(x.cell))<=5:continue
				for dir in w.DIRS:
					var q:Vector2i=w.pos(x.cell)+dir*2
					if w.distance(q,w.pos(b.cell))>5 or not w.walkable(q) or not w.SpatialMotion.landing_clear(w,p,q):continue
					var route:Array=w.route(w.pos(p.cell),q,false,w.ground_blockers(uid))
					if not route.is_empty() and w.Motor.queue_ground(w,p,route[0],"crawl"):return true
	return false

static func rival_deploy(w,a:Dictionary)->bool:
	if a.get("player_avatar",false) or not Settlement.eligible(w,a) or Adventure.committed(w,a):return false
	var who:=owner(a);var team:Array=w.Trainer.team(w,who)
	for uid in team:
		var p:Dictionary=w.animals.get(uid,{})
		if not p.is_empty() and p.alive and p.hp>0 and not p.is_egg and not w.Trainer.contained(p):return false
	for uid in team:
		var p:Dictionary=w.animals.get(uid,{})
		if p.is_empty() or not p.alive or p.hp<=0 or p.is_egg or not w.Trainer.contained(p) or int(p.get("spar_retry",0))>w.minute:continue
		if w.Trainer.release_actor(w,who,w.pos(a.cell),uid):
			w.Trainer.set_mode(w,who,uid,"follow");S.spend(a,0.5);receipt(w,a,"rival_deploy",true);return true
	return false

static func rival_work(w,a:Dictionary)->bool:
	if not w.has_method("advance_realtime") or not career_due(w,a):return false
	if not Settlement.eligible(w,a) or w.Trainer.team(w,owner(a)).is_empty():return false
	var series:Dictionary=Adventure.active_series(w,a)
	var candidates:Array=[]
	for b in w.Birds.Life.Perception.candidates(w,a,128.0):
		if b.get("species_id","")!="HUMAN" or b.uid==a.uid:continue
		if b.get("player_avatar",false):
			# A known rival can approach the avatar, but only the player
			# can accept a challenge and command the player's own team.
			if series.is_empty() and not w.Trainer.team(w,owner(b)).is_empty() and not Adventure.recent_rival(a,b,w.minute) and (Adventure.rivalry_score(a,b)>0 or Adventure.room(w,a).is_empty() and a.human_mind.traits.ambition>=0.6):
				var dist:int=w.distance(w.pos(a.cell),w.pos(b.cell))
				if dist>2 and dist<=8 and approach_site(w,a,w.pos(b.cell),10):return true
				if dist<=2 and rival_deploy(w,a):return true
				if dist<=2 and not a.human_mind.memories.any(func(m):return m.task=="rival_invitation:"+b.uid and w.minute-int(m.minute)<180):
					receipt(w,a,"rival_invitation:"+b.uid,true)
					w.event("trainer_rival_invitation",a.uid,{"other":b.uid,"region":str(w.get_meta("region_id",""))})
					return true
			continue
		if not b.has("human_mind") or w.Trainer.team(w,owner(b)).is_empty():continue
		if w.distance(w.pos(a.cell),w.pos(b.cell))<=3:candidates.append(b)
	candidates.sort_custom(func(x,y):
		var sx:int=Adventure.rivalry_score(a,x);var sy:int=Adventure.rivalry_score(a,y)
		return sx>sy if sx!=sy else str(x.uid)<str(y.uid))
	for b in candidates:
		var scope:Dictionary=Adventure.official(w,a,b)
		if not scope.is_empty():
			if contest_start(w,a,b,"",true):return true
			if prepare_challenge(w,a,b):return true
			for uid in scope.first:
				var member:Dictionary=w.animals.get(uid,{})
				if release_in_venue(w,a,member,Adventure.room(w,b)):return true
	if series.is_empty() and Adventure.room(w,a).is_empty() and w.minute%1440>=480 and w.minute%1440<1200:
		var progress:Dictionary=Adventure.progress(a)
		var atlas=Adventure.Atlas
		var region:String=str(w.get_meta("region_id",""))
		if atlas.valid_id(region):
			var site:String=atlas.Layout.site_at(atlas.point(region))
			var badges:Dictionary=progress.get("badges",{})
			var league:bool=site=="league" and badges.size()==Adventure.GYMS.size() and progress.get("league",[]).size()<Adventure.LEAGUE_ROUNDS
			if league or Adventure.GYMS.has(site) and not badges.has(site):
				for venue in w.totals.get("kanto_urban_v1",[]):
					if venue.use!=("\u8054\u76df" if league else "\u9053\u9986"):continue
					var distance:int=w.distance(w.pos(a.cell),w.pos(venue.door))
					if not Adventure.inside_room(w,a,venue):
						var reserve:=Brain.food_budget(w,a,E.counts(w,owner(a)),E.GOODS)
						if not Brain.travel_ready(w,a,reserve,mini(48,distance)):return prepare_trip(w,a,mini(48,distance))>0
						if distance>48:return supply_leg(w,a,w.pos(venue.door),distance)
						if urban_access(w,a,venue):return true
						break
					var beaten:Array=progress.get("league",[]).map(func(win):return win.opponent) if league else []
					var hosts:Array=Adventure.league_roster(w,venue,a,beaten)
					if hosts.is_empty():break
					var host:Dictionary=w.animals.get(hosts[0] if league else hosts.back(),{})
					if not host.is_empty() and Adventure.inside_room(w,host,venue) and w.distance(w.pos(a.cell),w.pos(host.cell))>2 and approach_site(w,a,w.pos(host.cell),24):return true
					break
	for b in candidates.slice(0,2):
		if series.is_empty() and not Adventure.recent_rival(a,b,w.minute) and not Adventure.recent_rival(b,a,w.minute):
			if contest_start(w,a,b):return true
			if prepare_rival(w,a,b):return true
			if Adventure.room(w,a).is_empty() and rival_deploy(w,a):return true
	return false

# Same production/physical interaction/berry offering owners as the player.
# One local acquisition attempt per hour; do not create a party from thin air.
# Pack the real team using the normal ball transaction, one paid local
# action at a time. Only a ready, non-office trainer may depart.
static func prepare_rival_trip(w,a:Dictionary)->bool:
	var M=w.RegionalMigration
	if not w.has_method("advance_realtime") or not w.get_meta("regional_migration_enabled",false) or not Settlement.eligible(w,a) or not M.market_due(w,a,false,false,true):return false
	var touring:bool=M.travelling_trainer(w,a)
	if not touring and not w.Trainer.team(w,owner(a)).is_empty():return false
	var who:=owner(a)
	var here:Vector2i=w.pos(a.cell)
	var distance:int=M.market_distance(w,a)
	var offer:Dictionary=M.choose(w,a) if distance<=48 else {}
	var leg_path:Array=[]
	var leg:int=distance+10
	# Follow the paid path prefix without solving the same leg twice.
	# The final migration gate and its cooldown still apply unchanged.
	if offer.is_empty():
		var to:String=M.travel_exit(w,a)
		if to=="":
			if distance<=48:return false
			to=M.inland_exit(w,a)
		if to=="":return false
		var d:Vector2i=M.delta(str(w.get_meta("region_id")),to)
		var road=preload("res://runtime/ecology/ecology_kanto_transport.gd")
		var blocked:Dictionary=w.ground_blockers(a.uid)
		for attempt in range(2):
			var edge:Vector2i=here if attempt==0 else road.edge(w,d)
			var along:int=edge.y if d.x!=0 else edge.x
			var q:Vector2i=M.edge_cell(w,a,d,along)
			if not w.inside(q):continue
			var path:Array=M.Reach.actor_route(w,a,q,blocked)
			if path.is_empty():continue
			var count:int=mini(24,path.size())
			leg_path=path.slice(0,count);leg=count+10
			break
		if leg_path.is_empty():return false
	else:
		leg=w.distance(here,w.pos(offer.goal))+10
	if not Brain.travel_ready(w,a,M.travel_stock(w,a),leg):return prepare_trip(w,a,leg)>0
	for uid in w.Trainer.team(w,who):
		var p:Dictionary=w.animals.get(uid,{})
		if p.is_empty() or w.Trainer.contained(p):continue
		if w.duel_of(uid)!="" or w.Defense.active(p):return false
		if w.Trainer.recall(w,who,here,uid):
			S.spend(a,0.5);receipt(w,a,"rival_trip_pack",true);return true
		return w.Trainer.set_mode(w,who,uid,"follow")
	if not leg_path.is_empty():return begin_route(w,a,leg_path.back(),leg_path)
	return false
# Buy an actually advertised career supply, or walk to a visible seller.
# Existing exchange owns both wallets, inventory, contact and work cost.
static func execute_purchase(w,a:Dictionary,row:Dictionary,budgets:Variant)->bool:
	if budgets!=null and int(budgets.get(a.uid,0))<5:return false
	var b:Dictionary=w.animals.get(row.seller,{})
	if b.is_empty():return false
	if w.distance(w.pos(a.cell),w.pos(b.cell))>3:return approach_site(w,a,w.pos(b.cell),18)
	return paid_commercial_work(w,a,-1 if budgets==null else int(budgets[a.uid]),budgets,row.step.item,row.buy,row.seller)>0

static func buy_career_supply(w,a:Dictionary,item:String,quantity:int=1,budgets:Variant=null)->bool:
	var choices:Array=[]
	purchase_option(w,a,E.counts(w,owner(a)),item,quantity,item,{},choices,budgets)
	sort_choices(choices)
	for row in choices:
		if execute_purchase(w,a,row,budgets):return true
	return false

# A trainer may visit the known public market without knowing its
# inventory. The sale still requires real contact, stock and exact payment.
static func visit_ball_market(w,a:Dictionary)->bool:
	if not w.has_method("advance_realtime") or not Settlement.eligible(w,a):return false
	var stock:=E.counts(w,owner(a))
	if ball_stock(stock)>0:return false
	var cash:int=w.Trainer.money(w,owner(a))
	var value:int=cash
	for item in Settlement.MATERIALS:
		var n:int=maxi(0,int(stock.get(item,0))-Settlement.sale_reserve(a,item,Settlement.material_reserve(item)))
		value=maxi(value,cash+n*w.Trainer.trade_price(w,item,false))
	var affordable:=false
	for id in CAREER_BALLS:
		var price:int=w.Trainer.trade_price(w,id,true)
		if price>0 and price<=value:affordable=true;break
	if not affordable:return false
	var here:Vector2i=w.pos(a.cell)
	var markets:Array=[]
	for row in w.totals.get("kanto_urban_v1",[]):
		if row.use!="\u5546\u4e1a":continue
		markets.append({"room":row,"distance":w.distance(here,w.pos(row.door))})
	if markets.is_empty():return false
	markets.sort_custom(func(x,y):return x.distance<y.distance)
	var site:Dictionary=markets[0];var row:Dictionary=site.room
	var visit:String="market:ball:"+str(row.door)
	if a.human_mind.memories.any(func(m):return m.task==visit and not m.ok and w.minute-int(m.minute)<90):return false
	var interior:=Rect2i(int(row.rect[0]),int(row.rect[1]),int(row.rect[2]),int(row.rect[3])).grow(-1)
	if interior.has_point(here):
		# Caller already tried actual local sales before visiting.
		receipt(w,a,visit,false);return false
	if site.distance>18:
		var budget:=Brain.food_budget(w,a,stock,E.GOODS)
		if not Brain.travel_ready(w,a,budget,mini(16,site.distance)):
			return prepare_trip(w,a,mini(16,site.distance))>0
		if supply_leg(w,a,w.pos(row.door),64):return true
	elif urban_access(w,a,row):return true
	receipt(w,a,visit,false)
	return false

const RECRUIT_RADIUS:=10
static func roster_work(w,a:Dictionary)->bool:
	if not w.has_method("advance_realtime") or not Settlement.eligible(w,a) or not a.human_job.is_empty():return false
	var who:=owner(a);var team:Array=w.Trainer.team(w,who)
	# An ordinary trainer expands a real roster as their competitive career
	# grows. Only the native party-slot limit is authoritative.
	var victories:int=0
	for row in Adventure.progress(a).get("rivals",{}).values():victories+=int(row.wins)
	var goal:int=clampi(1+int(a.human_mind.traits.ambition>=0.60)+int(victories/3),1,6)
	var venue:Dictionary=Adventure.room(w,a)
	if not venue.is_empty():goal=maxi(goal,3 if venue.use=="联盟" else 2)
	# Repeated losses, as well as victories, motivate a larger real roster.
	var losses:int=0
	for row in Adventure.progress(a).get("rivals",{}).values():losses+=int(row.losses)
	goal=mini(6,goal+int(losses/2))
	if team.size()>=goal or w.Trainer.slot(w,who)<0 or a.human_mind.memories.any(func(m):return m.task.begins_with("roster:") and w.minute-int(m.minute)<60):return false
	var bag:Dictionary=E.counts(w,who)
	if ball_stock(bag)<=0:
		if career_supply(w,a,CAREER_BALLS) or visit_ball_market(w,a):return true
		receipt(w,a,"roster:supply",false)
		return false
	var here:Vector2i=w.pos(a.cell)
	var candidates:Array=[]
	var perception=w.Birds.Life.Perception
	var radius:float=minf(RECRUIT_RADIUS*32.0,perception.detection_range(w,a))
	for b in perception.candidates(w,a,radius):
		if b.get("custody","")!="wild" or b.species_id=="HUMAN" or not b.alive or b.hp<=0 or b.is_egg or w.duel_of(b.uid)!="" or w.Defense.active(b) or w.Profiles.aquatic_resident(b):continue
		if not perception.direct(w,a,b,radius):continue
		var d:int=w.distance(here,w.pos(b.cell))
		candidates.append({"actor":b,"rank":100.0*w.Trainer.willingness(b,who)-d,"distance":d})
	candidates.sort_custom(func(x,y):return x.rank>y.rank if x.rank!=y.rank else x.actor.uid<y.actor.uid)
	for row in candidates.slice(0,3):
		var b:Dictionary=row.actor
		if not w.Trainer.contact(w,who,here,b,3):
			if row.distance<=RECRUIT_RADIUS and approach_site(w,a,w.pos(b.cell),12):return true
			continue
		var ball:=ball_for(w,b,bag)
		if ball=="":continue
		if w.Trainer.join(w,who,here,b.uid,ball):
			w.Trainer.set_mode(w,who,b.uid,"follow");receipt(w,a,"roster:join",true);return true
		if w.Trainer.greet(w,who,here,b.uid):
			S.spend(a,0.5);receipt(w,a,"roster:greet",true);return true
		# Offering must be accepted by a real wild actor and uses finite food.
		if b.hunger>=20 and w.Entities.Berries.offering_item(w,who)!="" and Brain.food_budget(w,a,bag,E.GOODS).food>=20:
			if w.Entities.Berries.offer(w,a,w.pos(b.cell))!="":
				receipt(w,a,"roster:offer",true);return true
		# A ball is a finite physical capture attempt, not a gift or a
		# synthetic party member. Prefer trust first, then the native swept
		# carrier and catch roll when ordinary contact cannot progress.
		if w.Trainer.capture_reason(w,who,here,b)=="" and a.energy>=55 and (w.Trainer.willingness(b,who)>=0.25 or ball_stock(bag)>=2 or a.human_mind.traits.ambition>=0.55):
			var token:Dictionary=w.Trainer.begin_throw(w,who,here,b.uid,ball)
			if not token.ok:continue
			# A resident's body is the actual thrower, not an obstacle
			# that intercepts its own ball. Use native projectile geometry.
			token.thrower=a.uid
			token.origin=w.Motor.point(a)
			token.launch_z=w.Entities.Heightfield.sample(w,token.origin)+w.Motor.point3(w,a).z+w.SpatialMotion.volume(a).z*0.85
			var contact:Dictionary=w.Trainer.ball_contact(w,token,token.origin,token.aim)
			var attempt:Dictionary=w.Trainer.settle_throw(w,token,contact.get("uid","")==b.uid,true)
			if attempt.get("ok",false):
				S.spend(a,0.5);receipt(w,a,"roster:capture",attempt.get("caught",false));return true
	# Search actual accessible vegetation, rather than spending the career
	# forever in an empty gym. This uses the usual movement and needs owner.
	if candidates.is_empty():
		var room:Dictionary=w.Waste.public_room(w,here)
		if not room.is_empty() and public_exit(w,a,{"door":w.pos(room.door),"goal":w.pos(room.entry)}):return true
		var reserve:=Brain.food_budget(w,a,bag,E.GOODS)
		if not Brain.travel_ready(w,a,reserve,12):
			if prepare_trip(w,a,12)>0:return true
			return false
		var plants:Array=[]
		for kind in ["grass","tree","shrub"]:
			for id in w.indexed_resource_ids(kind,here,12):
				var r:Dictionary=w.resources[id];var q:Vector2i=w.pos(r.cell)
				if w.distance(here,q)<5 or w.distance(here,q)>12 or w.FoodSearch.rejected(w,a,id,q):continue
				if a.human_mind.memories.any(func(m):return m.task=="roster:scout:"+id and w.minute-int(m.minute)<1440):continue
				plants.append({"id":id,"p":q,"d":w.distance(here,q)})
		plants.sort_custom(func(x,y):return x.d<y.d if x.d!=y.d else x.id<y.id)
		for site in plants.slice(0,4):
			if approach_site(w,a,site.p,14):
				receipt(w,a,"roster:scout:"+site.id,true);return true
			w.FoodSearch.reject(w,a,site.id,site.p,"trainer_scout_blocked")
	receipt(w,a,"roster:search",false)
	return false

static func recovery_work(w,a:Dictionary,budgets:Variant=null,team:Array=[],stock:Dictionary={})->bool:
	if not Settlement.eligible(w,a) or Adventure.committed(w,a):return false
	var who:=owner(a)
	if team.is_empty():team=w.Trainer.team(w,who);stock=E.counts(w,who)
	# A KO must be treated before ordinary top-ups. Actual items, energy
	# and contact are paid by the existing owners, not a free gym reset.
	team.sort_custom(func(x,y):
		var p:Dictionary=w.animals.get(x,{});var q:Dictionary=w.animals.get(y,{})
		var hp:int=p.get("hp",0);var other:int=q.get("hp",0)
		return hp<other if hp!=other else x<y)
	for uid in team:
		var p:Dictionary=w.animals.get(uid,{})
		if p.is_empty() or not p.alive or p.is_egg or w.Trainer.stored(p) or w.duel_of(uid)!="" or w.Defense.active(p):continue
		var choices:Array=[]
		if p.hp==0:choices=["REVIVE","MAXREVIVE"]
		elif p.status!="NONE":choices=(["ANTIDOTE"] if p.status=="POISON" else [])+["FULLHEAL","FULLRESTORE"]
		elif w.Vitals.percent(p)<85:choices=["POTION","SUPERPOTION","HYPERPOTION","MAXPOTION","FULLRESTORE"]
		elif p.energy<72:choices=["ETHER","ELIXIR","MAXETHER","MAXELIXIR"]
		if not choices.is_empty():
			var item:String=""
			for id in choices:
				if int(stock.get(id,0))>0:item=id;break
			if item!="":
				if not w.Trainer.contained(p) and not w.Trainer.contact(w,who,w.pos(a.cell),p,3):
					if approach_site(w,a,w.pos(p.cell),18):return true
					continue
				if w.Trainer.use_party_item(w,who,uid,item).ok:
					S.spend(a,0.5);receipt(w,a,"service:"+("revive" if item in ["REVIVE","MAXREVIVE"] else "medicine"),true);return true
			else:
				for remedy in choices:
					if buy_career_supply(w,a,remedy,1,budgets):return true
				if p.hp>0 and career_supply(w,a,choices.filter(func(id):return id in ["POTION","ANTIDOTE"]),1,budgets):return true
			# A KO in a paused ball cannot recover. Release into the
			# existing native rest/KO clock rather than granting HP.
			if item=="" and w.Trainer.contained(p) and w.has_method("advance_realtime") and w.Trainer.release_actor(w,who,w.pos(a.cell),uid):
				# Packed actors do not advance their biology. Deploy a tired
				# companion for normal rest/feeding instead of freezing recovery.
				w.Trainer.set_mode(w,who,uid,"stay");S.spend(a,0.5);receipt(w,a,"service:rest_deploy",true);return true
		if feed_partner(w,a,p,stock,true):return true
	return false

static func training_work(w,a:Dictionary,budgets:Variant=null)->bool:
	# Projectiles/target contact require the real native spatial owner.
	# Dormant regions must not fake contact, training hits or EV.
	if not Settlement.eligible(w,a) or not a.human_job.is_empty():return false
	var native:bool=w.has_method("advance_realtime")
	var B=w.Entities.Buildings;var who:=owner(a);var here:Vector2i=w.pos(a.cell);var P=w.Realtime.Program
	var team:Array=w.Trainer.team(w,who)
	var exercise:bool=a.energy>=65 and not a.human_mind.memories.any(func(m):return m.task=="exercise" and int(m.minute)+60>w.minute)
	# Equipping a witnessed mastery requires no projectile or target.
	for uid in team:
		var partner:Dictionary=w.animals.get(uid,{})
		var research:Dictionary=partner.get("skill_research",{})
		if int(research.get("hits",0))<P.MASTERY_HITS or research.get("equipped",false):continue
		if not native and (budgets==null or int(budgets.get(uid,0))<5):continue
		if partner.hp<=0 or w.Defense.active(partner) or not w.Trainer.contact(w,who,here,partner,6) or not P.equip(w,partner,true):continue
		if not native:
			budgets[uid]-=5
			if w.changed_record.is_valid():w.changed_record.call(uid)
		receipt(w,a,"training_mastered",true);return true
	if not native:team=[]
	if team.is_empty() and not exercise:return false
	# Old resident trainer roster practice: prefer the weakest available
	# partner, stable original roster ties. Real target work remains native.
	var ranked:Array=[]
	for slot in range(team.size()):
		var member:Dictionary=w.animals.get(team[slot],{})
		if not member.is_empty():ranked.append({"uid":team[slot],"level":int(member.level),"slot":slot})
	ranked.sort_custom(func(x,y):return x.level<y.level if x.level!=y.level else x.slot<y.slot)
	team=ranked.map(func(row):return row.uid)
	var sites:Array=[]
	for r in B.providers(w,"training",here,18):
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		if r.building.get("builder","") not in [who,"trainer:public_works"]:continue
		if spec.get("research_lab",false) and not B.power_active(w,r):continue
		if team.is_empty() and not spec.get("training",false):continue
		sites.append(r)
	sites.sort_custom(func(x,y):return w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)))
	for r in sites.slice(0,3):
		if not B.near(w,r,here):
			for room in w.totals.get("kanto_urban_v1",[]):
				var rect:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3]))
				if rect.has_point(w.pos(r.cell)) and urban_access(w,a,room):return true
			if approach_site(w,a,w.pos(r.cell),18):return true
			continue
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		if int(r.building.hp)<=maxi(1,int(spec.hp)/5):
			if restore_site(w,a,B.type_of(r),w.pos(r.cell),r,E.counts(w,who),5,budgets,{},true)>0:return true
			continue
		for uid in team:
			var p:Dictionary=w.animals.get(uid,{})
			if p.is_empty() or not p.alive or p.is_egg or p.hp<=0 or p.energy<45 or p.hunger>=35 or p.thirst>=40 or p.sleep_pressure>=60 or w.duel_of(uid)!="" or w.Injury.needs_rest(p):continue
			if w.Trainer.contained(p):
				if w.Trainer.release_actor(w,who,here,uid):
					receipt(w,a,"training_release",true);return true
				continue
			if not w.Trainer.contact(w,who,here,p,6):continue
			var plan:=training_plan(w,p)
			if plan.is_empty():continue
			var recipe:Dictionary=plan.recipe
			if plan.get("mentor",false):
				if P.learn_from_mentor(w,p):
					receipt(w,a,"training_mentored",true);return true
				continue
			if not P.configure(w,p,recipe,plan.get("method","")):continue
			if int(p.skill_research.hits)>=P.MASTERY_HITS and not p.skill_research.equipped and P.equip(w,p,true):
				receipt(w,a,"training_mastered",true);return true
			# Continued practice is bounded by the existing partner reward
			# cadence; three distinct paid trials must precede mastery.
			if int(p.skill_research.hits)>=P.MASTERY_HITS and not P.Partner.reward_due(p,who,"training",w.minute):continue
			var state:String=P.target_prepare(w,p,r,who,here,true)
			if state=="moving":return true
			if state=="ready" and B.operate(w,a,r,here,"team_practice_skill:"+uid,who):
				S.spend(a,0.5);receipt(w,a,"training:"+recipe.base,true);return true
		if exercise and B.operate(w,a,r,here,"practice",who):
			receipt(w,a,"exercise",true);return true
	return false

# Public facilities are physical workplaces, not a free service flag.
# A qualified resident supplies the very same connected grid, recipe
# and repair operations already used by privately owned machines.
# One missing input, one paid action. Keep the real catalog for execution.
static func work_stations(w,a:Dictionary,query:Dictionary,radius:int)->Dictionary:
	if not query.has(radius):query[radius]=w.Entities.Buildings.station_catalog(w,w.pos(a.cell),radius,true,a)
	return query[radius]

static func obtain(w,a:Dictionary,item:String,budget:int,budgets:Variant,n:int=1,query:Dictionary={})->int:
	var catalog:=work_stations(w,a,query,24)
	var step:=Settlement.next_step(w,a,item,{},24,n,{},catalog)
	if partner_service(w,a,step,budget,budgets):return 5
	if step.kind=="collect":return funded_material(w,a,step.item,maxi(1,int(step.get("quantity",1))),24,budget,budgets)
	return supply_step(w,a,step,budget,budgets,24,catalog)

static func supply_project(w,a:Dictionary,item:String,budget:int=-1)->int:
	return supply_step(w,a,Settlement.next_step(w,a,item,{},24),budget)

static func supply_step(w,a:Dictionary,step:Dictionary,budget:int=-1,budgets:Variant=null,radius:int=24,catalog:Variant=null,tribe:String="")->int:
	if budget>=0 and budget<5:return 0
	var B=w.Entities.Buildings;var here:Vector2i=w.pos(a.cell);var who:=owner(a)
	match step.kind:
		"service","collect":
			if partner_service(w,a,step,budget,budgets):return 5
			if step.kind=="service":return 0
			if step.has("source"):
				if collect_from(w,a,step.item,w.resources[step.source],radius):return 5
			elif collect(w,a,step.item,radius):return 5
			# A missing real raw material can be purchased from a nearby
			# merchant, without changing the original job or its input list.
			return paid_commercial_work(w,a,budget,budgets,step.item,maxi(1,int(step.get("quantity",1))))
		"place":return 5 if place(w,a,step.item) else 0
		"place_power","power_fuel":
			var source:Dictionary=w.resources.get(step.get("uid",""),{})
			if power_step(w,a,step):
				if step.kind=="power_fuel" and B.lit(w,source):S.spend(a,0.5)
				return 5
		"fuel","craft":
			var station:String=step.item if step.kind=="fuel" else step.station
			var site:Dictionary={}
			if station!="":
				var uid:String=step.get("uid","")
				if uid=="":
					var observed:Dictionary=B.station_catalog(w,here,radius,false,a) if catalog==null else catalog
					uid=observed.get(station,{}).get("uid","")
				site=w.resources.get(uid,{})
				if not B.station_matches(site,station) or B.out_of_service(site):return 0
				if not B.near(w,site,here):
					var p:Vector2i=w.pos(site.cell)
					for room in w.totals.get("kanto_urban_v1",[]):
						var rect:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3]))
						if rect.has_point(p) and urban_access(w,a,room):return 5
					return 5 if approach_site(w,a,p,radius) else 0
			if step.kind=="fuel":
				if site.is_empty() or station_busy(w,a,site.id) or Settlement.access_cost(w,a,site)<0:return 0
				if step.get("external_heat",false) and B.usable_heat(w,site)<=0:return 0
				var lit:bool=B.lit(w,site)
				if lit!=step.get("replace_heat",false):return 0
				if lit and int(site.building.fuel_until)-w.minute>craft_duration(w,a,step.recipe):return 0
				if B.operate(w,a,site,here,"extinguish" if lit else "fuel",who):
					S.spend(a,0.5);receipt(w,a,"fuel:"+station,true);return 5
			elif tribe!="" and budgets!=null:
				return Settlement.advance_paid_craft(w,a,w.tribes[tribe].human_work,step.recipe,site,budget,tribe)
			else:return paid_craft(w,a,step.recipe,budget,site)
	return 0

static func upkeep_work(w,a:Dictionary,budget:int=-1,budgets:Variant=null)->int:
	if not ready(w,a) or a.hunger>=25 or a.thirst>=20 or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return 0
	if not Settlement.eligible(w,a) or a.human_mind.has("personal_work"):return 0
	var bag:=E.counts(w,owner(a))
	var upkeep:=maintenance(w,a,bag,budget,budgets)
	if upkeep>0:return upkeep
	if not bag.keys().any(func(k):return str(k).begins_with("ECO_BUILD_")):return 0
	var observed:=stations(w,a)
	var goal:=Brain.invested_station(bag,Settlement.project_supply(w,observed),Brain.retry_projects(a.human_mind,str(w.get_meta("region_id","local")),w.minute),w.minute)
	if goal=="":return 0
	var duration:=supply_step(w,a,{"kind":"place","item":goal},budget,budgets)
	if duration==0:receipt(w,a,"project:"+goal,false)
	return duration

static func local_utility_step(w,a:Dictionary,step:Dictionary,observed:Dictionary,bag:Dictionary,budget:int,radius:int=24,check_travel:bool=true)->bool:
	# Only existing, fully funded production is allowed before pantry surplus.
	# A fuel step retains the recipe that actually needs the heat.
	if step.kind not in ["fuel","craft"]:return false
	var recipe_id:String=step.get("recipe","")
	var recipe:Dictionary=E.RECIPES.get(recipe_id,{})
	if recipe.is_empty():return false
	var B=w.Entities.Buildings;var station:String=recipe.get("station","")
	var required:Dictionary=recipe["in"].duplicate()
	if step.kind=="fuel":
		if station=="" or step.item!=station:return false
		var spec:Dictionary=B.TYPES[observed.get(station,{}).get("type",station)];var fuel:String=spec.get("fuel_item","ECO_WOOD")
		if not observed.get(station,{}).get("external_heat",false):required[fuel]=int(required.get(fuel,0))+int(spec.get("fuel",2))
	for item in required:
		if int(bag.get(item,0))<int(required[item]):return false
	if station!="":
		var site:Dictionary=w.resources.get(observed.get(station,{}).get("uid",""),{})
		if not B.live(w,site):return false
		var distance:int=w.distance(w.pos(a.cell),w.pos(site.cell))
		if distance>radius or (check_travel and not Brain.travel_ready(w,a,Brain.food_budget(w,a,bag,E.GOODS),distance)):return false
		if not B.near(w,site,w.pos(a.cell)):return true
	var duration:int=5 if step.kind=="fuel" else craft_duration(w,a,recipe_id)
	if budget>=0 and budget<5:return false
	# Native paid_craft owns the real pre-work meal, drink and rest-window
	# checks. Rejecting a fully funded craft here prevented that preparation
	# and forced the worker back to unrelated project selection. Fuel and
	# detached budget slices still require their actual elapsed horizon.
	if step.kind=="craft" and budget<0:return true
	# Remote paid slices can be interrupted by real needs. The long
	# recipe retains only already-paid progress and never grants output.
	return work_horizon(w,a,mini(duration,budget) if budget>=0 else duration)
static func work_horizon(w,a:Dictionary,duration:int)->bool:
	var profile:Dictionary=w.Profiles.get_profile(a)
	return a.hunger+ceilf(float(duration)/5.0)*w.Profiles.Size.hunger_step(profile)<35.0 and a.thirst+ceilf(float(duration)/5.0)*float(profile.thirst_rate)*0.55<30.0 and not w.Climate.rest_window(w,a,w.minute+duration)

# Resolve the current project through the same dependency planner as
# settlement work. Only established stations may preempt elective work.
static func funded_industry(w,a:Dictionary,budget:int=-1,budgets:Variant=null,survey:Dictionary={})->int:
	if budget>=0 and budget<5 or not Settlement.eligible(w,a) or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return 0
	if a.human_mind.has("personal_work"):return 0
	var bag:=E.counts(w,owner(a))
	var index:=Settlement.recipe_index(w)
	var goal:String=a.human_mind.get("aim","")
	var wanted:=1
	var B=w.Entities.Buildings;var here:Vector2i=w.pos(a.cell)
	var radius:=48
	var observed:=work_stations(w,a,survey,radius)
	if not index.has(goal) or int(bag.get(goal,0))>=wanted:
		goal=""
		var demand:=production_demand(w,a,bag,survey)
		var best:=0.0
		for product in demand:
			var deficit:int=int(demand[product])-int(bag.get(product,0))
			if deficit<=0:continue
			for id in index.get(product,[]):
				var recipe:Dictionary=E.RECIPES[id]
				var site:Dictionary=observed.get(recipe.get("station",""),{})
				if site.is_empty() or not site.get("reachable",true):continue
				var facility:Dictionary=w.resources.get(site.uid,{})
				if not B.live(w,facility) or facility.building.get("builder","") not in [owner(a),"trainer:public_works"]:continue
				var cost:float=Brain.work_minutes({"recipes":E.RECIPES,"actor":a,"world":w},id,site)+5.0*Brain.shortage(recipe,bag)+2.0*float(site.get("distance",0))
				var value:=float(mini(deficit,int(recipe.get("quantity",1))))/maxf(1.0,cost)
				if value>best:
					best=value;goal=product;wanted=int(demand[product])
		if goal=="":
			# Without orders, only process an on-hand batch at an owned station.
			# Compare value after materials and the next required fuel charge.
			for key in observed:
				var site:Dictionary=observed[key]
				if not site.get("reachable",false) or not B.recipe_stations.has(key):continue
				var facility:Dictionary=w.resources.get(site.uid,{})
				if not B.live(w,facility) or facility.building.get("builder","")!=owner(a):continue
				for recipe in B.recipe_stations[key]:
					if recipe.out not in Settlement.MATERIALS or int(bag.get(recipe.out,0))>0 or Brain.shortage(recipe,bag)>0:continue
					var gain:int=w.Trainer.trade_price(w,recipe.out,false)*int(recipe.quantity)
					for k in recipe["in"]:gain-=w.Trainer.trade_price(w,k,false)*int(recipe["in"][k])
					if gain<=0:continue
					if Brain.needs_heat(recipe) and int(site.remaining)<=int(recipe.minutes) and not site.external_heat:
						var spec:Dictionary=B.TYPES[site.type]
						gain-=int(spec.get("fuel",2))*w.Trainer.trade_price(w,spec.get("fuel_item","ECO_WOOD"),false)
					var rate:=float(gain)/maxf(5.0,float(recipe.minutes)+2.0*float(site.distance))
					if rate>best:best=rate;goal=recipe.out;wanted=int(recipe.quantity)
			if goal=="":return 0
	if observed.has(goal):return 0
	var step:=Settlement.next_step(w,a,goal,{},radius,wanted,{},observed)
	if step.kind not in ["craft","fuel","collect"]:return 0
	var recipe_id:String=step.get("recipe","")
	if recipe_id=="":
		var variants:Array=index.get(goal,[])
		if variants.is_empty():return 0
		recipe_id=variants[0]
	var recipe:Dictionary=E.RECIPES[recipe_id]
	var station:Dictionary=w.resources.get(observed.get(recipe.get("station",""),{}).get("uid",""),{})
	if not B.live(w,station) or station.building.get("builder","") not in [owner(a),"trainer:public_works"]:return 0
	# Continue the actual installed production chain when a previous batch
	# consumed its last affordable input. Procurement still needs real
	# nearby material, a paid route and sufficient food/water/energy.
	for item in recipe["in"]:
		var missing:int=int(recipe["in"][item])-int(bag.get(item,0))
		if missing<=0:continue
		if not work_horizon(w,a,5):return 0
		if item in Settlement.MATERIALS and paid_commercial_work(w,a,budget,budgets,item,missing)>0:return 5
		if not index.has(item):return funded_material(w,a,item,missing,radius,budget,budgets,false)
	if partner_service(w,a,step,budget,budgets):return 5
	if step.kind=="collect":return funded_material(w,a,step.item,maxi(1,int(step.get("quantity",1))),radius,budget,budgets)
	if not local_utility_step(w,a,step,observed,bag,budget,radius,false):return 0
	var target_type:String=step.item if step.kind=="fuel" else step.station
	var target:Dictionary=w.resources.get(observed.get(target_type,{}).get("uid",""),{})
	if not target.is_empty():
		var distance:int=w.distance(here,w.pos(target.cell))
		if not B.near(w,target,here) and not Brain.travel_ready(w,a,Brain.food_budget(w,a,bag,E.GOODS),distance):return prepare_trip(w,a,distance,budget,budgets)
	return supply_step(w,a,step,budget,budgets,radius,observed)

static func funded_material(w,a:Dictionary,item:String,missing:int,radius:int,budget:int,budgets:Variant,allow_trade:bool=true)->int:
	if not work_horizon(w,a,5):return 0
	var reserve:=Brain.food_budget(w,a,E.counts(w,owner(a)),E.GOODS)
	for entry in target_resource(w,a,item,radius):
		if not Brain.travel_ready(w,a,reserve,int(entry.distance)):
			var prepared:=prepare_trip(w,a,int(entry.distance),budget,budgets)
			if prepared>0:return prepared
			# A source without affordable travel supplies does not invalidate
			# a different, nearer source. No journey or inventory was paid.
			continue
		if collect_from(w,a,item,w.resources[entry.uid],radius):return 5
		if entry.distance>1:w.FoodSearch.reject(w,a,entry.uid,w.pos(w.resources[entry.uid].cell),"human_material_route")
	return paid_commercial_work(w,a,budget,budgets,item,missing) if allow_trade else 0

# Replace only a recorded vacancy in an occupied workplace. Stay off the
# doorway and center aisles. Electrical devices must touch an existing grid.
static func restore_device(w,a:Dictionary,survey:Dictionary,item:String,bag:Dictionary,budget:int,budgets:Variant)->int:
	var room:Dictionary=survey.room
	var box:Rect2i=survey.box
	var B=w.Entities.Buildings
	var here:Vector2i=w.pos(a.cell)
	var inside:=box.grow(-1)
	var door:Vector2i=w.pos(room.door)
	if not B.TYPES.has(item) or B.layer(item)!=2 or B.actor_upper(w,owner(a)):return 0
	if int(bag.get(item,0))<=0 and not Settlement.recipe_index(w).has(item):return 0
	var wired:bool=B.TYPES[item].get("power","")!=""
	var best:=Vector2i(-1,-1)
	var distance:=49
	for x in range(inside.position.x,inside.end.x):
		for y in range(inside.position.y,inside.end.y):
			var p:=Vector2i(x,y)
			if x!=inside.position.x and x!=inside.end.x-1 and y!=inside.position.y and y!=inside.end.y-1:continue
			var d:int=w.distance(here,p)
			if d>=distance or w.distance(door,p)<=1 or not B.safe_cell(w,p,item):continue
			if wired and B.TYPES[item].get("power","")!="source" and not w.DIRS.any(func(v):return B.power_connected(B.layer_at(w,p+v,2))):continue
			if not w.DIRS.any(func(v):return inside.has_point(p+v) and w.walkable(p+v)):continue
			best=p;distance=d
	if distance>48:return 0
	return restore_site(w,a,item,best,{},bag,budget,budgets,survey)

static func cover_device(missing:Dictionary,item:String)->bool:
	if not missing.has(item):return false
	missing[item]-=1
	if missing[item]<=0:missing.erase(item)
	return true

static func survey_workplace(w,job:Dictionary,here:Vector2i,survey:Dictionary)->void:
	var B=w.Entities.Buildings
	survey.checked=true
	var room:=workplace(w,job)
	if room.is_empty():return
	var box:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3]))
	var sites:Array=[]
	var missing:Dictionary={};var substitutes:Array=[]
	for item in room.get("devices",[]):
		if B.layer(item)==2:missing[item]=int(missing.get(item,0))+1
	for id in w.indexed_resource_ids("structure",box.get_center(),box.size.x+box.size.y):
		var r:Dictionary=w.resources[id]
		if B.upper(r) or not B.live(w,r) or not box.has_point(w.pos(r.cell)) or r.building.get("builder","")!="trainer:public_works":continue
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		var damaged:bool=int(r.building.hp)*2<=int(spec.hp)
		# Count installed originals first, even if they need repair.
		if not missing.is_empty() and not cover_device(missing,B.type_of(r)) and spec.has("station") and not damaged and not B.out_of_service(r):
			substitutes.append(spec.station)
		if B.power_role(r)=="load" and not spec.get("night_light",false) or damaged:sites.append(r)
	for alias in substitutes:
		if missing.is_empty():break
		cover_device(missing,alias)
	sites.sort_custom(func(x,y):
		var xp:bool=B.power_role(x)=="load" and not B.power_active(w,x)
		var yp:bool=B.power_role(y)=="load" and not B.power_active(w,y)
		return xp if xp!=yp else w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)))
	survey.room=room;survey.box=box;survey.sites=sites;survey.missing=missing

# A service can use only a live port at the point of demand. The skill
# executor owns contact and stamina, the device owns energy conversion.
const SERVICE_GOALS={"heat":"quench","charge":"ground_charge"}
static func partner_service(w,a:Dictionary,step:Dictionary,budget:int,budgets:Variant,load_site:Dictionary={},component:Dictionary={})->bool:
	var heat:bool=step.has("heat_site")
	if not heat and load_site.is_empty():return false
	if budgets!=null or (budget>=0 and budget<5) or a.energy<0.5 or not w.has_method("advance_realtime"):return false
	var B=w.Entities.Buildings
	var channel:="heat" if heat else "charge"
	if heat:component={step.heat_site:true}
	elif step.kind=="power_wait" or B.power_active(w,load_site) or not B.power_requested(w,load_site):return false
	elif component.is_empty():component=B.power_component(w,load_site)
	var here:Vector2i=w.pos(a.cell)
	var who:=owner(a)
	var team:Variant=null
	for id in component:
		var r:Dictionary=w.resources.get(id,{})
		if r.is_empty() or not B.live(w,r) or not B.near(w,r,here):continue
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		if heat:
			if not spec.get("heat",false) or spec.has("power") or not spec.has("fuel") or B.lit(w,r) or B.usable_heat(w,r)>0 or station_busy(w,a,id):continue
		elif B.power_role(r)!="battery" or spec.get("ambient_capture",{}).get("channel")!=channel or r.building.charge>=spec.charge_capacity:continue
		if Settlement.access_cost(w,a,r)!=0:continue
		var supplied:bool=not heat and B.capture_ambient(w,r)>0
		if not supplied:
			if team==null:team=w.Trainer.team(w,who)
			for uid in team:
				var p:Dictionary=w.animals.get(uid,{})
				if p.is_empty() or w.Trainer.contained(p) or not w.Trainer.contact(w,who,here,p,2) or not w.Tribes.Traits.willing(p,a,"social"):continue
				for d in w.DIRS:
					var cell:Vector2i=w.pos(r.cell)+d
					if not w.SkillWork.deposit(w,p,cell,SERVICE_GOALS[channel]):continue
					if heat:B.transfer_heat(w,w.key(cell),B.thermal_port(w,w.pos(r.cell)),w.AmbientTransport.node_amount(w,w.key(cell),channel))
					else:B.capture_ambient(w,r)
					supplied=true;break
				if supplied:break
		if supplied:
			S.spend(a,0.5);receipt(w,a,"service:"+channel,true);return true
	return false

static func utility_work(w,a:Dictionary,budget:int=-1,budgets:Variant=null,local_fuel_only:bool=false,survey:Dictionary={})->int:
	if budget>=0 and budget<5 or not Settlement.eligible(w,a) or not a.human_job.is_empty() or a.human_mind.has("employment") or a.human_mind.has("procurement"):return 0
	var job:Dictionary=a.human_mind.get("occupation",{})
	if not job.has("door") or job.get("region","")!=str(w.get_meta("region_id","")):return 0
	var B=w.Entities.Buildings;var here:Vector2i=w.pos(a.cell);var who:=owner(a)
	if not survey.has("checked"):survey_workplace(w,job,here,survey)
	if not survey.has("room"):return 0
	var room:Dictionary=survey.room
	var box:Rect2i=survey.box
	var sites:Array=survey.sites
	var missing:Dictionary=survey.missing
	if sites.is_empty() and (local_fuel_only or missing.is_empty()):return 0
	var bag:=E.counts(w,who)
	var observed:Dictionary={}
	var surveyed:=false
	var considered:Dictionary={}
	for r in sites:
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		if int(r.building.hp)*2<=int(spec.hp):
			var repair:=restore_site(w,a,B.type_of(r),w.pos(r.cell),r,bag,budget,budgets,survey,local_fuel_only)
			if repair>0:return repair
		if B.power_role(r)!="load" or B.out_of_service(r) or considered.has(r.id):continue
		var component:Dictionary=B.power_component(w,r)
		var fuel_due:=false
		for member in component:
			considered[member]=true
			if fuel_due:continue
			var source:Dictionary=w.resources[member]
			if B.power_role(source)!="source" or not B.TYPES[B.type_of(source)].has("fuel_item"):continue
			fuel_due=int(source.building.fuel_until)<=w.minute+60
		if B.power_active(w,r) and not fuel_due:continue
		if not surveyed:
			observed=work_stations(w,a,survey,24);surveyed=true
		var step:=Settlement.power_plan(w,a,r,observed,bag)
		if step.kind=="power_wait":continue
		if partner_service(w,a,step,budget,budgets,r,component):return 5
		var radius:=24
		var step_catalog:=observed
		if local_fuel_only:
			if step.kind=="collect" and fuel_due:
				var supplied:=funded_material(w,a,step.item,maxi(1,int(step.get("quantity",1))),24,budget,budgets)
				if supplied>0:return supplied
				continue
			if step.kind in ["power_fuel","place_power"]:
				var fuel_site:Dictionary=w.resources.get(step.get("uid",step.get("anchor","")),{})
				if fuel_site.is_empty() or not work_horizon(w,a,5):continue
				if not B.near(w,fuel_site,here):
					var trip:int=w.distance(here,w.pos(fuel_site.cell))
					if trip>24 or not Brain.travel_ready(w,a,Brain.food_budget(w,a,bag,E.GOODS),trip):continue
			elif not local_utility_step(w,a,step,observed,bag,budget):
				# Continue funded inputs of the selected source, including solar.
				var project:String=step.get("project","")
				if project=="" or step.kind not in ["collect","blocked","craft","fuel"] or int(bag.get(project,0))>0:continue
				var recipes:Array=Settlement.recipe_index(w).get(project,[])
				if recipes.is_empty():continue
				var prepared:=false
				var inputs:Dictionary=E.RECIPES[recipes[0]]["in"]
				if inputs.keys().any(func(k):return int(bag.get(k,0))>=int(inputs[k])):
					var nearby:=work_stations(w,a,survey,48)
					var assembly:=Settlement.next_step(w,a,project,{},48,1,{},nearby)
					if assembly.kind=="collect":
						var acquired:=funded_material(w,a,assembly.item,maxi(1,int(assembly.get("quantity",1))),48,budget,budgets)
						if acquired>0:return acquired
					elif local_utility_step(w,a,assembly,nearby,bag,budget,48):
						step=assembly;prepared=true;radius=48;step_catalog=nearby
				for item in inputs:
					if prepared:break
					if int(bag.get(item,0))>=int(inputs[item]):continue
					var candidate:=Settlement.next_step(w,a,item,{},24,int(inputs[item]),{},observed)
					if local_utility_step(w,a,candidate,observed,bag,budget):
						step=candidate;prepared=true;break
				if not prepared:continue
		# Prepare fuel and construction materials at their real source before
		# commuting to the facility. Open the public door only for delivery.
		if step.kind in ["power_fuel","place_power"]:
			var target:Dictionary=w.resources.get(step.get("uid",step.get("anchor","")),{})
			if not target.is_empty() and box.grow(-1).has_point(w.pos(target.cell)) and not box.grow(-1).has_point(here):
				var distance:int=w.distance(here,w.pos(room.door))
				if distance>48:
					if utility_approach(w,a,w.pos(room.door)):return 5
				elif urban_access(w,a,room):return 5
		var duration:=supply_step(w,a,step,budget,budgets,radius,step_catalog)
		if duration>0:return duration
	if local_fuel_only or missing.is_empty():return 0
	var stock:=Settlement.free_stock(w,a,bag)
	# Install funded kits before procuring new ones. One kit covers one vacancy.
	for item in missing:
		var kit:=Brain.station_kit(item,stock,B.TYPES,missing)
		if int(stock.get(kit,0))<=0:continue
		var installed:=restore_device(w,a,survey,kit,bag,budget,budgets)
		if installed>0:return installed
	for item in missing:
		if int(stock.get(item,0))>0:continue
		var effort:=restore_device(w,a,survey,item,bag,budget,budgets)
		if effort>0:return effort
	return 0

static func service_work(w,a:Dictionary)->bool:
	if not available(w,a) or not a.human_job.is_empty() or a.energy<0.5:return false
	var who:=owner(a);var B=w.Entities.Buildings;var here:Vector2i=w.pos(a.cell)
	var team:Array=w.Trainer.team(w,who)
	if team.is_empty():return false
	var options:Array=[]
	for uid in team:
		var p:Dictionary=w.animals.get(uid,{})
		if p.is_empty() or not p.alive or w.duel_of(uid)!="":continue
		if w.Trainer.incubating(p):
			if w.Reproduction.incubation(p)>maxi(720,int(p.stage_age)+1):options.append({"service":"incubator","action":"warm","uid":uid})
		elif p.hp>0 and (w.Vitals.percent(p)<85 or p.energy<70):options.append({"service":"heal","action":"restore","uid":uid})
	if options.is_empty():return false
	var candidates:Array=[]
	for r in B.providers(w,"service",here,24):
		var service:String=B.TYPES[B.type_of(r)].get("service","")
		if B.out_of_service(r):
			if r.building.get("builder","")==who and B.near(w,r,here) and options.any(func(opt):return opt.service==service):
				B.remember_damage(w,r,int(r.building.hp))
			continue
		if not B.power_active(w,r) or int(r.building.get("work_at",-1))>=int(r.building.power_at):continue
		for opt in options:
			if opt.service!=service:continue
			var partner:Dictionary=w.animals[opt.uid]
			if service=="heal" and not w.Trainer.contained(partner) and w.distance(w.pos(partner.cell),w.pos(r.cell))>4:continue
			candidates.append({"site":r,"opt":opt,"distance":w.distance(here,w.pos(r.cell))})
	# Do not let a nearby incubator starve another companion's medical
	# needs forever. Rotate successful service classes, then physical range.
	var last:=""
	for i in range(a.human_mind.memories.size()-1,-1,-1):
		var m:Dictionary=a.human_mind.memories[i]
		if m.ok and m.task.begins_with("service:"):
			last=m.task.trim_prefix("service:");break
	candidates.sort_custom(func(x,y):
		var xp:bool=x.opt.service!=last;var yp:bool=y.opt.service!=last
		return xp if xp!=yp else x.distance<y.distance if x.distance!=y.distance else x.site.id<y.site.id)
	for candidate in candidates:
		var r:Dictionary=candidate.site;var opt:Dictionary=candidate.opt
		if B.near(w,r,here):
			if B.operate(w,a,r,here,"service:"+opt.action+":"+opt.uid,who):
				S.spend(a,0.5);receipt(w,a,"service:"+opt.service,true);return true
		else:
			for room in w.totals.get("kanto_urban_v1",[]):
				var rect:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3]))
				if rect.has_point(w.pos(r.cell)) and urban_access(w,a,room):return true
			if approach_site(w,a,w.pos(r.cell)):return true
	return false

# Choose only installed machine settings. Outstanding deliveries and paid
# production keep their original recipe until the contract is settled.
static func production_demand(w,a:Dictionary,stock:Dictionary,query:Dictionary)->Dictionary:
	if not query.has("demand"):
		query.demand=Settlement.restock(w,a,stock,str(w.get_meta("region_id","local")),false)
		# Restock returns missing units. Compare total targets to stock only once.
		for product in query.demand:query.demand[product]+=int(stock.get(product,0))
		for uid in Settlement.contacts(w,w.pos(a.cell)):
			if uid==a.uid:continue
			var peer:Dictionary=w.animals[uid]
			if not Settlement.eligible(w,peer) or not w.Tribes.Diplomacy.available(w,a,peer):continue
			var aim:String=peer.human_mind.aim
			if aim!="":query.demand[aim]=int(query.demand.get(aim,0))+1
			if (not w.Trainer.team(w,owner(peer)).is_empty() or aim in CAREER_BALLS) and ball_stock(E.counts(w,owner(peer)))==0:
				for item in CAREER_BALLS:query.demand[item]=int(query.demand.get(item,0))+1
	return query.demand

static func production_choice(w,a:Dictionary,r:Dictionary,stock:Dictionary,query:Dictionary,sale:Dictionary={})->int:
	var B=w.Entities.Buildings
	var options:Array=B.settings(r)
	var current:int=r.building.get("setting",0)
	if sale.is_empty():
		if options.size()<2 or r.building.has("production_job"):return current
		delivery_book(w,owner(a),query)
		if query.deliveries.has(r.id):return current
	var demand:=production_demand(w,a,stock,query)
	var best:=current
	var score:=-INF
	var held:Dictionary=r.building.storage
	for i in range(options.size()):
		var spec:Dictionary=E.RECIPES.get(options[i].get("recipe",""),{})
		if spec.is_empty() or E.gear(spec.out) or not B.accepts_storage(w,r,spec.out):continue
		var units:int=int(stock.get(spec.out,0))+int(held.get(spec.out,0))
		var need:int=int(demand.get(spec.out,0))
		if (i!=current or not sale.is_empty()) and need<=units:continue
		var cost:=0
		var missing:=0
		for k in spec["in"]:
			var count:int=spec["in"][k]
			cost+=count*w.Trainer.trade_price(w,k,true)
			missing+=maxi(0,count-int(held.get(k,0))-maxi(0,int(stock.get(k,0))-Settlement.committed_stock(a,k,w.minute)))
		var price:int=w.Trainer.local_value(w.Trainer.trade_price(w,spec.out,true),units,need)
		var margin:float=float(price*int(spec.quantity)-cost)/maxi(1,price)
		var value:float=(minf(4.0,need-units)+margin-2.0*missing)/maxi(5,int(spec.minutes))
		if sale.is_empty():
			if value>score or value==score and i==current:best=i;score=value
		elif missing==0 and value>float(sale.get("score",0.0)):
			# Quote only. Keep the first batch intact and respect seller capacity.
			for item in stock:
				if item not in Settlement.MATERIALS:continue
				var unit:int=w.Trainer.trade_price(w,item,false)
				if unit<=0:continue
				var amount:=maxi(1,ceili(sale.price/unit))
				var keep:=Settlement.commercial_reserve(w,a,item)+int(spec["in"].get(item,0))
				if int(stock[item])-keep<amount or sale.bag.capacity(item)-sale.bag.quantity(item)<amount:continue
				sale.merge({"score":value,"buyer":a,"item":item,"amount":amount,"keep":keep,"before":stock[item]},true)
				best=i
				break
	return best

# A distressed owner can sell an idle empty machine to a nearby willing
# operator. The title changes only after the full in-kind price is paid.
static func sell_idle(w,a:Dictionary,r:Dictionary,recipe:Dictionary,budgets:Variant,query:Dictionary)->bool:
	var B=w.Entities.Buildings
	var title:=owner(a)
	if not title.begins_with(PREFIX) or r.building.get("builder","")!=title or not B.near(w,r,w.pos(a.cell)):return false
	if not r.building.storage.is_empty() or r.building.has("production_job") or station_busy(w,a,r.id):return false
	if not B.TYPES[B.type_of(r)].get("automatic_recipe",false) or w.minute-int(r.building.get("work_at",w.minute))<2880:return false
	if not Settlement.unassigned(a) or not a.human_job.is_empty():return false
	var failed:=not Accounts.distress(w,r).is_empty()
	if not failed and w.Trainer.money(w,title)>0:return false
	delivery_book(w,title,query)
	if query.deliveries.has(r.id) or query.reserved.has(r.id):return false
	if not failed:
		var stock:=E.counts(w,title)
		if Brain.shortage(recipe,stock)==0:return false
		var choice:=production_choice(w,a,r,stock,query)
		if choice!=int(r.building.get("setting",0)) and Brain.shortage(E.RECIPES[B.settings(r)[choice].recipe],stock)==0:return false
	var value:=INF
	for key in Settlement.recipe_index(w).get(B.type_of(r),[]):
		var inputs:Dictionary=E.RECIPES[key]["in"]
		var cost:=0
		for item in inputs:cost+=int(inputs[item])*w.Trainer.trade_price(w,item,true)
		if cost>0:value=minf(value,float(cost))
	if not is_finite(value):return false
	value*=float(r.building.hp)/float(B.TYPES[B.type_of(r)].hp)
	var sale:={"price":value,"bag":w.Trainer.bag(w,title)}
	if sale.bag==null:return false
	for uid in Settlement.contacts(w,w.pos(a.cell)):
		if uid==a.uid or budgets!=null and int(budgets.get(uid,0))<5:continue
		var b:Dictionary=w.animals[uid]
		if not B.near(w,r,w.pos(b.cell)) or not Settlement.time_available(w,b) or not Settlement.unassigned(b):continue
		if not Settlement.eligible(w,b) or provision_blocked(w,b) or not w.Tribes.Diplomacy.available(w,a,b):continue
		if not w.Tribes.Traits.willing(a,b,"social") or not w.Tribes.Traits.willing(b,a,"social"):continue
		production_choice(w,b,r,E.counts(w,owner(b)),{},sale)
	if sale.has("buyer"):
		var buyer:Dictionary=sale.buyer
		var item:String=sale.item
		var amount:int=sale.amount
		var before:int=sale.bag.quantity(item)
		if Settlement.give_stock(w,buyer,a,item,amount,sale.keep,true)!=amount:return false
		r.building.builder=owner(buyer)
		Settlement.commit_contact(w,buyer)
		pay_peer(w,budgets,buyer.uid)
		w.event("human_facility_sale",a.uid,{"facility":r.id,"owner":owner(buyer),"item":item,"amount":amount,"seller_before":before,"seller_after":E.counts(w,title).get(item,0),"buyer_before":sale.before,"buyer_after":E.counts(w,owner(buyer)).get(item,0),"default":failed,"accounted":1})
		return true
	# With no buyer, close only an unencumbered plant after prolonged insolvency.
	if failed and w.Trainer.money(w,title)==0 and w.minute-int(Accounts.distress(w,r).since)>=4320:
		var facility:String=r.id
		if B.operate(w,a,r,w.pos(a.cell),"pack",title):
			w.event("human_business_closed",a.uid,{"facility":facility,"issuer":title,"accounted":1})
			return true
	return false

# Stop new commissions after a shortfall. Fund the original wage in kind,
# or reclaim unencumbered stock before seeking a buyer for an idle plant.
static func restructure(w,a:Dictionary,r:Dictionary,bag,claim:Dictionary,budget:int,budgets:Variant,query:Dictionary)->int:
	var B=w.Entities.Buildings
	var here:Vector2i=w.pos(a.cell)
	var who:=owner(a)
	if not B.near(w,r,here):return 5 if approach_site(w,a,w.pos(r.cell)) else 0
	var item:String=claim.item
	var missing:=int(claim.required)-int(r.building.storage.get(item,0))
	if missing<=0:return 0
	var held:=Settlement.sale_reserve(a,item,2)
	if bag.quantity(item)>=held+missing and B.transfer(w,r,here,item,missing,true,who,"",true):
		S.spend(a,0.5)
		B.automatic_craft(w,r)
		return 5
	if r.building.has("production_job"):return 0
	delivery_book(w,who,query)
	if query.deliveries.has(r.id):return 0
	for id in r.building.storage:
		var amount:=mini(int(r.building.storage[id])-int(query.reserved.get(r.id,{}).get(id,0)),bag.capacity(id)-bag.quantity(id))
		if id==item and w.minute-int(claim.since)<2880:continue
		if amount>0 and B.transfer(w,r,here,id,amount,false,who):
			S.spend(a,0.5);receipt(w,a,"liquidate:"+id,true);return 5
	var recipe:Dictionary=E.RECIPES.get(B.setting(r).get("recipe",""),{})
	if not recipe.is_empty() and sell_idle(w,a,r,recipe,budgets,query):return 5
	return obtain(w,a,item,budget,budgets,held+missing-Settlement.committed_stock(a,item,w.minute),query)

static func industry_sites(w,a:Dictionary)->Array:
	var B=w.Entities.Buildings
	var here:Vector2i=w.pos(a.cell)
	var who:=owner(a)
	var rows:Array=[]
	for r in B.providers(w,"industry",here,12):
		if r.building.get("builder","")!=who:continue
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		var damage:bool=int(r.building.hp)*2<=int(spec.hp)
		var source:bool=B.power_role(r)=="source"
		if source and not damage and (not spec.has("fuel_item") or int(r.building.fuel_until)>w.minute+60):continue
		var claim:Dictionary={} if source else Accounts.distress(w,r)
		var priority:=3 if not claim.is_empty() else 2 if damage else 1 if source else 0
		rows.append({"site":r,"claim":claim,"damage":damage,"priority":priority,"distance":w.distance(here,w.pos(r.cell))})
	rows.sort_custom(func(x,y):return x.priority>y.priority if x.priority!=y.priority else x.distance<y.distance if x.distance!=y.distance else x.site.id<y.site.id)
	return rows

static func industry_work(w,a:Dictionary,budget:int=-1,budgets:Variant=null,sites:Variant=null)->int:
	if budget>=0 and budget<5 or not Settlement.eligible(w,a) or not a.human_job.is_empty() or not Settlement.unassigned(a):return 0
	var B=w.Entities.Buildings
	var who:=owner(a);var here:Vector2i=w.pos(a.cell)
	var bag=w.Trainer.bag(w,who)
	if bag==null:return 0
	var query:Dictionary={}
	for row in (industry_sites(w,a) if sites==null else sites):
		var r:Dictionary=row.site
		var spec:Dictionary=B.TYPES[B.type_of(r)]
		var claim:Dictionary=row.claim
		if not claim.is_empty():
			var recovery:=restructure(w,a,r,bag,claim,budget,budgets,query)
			if recovery>0:return recovery
			continue
		if row.damage:
			var repair:=restore_site(w,a,B.type_of(r),w.pos(r.cell),r,bag.counts,budget,budgets,query)
			if repair>0:return repair
			continue
		if B.power_role(r)=="source":
			var plan:=Settlement.power_plan(w,a,r,work_stations(w,a,query,24),bag.counts)
			if plan.kind in ["power_wait","blocked"]:continue
			var effort:=supply_step(w,a,plan,budget,budgets,24,query[24])
			if effort>0:return effort
			continue
		var recipe:Dictionary=E.RECIPES.get(B.setting(r).get("recipe",""),{})
		if recipe.is_empty():continue
		if sell_idle(w,a,r,recipe,budgets,query):return 5
		var box=B.storage_bag(w,r)
		if box==null:continue
		var output:String=recipe.out
		var take:int=mini(int(box.quantity(output)),mini(12-int(bag.quantity(output)),bag.capacity(output)-bag.quantity(output)))
		if take>0:
			if not B.near(w,r,here):
				if approach_site(w,a,w.pos(r.cell)):return 5
			elif B.transfer(w,r,here,output,take,false,who):
				S.spend(a,0.5);receipt(w,a,"industry_collect:"+output,true);return 5
			continue
		if r.building.has("production_job"):continue
		if B.near(w,r,here):
			var choice:=production_choice(w,a,r,bag.counts,query)
			if choice!=int(r.building.get("setting",0)) and B.operate(w,a,r,here,"configure:"+str(choice),who):
				S.spend(a,0.5);receipt(w,a,"production:"+str(B.setting(r).recipe),true);return 5
		if bag.quantity(output)+box.quantity(output)>=12:continue
		if not B.power_active(w,r):
			var power:=Settlement.power_plan(w,a,r,work_stations(w,a,query,24),bag.counts)
			if partner_service(w,a,power,budget,budgets,r):return 5
			if power.kind not in ["blocked","power_wait"]:
				var effort:=supply_step(w,a,power,budget,budgets,24,query[24])
				if effort>0:return effort
		for item in recipe["in"]:
			var missing:int=int(recipe["in"][item])-box.quantity(item)
			if missing<=0:continue
			delivery_book(w,who,query)
			if query.deliveries.get(r.id)==item:
				missing-=1
				if missing<=0:continue
			var n:int=mini(missing,bag.quantity(item)-Settlement.committed_stock(a,item,w.minute))
			if n<=0:
				if commission(w,a,r,item,query):return 5
				var effort:=obtain(w,a,item,budget,budgets,missing,query)
				if effort>0:return effort
			elif not B.near(w,r,here):
				if approach_site(w,a,w.pos(r.cell)):return 5
			elif B.transfer(w,r,here,item,n,true,who):
				S.spend(a,0.5);receipt(w,a,"industry_supply:"+item,true);return 5
	return 0

static func place(w,a:Dictionary,item:String,donate:bool=false)->bool:
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	# New powered loads join existing nearby physical networks when possible.
	if B.TYPES.get(item,{}).get("power","")=="load":
		var nodes:Array=[]
		for id in w.indexed_resource_ids("structure",here,12):
			var r:Dictionary=w.resources[id]
			if B.power_connected(r) and (B.power_role(r)=="source" or B.power_active(w,r)):nodes.append(r)
		nodes.sort_custom(func(x,y):return w.distance(here,w.pos(x.cell))<w.distance(here,w.pos(y.cell)))
		for r in nodes:
			if place_power(w,a,item,r.id,donate):return true
		if not nodes.is_empty():return false
	for d in w.DIRS:
		var p:Vector2i=here+d
		if not B.safe_cell(w,p,item):continue
		if B.place(w,a,item,p,here,false,owner(a),donate):
			a.activity="observe";receipt(w,a,"place:"+item,true);return true
	return false
static func station_busy(w,a:Dictionary,uid:String)->bool:
	return w.Entities.Buildings.station_busy(w,a,uid)
# Use the same paid care transaction for self and another resident.
# A distant medical worker must actually walk and carry the supplies.
static func health_work(w,a:Dictionary)->bool:
	if not w.has_method("advance_realtime") or not available(w,a) or not a.human_job.is_empty() or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"):return false
	var injury=w.Injury
	var stock:=E.counts(w,owner(a))
	var infected:bool=injury.infected(a)
	if injury.self_care(w,a):receipt(w,a,"medical:self",true);return true
	# Recover naturally in a clean accessible location, rather than
	# immediately returning to elective crafting while infected.
	if infected:
		var clinic:Dictionary=injury.clinic_site(w,a)
		if not clinic.is_empty() and a.energy>=50 and a.hunger<30 and a.thirst<25 and urban_access(w,a,clinic.room):return true
		if a.energy>=50 and a.hunger<30 and a.thirst<25:
			if int(stock.get("ECO_DRESSING",0))<=0 and paid_commercial_work(w,a,-1,null,"ECO_DRESSING",1)>0:return true
			if int(stock.get("ECO_DRESSING",0))>0 and int(stock.get("ECO_CANTEEN",0))>0 and int(stock.get("ECO_CANTEEN_FULL",0))==0 and water_source(w,a,true):return true
		var here:Vector2i=w.pos(a.cell)
		var soil:Dictionary=w.soil.get(w.key(here),{})
		if int(soil.get("waste_units",0))>=10000:
			for d in w.DIRS:
				var q:Vector2i=here+d
				if w.walkable(q) and int(w.soil.get(w.key(q),{}).get("waste_units",0))<1000 and move_to(w,a,q,2):return true
		if a.cleanliness>=55 and a.hunger<35 and a.thirst<30:
			rest_here(w,a,a.sleep_pressure>=35.0);return true
	return false

static func emergency_care(w,a:Dictionary,budgets:Variant=null)->bool:
	if not Settlement.eligible(w,a):return false
	var here:Vector2i=w.pos(a.cell)
	var stock:=E.counts(w,owner(a))
	var supplied:bool=int(stock.get("ECO_DRESSING",0))>0 and int(stock.get("ECO_CANTEEN_FULL",0))>0
	if not supplied and not stock.has("ECO_DRESSING") and not stock.has("ECO_CANTEEN_FULL") and a.human_mind.traits.sociability<0.5:return false
	var targets:Array=[]
	for b in w.Birds.Life.Perception.candidates(w,a,576.0):
		if b.uid==a.uid or b.species_id!="HUMAN" or not b.alive or b.has("underground") or b.has("rt_walk") or b.has("rt_space") or b.has("rt_air"):continue
		if float(b.get("infection_load",0))<10.0 and float(b.get("bleeding",0))<=0:continue
		var d:int=w.distance(here,w.pos(b.cell))
		if d>18 or not w.Trainer.physical_contact(w,here,b,18):continue
		targets.append({"body":b,"distance":d,"critical":b.hp==0})
	targets.sort_custom(func(x,y):return x.critical if x.critical!=y.critical else x.distance<y.distance)
	if targets.is_empty():return false
	if not supplied:
		if int(stock.get("ECO_DRESSING",0))<=0:return career_supply(w,a,["ECO_DRESSING"],2,budgets)
		if int(stock.get("ECO_CANTEEN_FULL",0))<=0:
			if int(stock.get("ECO_CANTEEN",0))>0:return water_source(w,a,true)
			return career_supply(w,a,["ECO_CANTEEN"],1,budgets)
	for row in targets.slice(0,3):
		var b:Dictionary=row.body
		if row.distance<=1:
			if preload("res://runtime/ecology/ecology_injury.gd").care(w,a,b):
				if budgets!=null and w.changed_record.is_valid():w.changed_record.call(b.uid)
				receipt(w,a,"medical:"+b.uid,true);return true
		elif approach_site(w,a,w.pos(b.cell),18):return true
	return false

static func public_exit(w,a:Dictionary,trip:Dictionary)->bool:
	if trip.is_empty():return false
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var gate:Dictionary=B.layer_at(w,trip.door,2)
	if B.live(w,gate) and B.gate(B.type_of(gate)) and not gate.building.open:
		if B.near(w,gate,here):return B.operate(w,a,gate,here,"door",owner(a))
		return approach_site(w,a,trip.door,24)
	return move_to(w,a,trip.goal,24)

static func toilet_work(w,a:Dictionary)->bool:
	return public_exit(w,a,w.Waste.toilet_goal(w,a))

static func sanitation_work(w,a:Dictionary)->bool:
	if not w.has_method("advance_realtime") or a.energy<10:return false
	var here:Vector2i=w.pos(a.cell);var sources:Array=[]
	var room:Dictionary=w.Waste.public_room(w,here)
	if room.is_empty():
		# Maintain a known assigned workplace even when the resident is
		# just outside. No search of all soil or distant unknown rooms.
		var job:Dictionary=a.human_mind.get("occupation",{})
		for site in w.totals.get("kanto_urban_v1",[]):
			if not job.has("door") or w.pos(site.door)!=w.pos(job.door) or w.distance(here,w.pos(site.door))>16:continue
			var rect:=Rect2i(int(site.rect[0]),int(site.rect[1]),int(site.rect[2]),int(site.rect[3]))
			var dirty:=false
			for y in range(rect.position.y,rect.end.y):
				for x in range(rect.position.x,rect.end.x):
					if int(w.soil.get(w.key(Vector2i(x,y)),{}).get("waste_units",0))>=10000:dirty=true;break
				if dirty:break
			if dirty and urban_access(w,a,site):return true
			break
	if not room.is_empty():
		var rect:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3]))
		for y in range(rect.position.y,rect.end.y):
			for x in range(rect.position.x,rect.end.x):
				var p:=Vector2i(x,y)
				var n:int=int(w.soil.get(w.key(p),{}).get("waste_units",0))
				if n>=1000:sources.append({"p":p,"n":n,"d":w.distance(here,p)})
	else:
		for d in [Vector2i.ZERO]+w.DIRS:
			var p:Vector2i=here+d
			var n:int=int(w.soil.get(w.key(p),{}).get("waste_units",0))
			if n>=1000:sources.append({"p":p,"n":n,"d":w.distance(here,p)})
	if not room.is_empty() and not sources.is_empty():
		var B=w.Entities.Buildings;var door:Vector2i=w.pos(room.door);var gate:Dictionary=B.layer_at(w,door,2)
		if B.live(w,gate) and B.gate(B.type_of(gate)) and not gate.building.open:
			if B.near(w,gate,here):return B.operate(w,a,gate,here,"door",owner(a))
			if approach_site(w,a,door,24):return true
	sources.sort_custom(func(x,y):return x.d<y.d if x.d!=y.d else x.n>y.n)
	for row in sources.slice(0,4):
		var source:Vector2i=row.p
		var dest:Vector2i=w.Waste.sanitation_destination(w,source)
		if dest.x<0:continue
		if w.Waste.sanitation(w,a,source,dest)>0:return true
		# Touch both ends of the transfer, never push through a closed wall.
		for stand in [source,dest]:
			if w.walkable(stand) and w.distance(here,stand)<=12 and move_to(w,a,stand,12):return true
	return false

# Native starts, interrupted work and resumed coarse work share one
# canonical job and one deadline owner. No new serialized task state.
static func start_job(w,a:Dictionary,j:Dictionary)->void:
	a.human_job=j;a.activity="observe"
	w.task_calendar.schedule("human_work",a.uid,int(j.due))
static func clear_job(w,a:Dictionary)->void:
	a.human_job={};w.task_calendar.cancel("human_work",a.uid)
static func cancel_job(w,a:Dictionary,cooldown:bool=true)->void:
	var j:Dictionary=a.get("human_job",{})
	clear_job(w,a)
	if j.is_empty():return
	receipt(w,a,"craft:"+str(j.recipe),false)
	if cooldown:a.human_due=w.minute+5
static func valid_job(w,a:Dictionary,j:Dictionary)->bool:
	var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var ok:bool=ready(w,a) and Brain.need_goal(a)=="" and a.activity=="observe" and j.cell==a.cell and not a.has("rt_walk") and not a.has("rt_space") and not a.has("rt_air")
	if ok and j.has("station"):
		var r:Dictionary=w.resources.get(j.station,{})
		ok=B.station_matches(r,E.RECIPES[j.recipe].get("station","")) and B.near(w,r,here)
		if ok and j.has("heat_until"):ok=B.lit(w,r) and r.building.fuel_until==j.heat_until
	return ok
static func finish(w,a:Dictionary)->void:
	var j:Dictionary=a.human_job
	if j.is_empty():w.task_calendar.cancel("human_work",a.uid);return
	var ok:=valid_job(w,a,j)
	if ok and w.minute<int(j.due):
		w.task_calendar.schedule("human_work",a.uid,int(j.due));return
	if ok and w.minute<=int(j.due)+5:
		ok=E.complete(w,a.human_equipment,a,j.recipe,false,owner(a),w.pos(a.cell),str(j.get("station",""))).ok
	else:ok=false
	clear_job(w,a)
	if a.activity=="awake":a.activity="observe"
	receipt(w,a,"craft:"+str(j.recipe),ok)
	a.human_due=w.minute+5
# Both representations spend the first successful action. Native combat
# requires live opponents. Remote movement charges its own traversed path.
static func resident_work(w,a:Dictionary,budgets:Variant=null)->int:
	var budget:int=-1 if budgets==null else int(budgets[a.uid])
	if budget>=0 and budget<5:return 0
	var mind:Dictionary=a.human_mind
	var native:bool=budgets==null
	if mind.has("personal_work") and not provision_blocked(w,a):
		var ongoing:=continue_personal_craft(w,a,budget)
		if ongoing>0:return ongoing
		if mind.has("personal_work"):return -1
	if not native and emergency_care(w,a,budgets):return 5
	if mind.has("employment") and employment_work(w,a):return 5
	if mind.has("procurement") and not provision_blocked(w,a) and procurement_work(w,a):return 5
	var capital:=upkeep_work(w,a,budget,budgets)
	if capital>0:return capital
	var provision:=Settlement.household_provision(w,a,budgets)
	if not provision.is_empty():
		pay_peer(w,budgets,provision.recipient)
		return 5
	var need:=provision_deficit(w,a)
	if need.get("food",false) or need.get("water",false):
		if provision_work(w,a,need):return 5
		var subsistence:=livelihood_work(w,a,budget,budgets)
		if subsistence>0:return subsistence
		if budgets==null and not (w.has_method("advance_realtime") and w.FoodSearch.seek(w,a)):rest_here(w,a,false)
		return -1 # Survival still blocks discretionary work. No labor charged.
	var window:=career_due(w,a)
	var result:=choose_work(w,a,budget,budgets,window)
	if window:
		mind.career_review=w.minute+60
		if not native and w.changed_record.is_valid():w.changed_record.call(a.uid)
	return result

static func choose_work(w,a:Dictionary,budget:int,budgets:Variant,window:bool)->int:
	var mind:Dictionary=a.human_mind
	var native:bool=budgets==null
	var region:=str(w.get_meta("region_id","local"))
	var job:Dictionary=mind.get("occupation",{})
	var free:=Settlement.unassigned(a) and Settlement.eligible(w,a)
	var bag:=E.counts(w,owner(a))
	var team:Array=w.Trainer.team(w,owner(a))
	var offers:Dictionary={"livelihood":20.0,"trade":8.0}
	var sites:=industry_sites(w,a) if free else []
	if not sites.is_empty():
		offers.industry=12.0+10.0*sites[0].priority-0.25*sites[0].distance
	# Prefer finishing a recent installation before starting a speculative trip.
	# Normal workplace checks still own demand, distance, access and payment.
	if free and not mind.memories.is_empty():
		var last:Dictionary=mind.memories.back()
		if last.ok and last.region==region and last.task.begins_with("place:") and w.minute-int(last.minute)<=60:
			var spec:Dictionary=w.Entities.Buildings.TYPES.get(last.task.trim_prefix("place:"),{})
			if spec.has("fuel_item") and int(bag.get(spec.fuel_item,0))-Settlement.committed_stock(a,spec.fuel_item,w.minute)>=int(spec.fuel):
				offers.livelihood+=20.0
	var gear:=Brain.equipment_choice(a.human_equipment,E.GOODS)
	if gear!="":offers.equip=30.0
	if not team.is_empty():
		if recovery_work(w,a,budgets,team,bag):
			if not native and w.changed_record.is_valid():
				for uid in team:w.changed_record.call(uid)
			return 5
		offers.service=16.0
	if free:
		if window and mind.traits.sociability>=0.5 and not a.get("player_avatar",false):offers.negotiate=12.0+10.0*mind.traits.sociability
		if window or mind.home.is_empty():offers.housing=38.0 if mind.home.is_empty() else 12.0
		if window:offers.shelter=21.0 if mind.home.is_empty() else 12.0
		var recruiting:bool=ball_stock(bag)>0 and w.Trainer.slot(w,owner(a))>=0
		if not team.is_empty() or recruiting:
			offers.practice=12.0+10.0*mind.traits.ambition+float(recruiting)*4.0
		if window or not team.is_empty():offers.travel=12.0+10.0*mind.traits.ambition
	var demand:=Settlement.restock(w,a,bag,region,false) if free else {}
	if free and mind.aim in SUPPLY_ITEMS:offers.supply=35.0
	elif window and mind.aim=="" and demand.keys().any(func(item):return item in SUPPLY_ITEMS):offers.supply=14.0
	if not demand.is_empty():offers.shop=23.0+mini(8,demand.size())
	elif window and free and processing_stock(w,a,bag):offers.shop=23.0
	elif window and free and (ball_stock(bag)>0 or bag.has("POTION") or bag.has("ANTIDOTE") or not market_post(w,a).is_empty()):offers.shop=15.0+8.0*mind.traits.sociability
	if job.get("region","")==region and job.has("door") and w.inside(w.pos(job.door)):
		var site:Vector2i=w.pos(job.door)
		var risk:float=20.0*float(mind.traits.caution) if w.Defense.hazard_memory(w,a,site) else 0.0
		offers.commute=16.0-0.5*w.distance(w.pos(a.cell),site)-risk
	if not mind.has("employment") and mind.traits.curiosity>=0.55:
		offers.learn=11.0
		if window and mind.traits.curiosity>=0.57:offers.prospect=10.0
	var tending:bool=not mind.get("crops",[]).is_empty()
	if tending:offers.farm=24.0
	elif a.energy>=55 and a.hunger<25 and a.thirst<25:
		for item in bag:
			if not w.Entities.Berries.plantable(item):continue
			var edible:bool=w.Entities.Berries.wild_food(item)
			var surplus:int=int(bag[item])-Settlement.committed_stock(a,item,w.minute)-int(edible)
			if surplus<=0:continue
			var support:=int(bag.get("ECO_COMPOST",0)>0)+int(bag.get("ECO_CANTEEN_FULL",0)>0)
			offers.farm=maxf(offers.get("farm",0.0),23.0 if not edible else 9.0+mini(6,surplus)+4.0*support)
			if offers.farm>=23.0:break
	for goal in Brain.rank_work(a,region,w.minute,offers):
		var minutes:=0
		match goal:
			"equip":
				if E.equip(w,a.human_equipment,gear,owner(a)):
					receipt(w,a,"equip:"+gear,true);return 5
			"negotiate":
				if negotiate(w,a,budgets):return 5
			"livelihood":minutes=livelihood_work(w,a,budget,budgets)
			"supply":
				if supply_work(w,a,bag,demand,budgets):return 5
			"housing":
				if vacant_work(w,a):return 5
			"shelter":minutes=shelter_work(w,a,budget,budgets)
			"industry":minutes=industry_work(w,a,budget,budgets,sites)
			"trade":minutes=paid_commercial_work(w,a,budget,budgets)
			"shop":
				minutes=merchant_craft(w,a,budget,demand)
				if minutes==0 and merchant_work(w,a,window,budgets):return 5
			"commute":
				if urban_work(w,a):return 5
			"service":
				if service_work(w,a):
					if not native and w.changed_record.is_valid():
						for uid in team:w.changed_record.call(uid)
					return 5
			"practice":
				if native and (rival_work(w,a) or roster_work(w,a)):return 5
				if training_work(w,a,budgets):return 5
			"travel":
				if native:
					if w.has_method("advance_realtime") and prepare_rival_trip(w,a):return 5
				elif w.has_meta("region_id") and w.get_meta("regional_migration_enabled",true):
					var migration=preload("res://runtime/ecology/ecology_kanto_migration.gd")
					if migration.market_due(w,a,false,false,true):
						var leg:=mini(58,int(migration.market_distance(w,a))+10)
						if not Brain.travel_ready(w,a,migration.travel_stock(w,a),leg):minutes=prepare_trip(w,a,leg,budget,budgets)
			"farm":
				var before:int=-1 if native else int(budgets[a.uid])
				if farm(w,a):
					if not native:w.event("remote_human_farm",a.uid,{"minutes":maxi(5,before-int(budgets[a.uid])),"region":region})
					return 5
			"prospect":
				if prospect(w,a):return 5
			"learn":
				var lesson:=study_offer(w,a,budgets)
				if not lesson.is_empty():
					pay_peer(w,budgets,lesson.teacher)
					return 5
				if teach_idle_peer(w,a,budgets):return 5
		if minutes!=0:return minutes
	return 0

static func execute(w,a:Dictionary,shared_goal:String="",excluded:Array=[],occupants:Dictionary={})->void:
	var profile:bool=w.has_method("perf_add") and w.get_meta("detailed_city_perf",false)
	var stamp:=Time.get_ticks_usec() if profile else 0
	w.set_meta("human_contacts",{"occupancy":occupants})
	var here:Vector2i=w.pos(a.cell)
	_profile_impl_execute(w,a,shared_goal,excluded)
	Settlement.contact_moved(w,a,here)
	w.remove_meta("human_contacts")
	if profile:w.perf_add("human_execute",stamp)
static func _profile_impl_execute(w,a:Dictionary,shared_goal:String="",excluded:Array=[])->void:
	if a.has("underground"):
		cave_execute(w,a);return
	if not a.human_job.is_empty():finish(w,a);return
	if not available(w,a) or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or w.minute<int(a.human_due):return
	a.human_mind.erase("idle_review")
	a.human_mind.erase("blocked_need")
	var who:=owner(a);var bag:=E.counts(w,who);var here:Vector2i=w.pos(a.cell);var B=w.Entities.Buildings
	var need:=Brain.need_goal(a)
	if B.deck_supported(w,a) and need!="":
		var food:=Brain.bag_food(w,bag,E.GOODS,need=="water",a)
		if need=="food" and consume(w,a,food) or need=="water" and E.GOODS.get(food,{}).get("use",{}).get("thirst",0)>0 and consume(w,a,food):
			a.human_due=w.minute+5;return
		if need=="water":
			for d in [Vector2i.ZERO]+w.DIRS:
				var r:Dictionary=B.upper_at(here+d,w.resources)
				if B.water_capacity(B.type_of(r))>0 and B.operate(w,a,r,here,"water_drink",who):
					a.human_due=w.minute+5;receipt(w,a,"drink",true);return
		B.navigate_upper(w,a,here,true)
		a.human_due=w.minute+5;return
	if need!="":
		a.human_mind.rest_mode=""
		var ok:=seek_supply(w,a,need,true)
		if not ok and w.has_method("advance_realtime"):
			if a.energy<22:
				rest_here(w,a,true);ok=true
			elif w.FoodSearch.seek(w,a):ok=true
		if ok:a.human_due=w.minute+5
		else:
			wait_for_change(w,a)
			a.human_mind.blocked_need=need
		return
	if health_work(w,a):a.human_due=w.minute+5;return
	if toilet_work(w,a):a.human_due=w.minute+5;return
	if w.Vitals.percent(a)<65 and bag.get("ECO_DRESSING",0)>0 and consume(w,a,"ECO_DRESSING"):
		a.human_due=w.minute+5;return
	var rest:=Brain.rest_goal(a,a.human_mind.get("rest_mode",""),w.Vitals.percent(a)) 
	if rest=="" and a.human_mind.aim in SUPPLY_ITEMS and a.energy<50.0:rest="rest"
	a.human_mind.rest_mode=rest
	if rest!="":
		rest_action(w,a,rest=="sleep")
		a.human_due=w.minute+5;return
	if B.deck_supported(w,a):
		B.navigate_upper(w,a,here,true)
		a.human_due=w.minute+5;return
	if not ready(w,a) or a.has("region_journey"):return
	if Brain.Human.child(a):
		load("res://runtime/ecology/ecology_human_family.gd").follow(w,a)
		a.human_due=w.minute+5
		return
	a.human_due=w.minute+5
	if emergency_care(w,a) or sanitation_work(w,a):return
	if w.has_method("advance_realtime") and w.totals.has(w.LegacyWorld.LEGENDARY_KEY) and not w.totals.has(w.LegacyWorld.LEGENDARY_SIGHT_KEY):
		w.LegacyWorld.legendary_sighting(w,a)
	var mind:Dictionary=a.human_mind
	# A real ongoing tournament is a paid-time commitment, not idle
	# leisure. Urgent nutrition and rest already ran above. A stale
	# host reference never keeps a resident away from ordinary work.
	if w.has_method("advance_realtime"):
		var challenger:Dictionary=Adventure.active_host(w,a)
		if not challenger.is_empty():
			var series:Dictionary=Adventure.active_series(w,challenger)
			var venue:Dictionary=Adventure.room(w,a)
			if not venue.is_empty() and not Adventure.inside_room(w,a,venue):
				urban_access(w,a,venue)
			elif series.session=="":
				prepare_challenge(w,challenger,a,series.repeat)
			return
		elif mind.has("hosted_challenge"):mind.erase("hosted_challenge")
		var pending:Dictionary=Adventure.active_series(w,a)
		if not pending.is_empty():
			if pending.session=="":
				var foe:Dictionary=w.animals.get(pending.opponent,{})
				if not foe.is_empty():
					if contest_start(w,a,foe,"",true,pending.repeat):return
					if prepare_challenge(w,a,foe,pending.repeat):return
					for uid in Adventure.remaining(pending,"first"):
						var partner:Dictionary=w.animals.get(uid,{})
						if release_in_venue(w,a,partner,Adventure.room(w,foe)):return
			return
	if bag.get("ECO_CANTEEN",0)>0 and bag.get("ECO_CANTEEN_FULL",0)==0 and water_source(w,a,true):return
	if shared_goal=="":
		a.human_due=w.minute
		var spent:=resident_work(w,a)
		if spent!=0:
			a.human_due=maxi(int(a.human_due),w.minute+maxi(5,spent))
			return
		a.human_due=w.minute+5
	elif provision_blocked(w,a):
		if not provision_work(w,a) and not (w.has_method("advance_realtime") and w.FoodSearch.seek(w,a)):rest_here(w,a,false)
		return
	elif retail_production(w,a,shared_goal) or study(w,a):return
	if mind.traits.sociability>=0.55 and social(w,a,shared_goal!=""):return
	if shared_goal!="" and farm(w,a):return
	project_work(w,a,shared_goal,excluded)

static func project_work(w,a:Dictionary,shared_goal:String,excluded:Array,budgets:Variant=null)->int:
	var mind:Dictionary=a.human_mind
	var B=w.Entities.Buildings
	var bag:=E.counts(w,owner(a))
	var facilities:=stations(w,a)
	var goal:String=shared_goal if shared_goal!="" else mind.aim
	if shared_goal=="" and goal in SUPPLY_ITEMS:
		wait_for_change(w,a);return 0
	if goal in excluded:goal=""
	var supplied:=Settlement.project_supply(w,facilities) if shared_goal=="" else facilities
	if shared_goal=="" and (goal=="" or supplied.has(goal) or not B.TYPES.has(goal) and bag.get(goal,0)>0):
		goal=Brain.choose_project(mind,bag,supplied,Brain.retry_projects(mind,str(w.get_meta("region_id","local")),w.minute),w.minute,E.GOODS,excluded)
	if shared_goal=="":mind.aim=goal
	if goal=="":
		wait_for_change(w,a);return 0
	var kit:=Brain.station_kit(goal,Settlement.free_stock(w,a,bag),B.TYPES) if B.TYPES.has(goal) else goal
	var step:Dictionary={"kind":"place","item":kit} if kit!=goal else Settlement.next_step(w,a,goal,{},24,1,{},facilities)
	if step.kind=="power_wait":
		wait_for_change(w,a);return 0
	var tribe:String=w.Tribes.group_of(w,a.uid) if shared_goal!="" else ""
	var spent:=project_step(w,a,goal,step,facilities,tribe,budgets)
	if spent<=0:
		receipt(w,a,"project:"+goal,false);mind.aim="";wait_for_change(w,a,w.minute+90)
	return spent

static func project_step(w,a:Dictionary,goal:String,step:Dictionary,facilities:Dictionary,tribe:String,budgets:Variant=null)->int:
	if step.kind=="ready":
		if not w.Entities.Buildings.TYPES.has(goal):return 0
		step={"kind":"place","item":goal}
	if tribe!="" and step.kind=="place" and (step.item==goal or w.Entities.Buildings.TYPES.get(step.item,{}).get("station","")==goal):
		# An operator-funded automatic workshop needs its operator's live
		# account for procurement and payroll. Preserve communal/legacy title.
		var job:Dictionary=w.tribes.get(tribe,{}).get("human_work",{})
		var private_machine:bool=job.get("worker","")==a.uid and job.get("goal","")==goal and not job.get("shared_inputs",true) and w.Entities.Buildings.TYPES.get(goal,{}).get("automatic_recipe",false)
		return 5 if place(w,a,step.item,not private_machine) else 0
	if step.kind=="collect":
		var material:="wood" if step.item=="ECO_WOOD" else "stone" if step.item in ["ECO_STONE","ECO_RAW_METAL","ECO_RAW_STONE"] else ""
		if material!="":
			var best:=Brain.equipment_choice(a.human_equipment,E.GOODS,material)
			if best!="" and a.human_equipment.slots.get("hand","")!=best:
				receipt(w,a,"equip:"+best,E.equip(w,a.human_equipment,best,owner(a)));return 5
		if tribe!="":
			var available:Array=[]
			if budgets!=null:
				for uid in Settlement.contacts(w,w.pos(a.cell)):
					if uid!=a.uid and int(budgets.get(uid,0))>=5:available.append(uid)
			if budgets==null or not available.is_empty():
				var seller:=Settlement.market(w,a,step.item,available)
				if seller!="":
					pay_peer(w,budgets,seller)
					return 5
	return supply_step(w,a,step,-1 if budgets==null else int(budgets[a.uid]),budgets,24,facilities,tribe)

# Within a paid batch, let concrete needs and pending orders reach peers
# before speculative work consumes their labor. Keep ties in admission order.
static func work_order(w,ids:Array)->Array:
	var urgent:Array=[];var pending:Array=[];var free:Array=[]
	for uid in ids:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not a.has("human_mind"):continue
		if Brain.need_goal(a)!="":urgent.append(uid)
		elif a.human_mind.aim!="" or not Settlement.unassigned(a):pending.append(uid)
		else:free.append(uid)
	urgent.append_array(pending);urgent.append_array(free)
	return urgent

static func local_settlements(w,ready_ids:Dictionary)->Dictionary:
	var assignments:Dictionary={}
	if ready_ids.is_empty():return assignments
	for g in w.tribes.values():
		if g.family!="human" or g.members.size()<2:continue
		var ids:Array=[]
		for uid in g.members:
			if not ready_ids.has(uid) or not w.animals.has(uid):continue
			assignments[uid]={"goal":"","exclude":Settlement.PUBLIC}
			if w.animals[uid].activity=="observe" and Settlement.project_ready(w,w.animals[uid]):ids.append(uid)
		if ids.is_empty():continue
		var job:=Settlement.plan(w,g,ids)
		if job.is_empty():continue
		var worker:Dictionary=w.animals[job.worker]
		assignments[job.worker]={"goal":job.goal,"exclude":[]}
		if not worker.human_job.is_empty() or worker.human_mind.has("personal_work"):continue
		if job.has("progress") and Settlement.resume_native(w,worker,job):
			ready_ids.erase(job.worker)
			continue
		var step:=Settlement.next_step(w,worker,job.goal,Settlement.offers(w,g,worker,ids),24)
		var donor:=Settlement.donate(w,g,worker,ids,step)
		if donor!="":
			for uid in [donor,job.worker]:
				w.animals[uid].human_due=w.minute+5
				ready_ids.erase(uid)
	return assignments
# The existing biology transaction advances one actual resident work
# unit at a time. Synchronous callers drain these same steps; no second
# execution path, independent time source or persisted job ledger.
static func advance(w,ready_ids:Dictionary,pending_ids:Dictionary)->void:
	var state:Dictionary={}
	while not advance_step(w,ready_ids,pending_ids,state):pass

static func advance_step(w,ready_ids:Dictionary,pending_ids:Dictionary,state:Dictionary)->bool:
	if w.biology_pending():return true
	if state.is_empty():
		for worker in w.task_calendar.due("human_contract",w.minute):
			w.task_calendar.cancel("human_contract",worker)
			var body:Dictionary=w.animals.get(worker,{})
			if body.is_empty():continue
			expire_order(w,body)
			if body.get("human_mind",{}).has("employment"):schedule_order(w,body)
		state.phase=0;state.ids=w.task_calendar.due("human_series",w.minute).keys();state.cursor=0
	while true:
		var phase:int=state.phase
		if phase==2:
			# Only in-flight craft owners enter the completion/validation
			# phase. Preserve the biological ready order for competing jobs.
			state.phase=3;state.ids=[];state.cursor=0
			var Family=preload("res://runtime/ecology/ecology_human_family.gd")
			var household:={"pending":[],"peers":[]}
			for uid in ready_ids:
				var person:Dictionary=w.animals.get(uid,{})
				if not person.get("human_job",{}).is_empty():state.ids.append(uid)
				else:Family.admit(w,person,household)
			if not household.pending.is_empty():Family.tick(w,ready_ids,func(a,b,site):return w.spawn("HUMAN",site,"FEMALE" if w.rng.randi_range(0,1)==0 else "MALE",false,[a.uid,b.uid]),false,household)
			state.due=w.task_calendar.due("human_work",w.minute)
			return false
		if phase==5:
			if ready_ids.is_empty():return true
			state.occupants={};state.assignments=local_settlements(w,ready_ids)
			state.phase=6;state.ids=work_order(w,ready_ids.keys());state.cursor=0
			return false
		if state.cursor>=state.ids.size():
			state.cursor=0;state.phase=phase+1
			match phase:
				0:state.ids=pending_ids.keys()
				1:state.ids=[]
				3:state.ids=state.due.keys()
				4:state.ids=[]
				6:return true
			continue
		var uid:String=state.ids[state.cursor];state.cursor+=1
		match phase:
			0:
				var body:Dictionary=w.animals.get(uid,{})
				if not body.is_empty() and body.get("human_mind",{}).has("challenge"):
					Adventure.reconcile_series(w,body)
				else:w.task_calendar.cancel("human_series",uid)
			1:
				if not ready_ids.has(uid):
					var a:Dictionary=w.animals.get(uid,{})
					if not a.is_empty() and not a.get("human_job",{}).is_empty():cancel_job(w,a)
			3:
				var a:Dictionary=w.animals.get(uid,{})
				var j:Dictionary=a.get("human_job",{})
				if not j.is_empty():
					ready_ids.erase(uid)
					if state.due.has(uid) or int(j.due)<=w.minute:
						finish(w,a);state.due.erase(uid)
					elif not valid_job(w,a,j):
						if a.activity=="awake":a.activity="observe"
						cancel_job(w,a)
					else:w.task_calendar.schedule("human_work",uid,int(j.due))
			4:
				if not w.animals.has(uid) or w.animals[uid].get("human_job",{}).is_empty():w.task_calendar.cancel("human_work",uid)
			6:
				var a:Dictionary=w.animals.get(uid,{})
				if not a.is_empty() and a.has("human_mind"):
					var plan:Dictionary=state.assignments.get(uid,{})
					if a.activity=="observe" or not a.human_job.is_empty():execute(w,a,plan.get("goal",""),plan.get("exclude",[]),state.occupants)
		return false
	return true
