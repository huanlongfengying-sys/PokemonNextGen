extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Shared bird life policy. State is stored on the original individual/tree.
## No secondary population, HP, economy, or clock.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Life=preload("res://runtime/ecology/ecology_bird_life.gd")
const CHICK_MINUTES:=720
const SEED_CAPACITY:=30
static func install(w)->bool:
	if w.totals.get("bird_family_installed",false): return true
	var sites:Array=install_seed_resources(w)
	if sites.size()<6: return false
	var i:=0
	for species in ["PIDGEY","PIDGEY","PIDGEOTTO","PIDGEOTTO","PIDGEOT","PIDGEOT"]:
		var uid:String=w.spawn(species,sites[(i*7)%sites.size()],"FEMALE" if i%2==0 else "MALE",false,[],true)
		if uid=="": return false
		remember_tackle(w,w.animals[uid])
		w.event("bird_founder",uid,{"species":species})
		i+=1
	w.totals.bird_family_installed=true
	return true

static func install_seed_resources(w)->Array:
	# Food owner is independent of the legacy bird population installer.
	var ids:Array=w.resources.keys(); ids.sort()
	var sites:Array=[]
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind!="flower": continue
		var seed_id:String="seed:"+str(id).get_slice(":",1)
		if w.resources.has(seed_id): sites.append(w.pos(w.resources[seed_id].cell)); continue
		for d in [Vector2i(1,2),Vector2i(-1,2),Vector2i(2,-1),Vector2i(-2,-1)]:
			var p:Vector2i=w.pos(r.cell)+d
			if w.walkable(p) and w.resource_at(p)=="":
				w.add_resource(seed_id,"seed",p,SEED_CAPACITY)
				sites.append(p); break
	if sites.size()>=6:
		w._rebuild_geometry()
		if not w.totals.has("seed_initial"): w.totals.seed_initial=sites.size()*SEED_CAPACITY
	return sites

static func remember_tackle(w,a:Dictionary)->bool:
	# Native level-one move, remembered by the canonical move owner.
	for m in a.moves:
		if m.id=="TACKLE": return true
	if not w.individual.species(a).moves.any(func(x):return x[0]<=a.level and x[1]=="TACKLE"): return false
	var p=w.individual.unit(a)
	if not p.learn_move("TACKLE"): return false
	return true

static func eat_seed(w,a:Dictionary,amount:int)->void:
	var before:float=a.hunger
	a.seed_eaten=int(a.get("seed_eaten",0))+amount
	w.totals.seed_eaten=int(w.totals.get("seed_eaten",0))+amount
	a.hunger=maxf(0,float(a.hunger)-Profiles.Size.food_satiation(a,amount,8.0,Profiles.get_profile(a)))
	a.activity="eat_seed"
	w.Experience.nutrition(w,a,"seed",float(amount)/Profiles.Size.demand(a,Profiles.get_profile(a)),0,before-a.hunger)
	if Profiles.bird(a) and not dependent(a): remember_tackle(w,a)

# Nutritional qualification uses retained intake, not raw fruit mass.
# Keep actual seed counts unchanged and share this owner in both modes.
static func credit_fruit(a:Dictionary,before:float)->void:
	if not Profiles.bird(a):return
	var p:=Profiles.get_profile(a)
	var retained:=maxf(0.0,before-float(a.hunger))*Profiles.Size.food_demand(a,p)/(8.0*Profiles.Size.FOOD_UNIT_FACTOR)
	a.bird_fruit_credit=snappedf(minf(20.0,float(a.get("bird_fruit_credit",0.0))+retained),0.000001)
static func hatched(w,a:Dictionary)->void:
	if a.attached!="": a.bird_home=a.attached
	a.bird_feeds=0
	a.bird_growth_origin=1
	a.seed_eaten=0;a.erase("bird_fruit_credit")
	w.event("chick_hatched",a.uid,{"tree":a.attached,"parents":a.parents.duplicate()})

static func dependent(a:Dictionary)->bool:
	return Profiles.bird(a) and not a.is_egg and a.alive and a.get("bird_home","")!="" and a.attached==a.bird_home and (int(a.stage_age)<CHICK_MINUTES or int(a.get("bird_feeds",0))<2 and int(a.stage_age)<CHICK_MINUTES*2)

static func nursery_occupied(w,r:Dictionary)->bool:
	for uid in r.occupants:
		if not w.SpatialMotion.resident(w,uid).is_empty() and dependent(w.SpatialMotion.resident(w,uid)): return true
	return false

static func child_for(w,a:Dictionary)->Dictionary:
	var load:Dictionary=a.get("bird_carry",{})
	if not load.is_empty():
		var child:Dictionary=w.animals.get(load.get("child",""),{})
		return child if not child.is_empty() and dependent(child) and a.uid in child.parents else {}
	var ids:Array=w.animals.keys(); ids.sort()
	for uid in ids:
		var b:Dictionary=w.animals[uid]
		if a.uid in b.parents and dependent(b): return b
	return {}

static func lose_carry(w,a:Dictionary)->void:
	var pack:Dictionary=a.get("bird_carry",{})
	if pack.is_empty(): return
	if pack.get("meat",false):
		w.Meat.release(w,pack)
		return
	var key:String="bird_"+str(pack.kind)+"_lost"
	w.totals[key]=int(w.totals.get(key,0))+int(pack.amount)
	w.event("chick_food_lost",a.uid,pack.duplicate(true))
	a.erase("bird_carry")

static func feed_child(w,a:Dictionary,child:Dictionary)->bool:
	var pack:Dictionary=a.get("bird_carry",{})
	if child.is_empty() or not dependent(child):
		if not pack.is_empty():
			# An orphaned load is eaten by the carrier, not regenerated.
			if pack.kind=="prey": eat_prey(w,a,pack)
			elif pack.kind=="seed": eat_seed(w,a,int(pack.amount))
			else:
				a.thirst=maxf(0,float(a.thirst)-Profiles.Size.satiation(a,int(pack.amount),12.0,Profiles.get_profile(a)))
				w.totals.water_drunk+=int(pack.amount)
				w.Experience.nutrition(w,a,"water",float(pack.amount)/Profiles.Size.demand(a,Profiles.get_profile(a)))
			a.erase("bird_carry")
		return false
	if a.hunger>=65 and pack.get("kind")=="prey":
		eat_prey(w,a,pack); a.erase("bird_carry"); return true
	if a.hunger>=65 or a.thirst>=70 or a.energy<25: return false
	if pack.is_empty():
		if child.hunger<40 and child.thirst<45: return false
		var kind: String="water" if child.thirst>=45 and child.thirst>child.hunger else "seed"
		var target:Dictionary=w.nearest(a,kind)
		if target.is_empty(): return false
		var reached:=false
		if w.continuous_space_enabled:
			var site:Dictionary=Motor.Contact.water_site(w,a,target.goal,w.water_cells) if kind=="water" else Motor.Contact.food_site(w,a,w.resources[target.id],target.goal)
			if site.is_empty() or (kind=="water" and site.get("water_id","")!=target.id): return false
			reached=not a.has("rt_space") and not a.has("rt_walk") and a.attached=="" and not w.SpatialMotion.airborne(a) and w.pos(a.cell)==target.goal and Motor.point(a).distance_to(site.stand)<0.01
			if not reached:
				if w.approach(a,target,"fly"):
					var queued:bool=Motor.queue_drink(w,a,site) if kind=="water" else Motor.queue_food(w,a,site)
					if not queued: a.space_rejected_goal=w.xy(target.goal); a.space_goal_retry=w.minute+30; w.SpatialMotion.release(a)
				return true
			a.direction=int(site.direction)
		elif not w.approach(a,target,"fly"): return true
		var r:Dictionary=w.resources[target.id]
		var amount:=mini(int(r.stock),5)
		if amount<=0: return false
		r.stock-=amount
		a.bird_carry={"kind":kind,"amount":amount,"child":child.uid,"resource":r.id}
		w.event("chick_food_collected",a.uid,{"resource":r.id,"kind":kind,"amount":amount,"child":child.uid})
		if w.spatial_motion_enabled: w.SpatialMotion.release(a)
		return true
	if pack.child!=child.uid: return false
	var tree:Dictionary=w.resources[child.bird_home]
	if a.attached!=tree.id:
		var slots:Array=w.available_cells(tree,false)
		slots.sort_custom(func(x,y):return w.distance(w.pos(a.cell),x)<w.distance(w.pos(a.cell),y))
		for p in slots:
			if p==w.player_obstacle: continue
			if w.spatial_motion_enabled and not w.SpatialMotion.landing_clear(w,a,p): continue
			if w.approach(a,{"id":tree.id,"goal":p},"fly"): w.attach(a,tree.id)
			return true
		return false
	if a.uid not in tree.occupants or child.uid not in tree.occupants: return false
	var amount:int=pack.amount
	if pack.kind=="prey":
		if pack.get("meat",false):
			var source:Dictionary=w.animals.get(pack.prey,{})
			var prior:int=source.get("meat",{}).get("eaten_g",0)
			if not w.Meat.release(w,pack,child): return false
			amount=int(source.meat.eaten_g)-prior
			if amount<=0: return false
		else: eat_prey(w,child,pack)
	elif pack.kind=="seed": eat_seed(w,child,amount)
	else:
		child.thirst=maxf(0,float(child.thirst)-Profiles.Size.satiation(child,amount,12.0,Profiles.get_profile(child)))
		w.totals.water_drunk+=amount
		w.Experience.nutrition(w,child,"water",float(amount)/Profiles.Size.demand(child,Profiles.get_profile(child)))
	child.bird_feeds=int(child.get("bird_feeds",0))+1
	a.erase("bird_carry"); a.activity="feed_chick"; a.target=tree.id
	child.activity=("eat_meat" if pack.get("meat",false) else "bite") if pack.kind=="prey" else "eat_seed" if pack.kind=="seed" else "drink"
	NutritionSize.pay_energy(a,maxf(0,float(a.energy)-0.8))
	w.event("feed_chick",a.uid,{"child":child.uid,"resource":tree.id,"kind":pack.kind,"amount":amount,"prey":pack.get("prey",""),"meat":pack.get("meat",false)})
	return true

static func tick(w,a:Dictionary)->bool:
	if dependent(a):
		a.activity="chick_beg" if a.hunger>=40 or a.thirst>=45 else "rest"; Vitals.restore_energy(a,0.7)
		return true
	if Life.fledge(w,a): return true
	# Evolution uses the native level threshold and actual safe body volume.
	var p:Dictionary=Profiles.get_profile(a)
	if p.has("evolution") and a.level>=p.evolution_level and Vitals.percent(a)>=70 and a.age>=1440 and a.courtship.is_empty() and a.leisure_id=="" and a.attached=="" and not w.SpatialMotion.airborne(a):
		if not w.spatial_motion_enabled or w.SpatialMotion.stage_clear(w,a,p.evolution,false):
			if w.evolve(a,p.evolution,int(a.level)): a.activity="emerge"; return true
	Life.relay_alarm(w,a)
	if Life.avoid(w,a): return true
	var child:=child_for(w,a); var nursery:=Life.nursery(w,a)
	if a.has("bird_carry") and feed_child(w,a,child): return true
	if Life.guard_turn(w,a,nursery) and Life.nursery_tick(w,a,nursery): return true
	if feed_child(w,a,child): return true
	if not a.has("bird_hunt") and w.Meat.forage(w,a): return true
	if hunt_tick(w,a): return true
	if Life.territory_tick(w,a): return true
	if Life.aerial_play(w,a): return true
	if Life.detail_tick(w,a): return true
	return false

static func conflict_authorized(w,a:Dictionary,b:Dictionary,kind:String)->bool:
	return Life.conflict_authorized(w,a,b,kind)
static func eat_prey(w,a:Dictionary,pack:Dictionary)->void:
	if pack.get("meat",false):
		w.Meat.release(w,pack,a)
		return
	var amount:int=pack.amount
	a.hunger=maxf(0.0,float(a.hunger)-Profiles.Size.food_satiation(a,amount,12.0,Profiles.get_profile(a)))
	a.activity="bite"
	w.totals.prey_food_eaten=int(w.totals.get("prey_food_eaten",0))+amount
	w.totals.prey_consumed=int(w.totals.get("prey_consumed",0))+1
	w.event("prey_consumed",a.uid,{"prey":pack.prey,"amount":amount})
	w.Experience.grant(w,a,int(pack.source_level),float(amount)*12.0,"nutrition:prey",true,{"prey":pack.prey,"amount":amount})

static func prey_count(w,predator:Dictionary={})->int:
	var count:=0
	for b in w.animals.values():
		if not b.has("containment") and b.alive and not b.is_egg and (Profiles.get_profile(b).get("prey_tag","")!="" if predator.is_empty() else Profiles.prey_for(predator,b)) and b.hp>0: count+=1
	return count

static func formal_hunts(w)->bool:
	return w.kanto_test_profile or w.formal_predation_enabled
static func hunt_reserve(w,a:Dictionary)->float:
	# The same contact floor is used by locomotion, recovery and admission.
	return 35.0 if w.expanded_formal_kanto else 35.0
static func prey_floor(w)->int:
	return 0 if formal_hunts(w) else 4
static func population_allows_hunt(w,a:Dictionary)->bool:
	# Formal predation has no artificial protection floor; actual candidate
	# admission already requires a live edible body. No global census here.
	return prey_floor(w)==0 or prey_count(w,a)>prey_floor(w)

# Critical hunger cannot itself prohibit a hungry animal from trying
# to acquire food. The existing movement/combat owner still pays every
# action; severe thirst, exhaustion and injury remain real limitations.
static func urgent_hunt(w,a:Dictionary)->bool:
	if not formal_hunts(w) or a.hunger<70.0 or a.thirst>=80.0:return false
	var rate:float=maxf(0.01,Profiles.Size.hunger_step(Profiles.get_profile(a)))
	return a.thirst<60.0 or not w.FoodSearch.water_first(w,a)
## The decision, pursuit and contact share the same physical admission.
## In the formal ecology the utility calculation owns opponent-specific
## injury risk; a second arbitrary health gate at contact is contradictory.
static func contact_ready(w,a:Dictionary)->bool:
	if w.expanded_formal_kanto:
		return a.alive and a.hp>0 and a.energy>=hunt_reserve(w,a) and a.thirst<80.0 and (a.thirst<70.0 or not w.FoodSearch.water_first(w,a))
	var urgent:=urgent_hunt(w,a)
	return a.energy>=35 and Vitals.percent(a)>=(50 if urgent else 70) and (urgent or (a.hunger<(95 if formal_hunts(w) else 75) and a.thirst<70))
static func hunt_ready(w,a:Dictionary)->bool:
	if not Climate.hunt_allowed(w,a):return false
	if a.has("bird_carry") or a.has("bird_avoid") or a.has("rt_air") or a.has("rt_space") or a.has("rt_walk") or not a.play_partner.is_empty(): return false
	var urgent:=urgent_hunt(w,a)
	var ordinary_water:bool=a.thirst<55 or (w.expanded_formal_kanto and a.thirst<70 and not w.FoodSearch.water_first(w,a))
	var ordinary:bool=a.hunger>=(30 if formal_hunts(w) else 36) and a.hunger<(95 if formal_hunts(w) else 65) and ordinary_water and a.energy>=60 and Vitals.percent(a)>=(70 if w.expanded_formal_kanto else 80)
	var desperate:bool=urgent and a.energy>=40 and Vitals.percent(a)>=lerpf(50.0,15.0,clampf((float(a.hunger)-70.0)/30.0,0.0,1.0))
	if w.expanded_formal_kanto:
		ordinary=a.hunger>=30.0 and contact_ready(w,a);desperate=false
	return w.continuous_space_enabled and w.realtime_combat_enabled and Profiles.hunts(a) and not dependent(a) and a.alive and a.hp>0 and (ordinary or desperate) and a.leisure_id=="" and a.courtship.is_empty() and w.duel_of(a.uid)=="" and w.minute>=int(a.get("bird_hunt_retry",0)) and not w.Tribes.on_duty(w,a.uid)

static func end_hunt(w,a:Dictionary,reason:String)->void:
	if not a.has("bird_hunt"): return
	w.event("hunt_ended",a.uid,{"prey":a.bird_hunt.prey,"reason":reason})
	w.journey_paths.erase(a.uid)
	a.erase("bird_hunt")
	var retry:int=30 if urgent_hunt(w,a) and reason!="fed" else 180
	if w.expanded_formal_kanto and a.hunger>=35 and a.energy>=35 and Vitals.percent(a)>=70:
		if reason in ["meat_left","fed","no_reachable_attack_stand","search_blocked","search_exhausted","search_failed"]:retry=15
		elif reason=="interrupted":retry=30
	if w.expanded_formal_kanto and a.hunger>=30:
		retry=5 if reason in ["fed","meat_left"] else 15 if a.hunger>=70 else 30
		if reason=="knockout":retry=30
	a.bird_hunt_retry=w.minute+retry
	a.erase("bird_survey")

static func learn_contact(w,a:Dictionary,b:Dictionary,session:String)->void:
	if not w.expanded_formal_kanto:return
	var damage_in:=0.0;var damage_out:=0.0
	for e in w.events:
		if e.kind!="hit" or e.data.get("session")!=session:continue
		var loss:float=maxf(0.0,float(e.data.get("hp_before",0))-float(e.data.get("hp_after",0)))
		if e.uid==a.uid and e.data.get("attacker")==b.uid:damage_in+=loss
		if e.uid==b.uid and e.data.get("attacker")==a.uid:damage_out+=loss
	learn_damage(w,a,b,damage_in,damage_out)
static func learn_damage(w,a:Dictionary,b:Dictionary,damage_in:float,damage_out:float)->void:
	if not w.expanded_formal_kanto:return
	if damage_in+damage_out<=0:return
	var rows:Dictionary=a.get("hunt_risk",{});var key:String=b.species_id
	var incoming:float=100.0*damage_in/maxi(1,Vitals.maximum(a));var outgoing:float=100.0*damage_out/maxi(1,Vitals.maximum(b))
	var ratio:float=clampf(incoming/maxf(5.0,outgoing),0.0,12.0)
	var old:Dictionary=rows.get(key,{"ratio":ratio,"samples":0,"last":w.minute})
	rows[key]={"ratio":lerpf(float(old.ratio),ratio,0.5),"samples":mini(8,int(old.samples)+1),"last":w.minute}
	if rows.size()>12:
		var ids:Array=rows.keys();ids.sort_custom(func(x,y):return rows[x].last<rows[y].last if rows[x].last!=rows[y].last else x<y);rows.erase(ids[0])
	a.hunt_risk=rows
	w.event("hunt_risk_learned",a.uid,{"species":key,"damage_in":damage_in,"damage_out":damage_out,"ratio":rows[key].ratio})

static func unsafe_contact(w,a:Dictionary,b:Dictionary)->bool:
	if not w.expanded_formal_kanto or a.hp<=0 or b.hp<=0:return false
	var own:=Vitals.percent(a);var rival:=Vitals.percent(b)
	return a.energy<18.0 or (own<25.0 and rival>own*1.5 and rival>15.0)

# Shared destination, independent hunters and finite prey reservations.
# No automatic hits, forced joining, or cross-region teleport.
static func raid_destination(w,a:Dictionary)->Dictionary:
	if not w.expanded_formal_kanto or a.species_id not in ["PIDGEOTTO","PIDGEOT","FEAROW"]: return {}
	var own:String=w.HomeRanges.family(w,a)
	var here:Vector2i=w.pos(a.cell)
	var tags:Array=Profiles.get_profile(a).get("hunt_tags",[])
	var prey_families:Dictionary={}
	for profile in Profiles.FAMILY.values():
		if profile.get("prey_tag","") in tags: prey_families[profile.get("tribe_family","")]=true
	# Voluntarily join a nearby same-family hunter's existing expedition.
	for mate in w.animals.values():
		if mate.uid==a.uid or w.HomeRanges.family(w,mate)!=own or not mate.alive or mate.hp<=0 or w.distance(here,w.pos(mate.cell))>12: continue
		var mission:Dictionary=mate.get("bird_survey",{})
		if mission.get("kind","")!="raid" or int(mission.until)<=w.minute: continue
		var center:Vector2i=w.pos(mission.center)
		if w.distance(here,center)<=72: return {"center":center,"leader":mate.uid}
	var best:Dictionary={}; var score:=99999
	for family_id in w.home_ranges:
		if family_id==own or not prey_families.has(family_id): continue
		var row:Dictionary=w.home_ranges[family_id]
		# Known family habitat, not a hidden individual position.
		var center:Vector2i=w.pos(row.center)
		var d:int=w.distance(here,center)
		if d<=int(row.radius) or d>72: continue
		if d<score: score=d; best={"center":center,"leader":""}
	return best
static func start_raid(w,a:Dictionary)->bool:
	var plan:=raid_destination(w,a)
	if plan.is_empty() or not Life.survey_start(w,a,plan.center,"raid"): return false
	w.event("bird_raid_departure",a.uid,{"center":w.xy(plan.center),"leader":plan.leader})
	return true

# The existing physical motor calls this at committed path edges.
# No extra biological tick, food, damage or invented target location.
static func chase_edge(w,a:Dictionary)->bool:
	var hunt:Dictionary=a.get("bird_hunt",{})
	if hunt.is_empty() or hunt.caught or w.duel_of(a.uid)!="" or w.Defense.active(a) or not a.alive or a.hp<=0 or a.energy<35 or a.thirst>=80 or a.has("rt_air") or a.has("rt_walk") or a.has("rt_space") or not w.animals.has(hunt.prey):return false
	var b:Dictionary=w.animals[hunt.prey]
	if not b.alive or b.hp<=0 or not Profiles.prey_for(a,b) or w.Defense.concealed(w,b) or b.attached!="" or b.has("underground") or w.duel_of(b.uid)!="" or not Life.seen(w,a,b,Life.hunt_radius(w,a) if w.expanded_formal_kanto else 320.0):return false
	hunt.last_seen=b.cell.duplicate()
	if w.Combat.start_hunt(w,a,b) or w.Combat.start_air(w,a,b,"hunt"):
		w.journey_paths.erase(a.uid)
		return true
	if Profiles.flies(a) or Profiles.aquatic_resident(a) or a.attached!="":return false
	var here:Vector2i=w.pos(a.cell)
	var target:Vector2i=w.pos(b.cell)
	var cache:Dictionary=w.journey_paths.get(a.uid,{})
	if cache.get("action","")=="chase" and cache.get("prey","")==b.uid and cache.get("source",[])==b.cell:
		if w.advance_route(a,cache,"chase"):
			a.target=b.uid
			return true
	w.journey_paths.erase(a.uid)
	var mask:Dictionary=w.ground_blockers(a.uid)
	mask.merge(w.SpatialMotion.ground_mask(w,a,true),true)
	var goals:Array=[]
	for d in w.DIRS:
		var q:Vector2i=target+d*w.Combat.spacing(a,b,d)
		if not w.walkable(q) or q==w.player_obstacle or (q!=here and mask.has(w.key(q))):continue
		if q==here:
			# At an exact legal stand while the target is still in motion.
			# Wait for the next real decision, rather than backing away.
			return true
		var path:Array=w.route(here,q,false,mask)
		if path.is_empty():continue
		goals.append({"goal":q,"path":path,"cost":path.size()})
	goals.sort_custom(func(x,y):return x.cost<y.cost if x.cost!=y.cost else w.key(x.goal)<w.key(y.goal))
	for row in goals:
		if Motor.queue_ground(w,a,row.path[0],"chase"):
			a.target=b.uid
			w.remember_route(a,row.path,{"resource":"","prey":b.uid,"source":b.cell.duplicate(),"goal":w.xy(row.goal),"action":"chase"})
			return true
	return false

# Search accessible observation points, not the unseen prey's current cell.
static func search_last_seen(w,a:Dictionary,hunt:Dictionary)->bool:
	var last:Vector2i=w.pos(hunt.last_seen)
	var here:Vector2i=w.pos(a.cell)
	var wet:bool=Profiles.aquatic_resident(a)
	var flying:bool=Profiles.flies(a)
	var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if not wet and not flying:blocked.merge(w.SpatialMotion.ground_mask(w,a,true),true)
	var paths:Dictionary={}
	if wet:paths=reach.water_routes(w,here,blocked,24,a)
	elif not flying:paths=reach.distances(w,here,24,blocked)
	var memory:Dictionary=a.get("forage_search",{})
	var choices:Array=[]
	for dx in range(-3,4):
		for dy in range(-3,4):
			var q:=last+Vector2i(dx,dy)
			if q==here or not w.inside(q) or w.distance(last,q)>3:continue
			if wet:
				if not paths.has(q):continue
			else:
				if not w.walkable(q) or not w.SpatialMotion.landing_clear(w,a,q):continue
				if not flying and not paths.has(q):continue
			if not w.Habitat.sight_clear(w,Vector3(q.x*32,q.y*32,0),Vector3(last.x*32,last.y*32,16)):continue
			if memory.get("history",[]).any(func(old):return w.pos(old)==q):continue
			var cost:float=w.distance(here,q)+w.distance(last,q)*0.5
			if memory.has("goal") and w.pos(memory.goal)==q:cost-=20
			choices.append({"goal":q,"cost":cost})
	choices.sort_custom(func(x,y):return x.cost<y.cost if x.cost!=y.cost else w.key(x.goal)<w.key(y.goal))
	for choice in choices.slice(0,6):
		if w.FoodSearch.navigate_to(w,a,choice.goal):return true
	return false

## Decision estimates, never a battle outcome. Only call on observed prey.
## Own real attributes, visible condition and species-typical opposition;
## no target IV/EV, hidden position, artificial protection or resource credit.
static func hunt_value(w,a:Dictionary,b:Dictionary,steps:float,recent_failure:bool=false)->Dictionary:
	var own:Dictionary=w.individual.stats(a)
	var base:Dictionary=w.individual.species(b).get("base_stats",{})
	if own.is_empty() or base.is_empty() or steps<0:return {}
	var demand:float=maxf(0.1,Profiles.Size.food_demand(a,Profiles.get_profile(a)))
	var food:float=float(w.Meat.yield_g(w,b))*float(w.Meat.density(b))/1000.0/demand
	# A hunter values what its stomach can actually accept, not unlimited meat.
	var gain:=minf(float(a.hunger),food)
	var level:float=maxf(1,float(b.level))
	var atk:float=maxf(float(own.ATTACK),float(own.SPECIAL_ATTACK))
	var defend:float=(float(own.DEFENSE)+float(own.SPECIAL_DEFENSE))*0.5
	var rival_atk:float=(2.0*maxf(float(base.ATTACK),float(base.SPECIAL_ATTACK))+16.0)*level/100.0+5.0
	var rival_def:float=(float(base.DEFENSE)+float(base.SPECIAL_DEFENSE)+16.0)*level/100.0+5.0
	var rival_speed:float=(2.0*float(base.SPEED)+16.0)*level/100.0+5.0
	var own_health:=maxf(0.05,Vitals.percent(a)/100.0)
	var rival_health:=maxf(0.05,Vitals.percent(b)/100.0)
	var own_power:=atk/maxf(1.0,rival_def)*own_health*(0.45+0.55*float(a.energy)/100.0)
	var rival_power:=rival_atk/maxf(1.0,defend)*rival_health*(0.35+0.65*float(b.energy)/100.0)
	var advantage:=own_power/maxf(0.01,rival_power)
	var mobility:=clampf(float(own.SPEED)/maxf(1.0,rival_speed),0.3,2.5)
	var success:=clampf(advantage/(advantage+0.65)*clampf(0.65+mobility*0.35,0.6,1.1),0.05,0.95)
	if recent_failure:success*=0.45
	var injury:=clampf(18.0*rival_power/maxf(0.15,own_power),2.0,85.0)
	var learned:Dictionary=a.get("hunt_risk",{}).get(b.species_id,{})
	if not learned.is_empty() and w.minute-int(learned.last)<=10080:
		var expected:float=float(learned.ratio)*Vitals.percent(b)
		injury=maxf(injury,minf(100.0,expected))
		success=minf(success,clampf(Vitals.percent(a)/maxf(1.0,expected+Vitals.percent(a)*0.2),0.05,0.95))
	var travel:float=steps*0.16*Profiles.Size.inertia(a,Profiles.get_profile(a))*w.movement_energy_factor()
	var energy:=travel+clampf(9.0+10.0/maxf(0.25,advantage),10.0,42.0)
	var urgency:=clampf((float(a.hunger)-45.0)/55.0,0.0,1.0)
	var spent:=energy*Profiles.Size.EXERTION_HUNGER
	# Near starvation, doing nothing also risks real HP loss. Compare the
	# pursuit against that alternative, not against a zero-risk idle state.
	var avoided_loss:float=urgency*minf(gain,12.0)*0.65
	var score:=success*(gain+avoided_loss)-spent-(1.0-success)*injury*(0.45-0.25*urgency)-steps*0.15
	var viable:=success>=lerpf(0.48,0.25,urgency) and energy+lerpf(18.0,8.0,urgency)<=float(a.energy) and float(a.energy)-travel>=hunt_reserve(w,a) and injury<=Vitals.percent(a)*lerpf(0.45,0.95,urgency) and score>0.0
	return {"score":score,"success":success,"gain":gain,"injury":injury,"energy":energy,"viable":viable,"steps":steps}

## One bounded reachability map per decision; share it across observed prey.
static func hunt_reach(w,a:Dictionary,limit:int=18)->Dictionary:
	var here:Vector2i=w.pos(a.cell)
	if w.expanded_formal_kanto:limit=maxi(limit,mini(32,ceili(Life.hunt_radius(w,a)/32.0)+6))
	var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
	if Profiles.flies(a):return {}
	var blocked:Dictionary=w.ground_blockers(a.uid)
	if Profiles.aquatic_resident(a):return reach.water_routes(w,here,blocked,limit,a)
	blocked.merge(w.SpatialMotion.ground_mask(w,a,true),true)
	return reach.distances(w,here,limit,blocked)

static func hunt_steps(w,a:Dictionary,b:Dictionary,paths:Dictionary,landing_context:Dictionary={})->float:
	var here:Vector2i=w.pos(a.cell);var target:Vector2i=w.pos(b.cell)
	var wet:=Profiles.aquatic_resident(a);var flying:=Profiles.flies(a)
	if wet and (not Profiles.aquatic_resident(b) or not w.Entities.liquid_at(w,target)):return -1.0
	var best:=INF
	var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
	for d in w.DIRS:
		var q:Vector2i=target+d*w.Combat.spacing(a,b,d)
		if q==w.player_obstacle:continue
		if flying and not wet:
			if w.walkable(q) and (q==here or w.SpatialMotion.landing_clear(w,a,q,landing_context)):best=minf(best,float(w.distance(here,q)))
		else:best=minf(best,reach.distance_at(paths,here,q))
	return -1.0 if is_inf(best) else best

# A shared expedition is an existing physical objective, not a global
# alliance between every animal of the same species.
static func raid_center(a:Dictionary)->Array:
	var hunt:Dictionary=a.get("bird_hunt",{})
	if hunt.has("raid_center"):return hunt.raid_center
	var survey:Dictionary=a.get("bird_survey",{})
	return survey.get("center",[]) if survey.get("kind")=="raid" else []
static func raid_mates(w,a:Dictionary,b:Dictionary)->bool:
	var center:=raid_center(a)
	for actor in [a,b]:
		var plan:Dictionary=actor.get("bird_survey",{})
		if not actor.has("bird_hunt") and int(plan.get("until",0))<=w.minute:return false
	return not center.is_empty() and center==raid_center(b) and a.uid!=b.uid and w.HomeRanges.family(w,a)==w.HomeRanges.family(w,b) and w.distance(w.pos(a.cell),w.pos(b.cell))<=12
static func shared_claim(w,a:Dictionary,b:Dictionary,holders:Array,engaged:bool=false)->bool:
	if not w.expanded_formal_kanto or holders.is_empty():return false
	var demand:float=Profiles.Size.food_demand(a,Profiles.get_profile(a))*minf(15.0,a.hunger)
	for mate in holders:
		if not raid_mates(w,a,mate) or not mate.alive or mate.hp<=0 or mate.get("bird_hunt",{}).get("caught",false) or (not engaged and (w.Defense.active(mate) or w.duel_of(mate.uid)!="")):return false
		demand+=Profiles.Size.food_demand(mate,Profiles.get_profile(mate))*minf(15.0,mate.hunger)
	return float(w.Meat.yield_g(w,b))*float(w.Meat.density(b))/1000.0>=demand
static func join_claim(w,a:Dictionary,b:Dictionary,center:Array)->void:
	if not a.has("bird_hunt"):
		a.bird_hunt={"prey":b.uid,"started":w.minute,"caught":false,"last_seen":b.cell.duplicate(),"raid_center":center.duplicate()}
		w.event("hunt_started",a.uid,{"prey":b.uid,"cooperative":true})
	a.erase("bird_survey")
static func claimants(w,prey:String,index:Dictionary={})->Array:
	var rows:Dictionary=w.hunt_claim_index() if index.is_empty() else index
	var out:Array=[]
	for uid in rows.get(prey,{}):
		var a:Dictionary=w.animals.get(uid,{})
		if a.get("bird_hunt",{}).get("prey","")==prey:out.append(a)
	return out
static func hunt_tick(w,a:Dictionary,allow_survey:bool=true)->bool:
	if not Profiles.hunts(a): return false
	var hunt:Dictionary=a.get("bird_hunt",{})
	if hunt.is_empty():
		if w.Meat.forage_egg(w,a):return true
		if not hunt_ready(w,a) or not population_allows_hunt(w,a):
			if not allow_survey or not Profiles.bird(a): return false
			if a.get("bird_survey",{}).get("kind","")=="raid" and a.alive and a.hp>0 and a.energy>=35 and (a.thirst<55 and a.hunger<95 or urgent_hunt(w,a)) and a.leisure_id=="" and a.courtship.is_empty() and w.duel_of(a.uid)=="" and not w.Defense.active(a) and not a.has("rt_air") and not a.has("rt_walk") and not a.has("rt_space") and prey_count(w,a)>prey_floor(w):
				if Life.survey(w,a): return true
			a.erase("bird_survey"); return false
		if not formal_hunts(w) and not a.has("bird_survey") and w.minute%60!=0: return false
		# Hunger and finite local prey govern hunting, not random scripted kills.
		var best:Dictionary={}; var distance:=INF;var best_value:Dictionary={};var paths:Dictionary={};var paths_ready:=false
		var landing_context:Dictionary={}
		var reserved:Dictionary={};var failed:Dictionary={}
		if formal_hunts(w):
			for e in w.events.slice(maxi(0,w.events.size()-96)):
				if e.kind=="hunt_ended" and e.uid==a.uid and e.data.get("reason") in ["no_reachable_attack_stand","no_water_approach","search_blocked","search_exhausted","search_failed","lost_or_needs","left_water","unprofitable"] and w.minute-e.minute<=180:failed[e.data.prey]=true
		reserved=w.hunt_claim_index()
		var observed:Array=Life.Perception.candidates(w,a,Life.hunt_radius(w,a)) if w.expanded_formal_kanto else w.animals.values()
		for b in observed:
			if not raid_center(a).is_empty() and w.Combat.request_pack_join(w,a,b):return true
			if not Profiles.prey_for(a,b) or not b.alive or b.is_egg or b.hp<=0 or b.attached!="" or w.duel_of(b.uid)!="" or w.Defense.concealed(w,b) or not Life.seen(w,a,b,Life.hunt_radius(w,a) if w.expanded_formal_kanto else 320.0 if formal_hunts(w) else 224.0 if w.SpatialMotion.airborne(a) else 192.0): continue
			if reserved.has(b.uid) and not shared_claim(w,a,b,claimants(w,b.uid,reserved)):continue
			if w.expanded_formal_kanto:
				# Real visible prey is a navigational clue even if the current
				# attack stand is beyond the bounded local path search.
				w.FoodSearch.remember(w,a,"prey",w.pos(b.cell))
				if not paths_ready:
					paths=hunt_reach(w,a)
					if Profiles.flies(a):landing_context=w.SpatialMotion.landing_search_context(w,a)
					paths_ready=true
				var value:=hunt_value(w,a,b,hunt_steps(w,a,b,paths,landing_context),failed.has(b.uid))
				if value.is_empty() or not value.viable:continue
				if best_value.is_empty() or value.score>best_value.score:
					best=b;best_value=value
				continue
			var d:=Motor.point3(w,a).distance_to(Motor.point3(w,b))
			# Only observed bodies are ranked: prefer manageable prey to a
			# long chase after a much stronger target.
			var benefit:float=float(w.Meat.yield_g(w,b))*w.Meat.density(b)/1000.0/maxf(0.1,Profiles.Size.food_demand(a,Profiles.get_profile(a)))
			var risk:float=maxf(0.0,float(b.level-a.level))*12.0+float(b.hp)*0.2
			var cost:float=(d+risk)/(1.0+minf(80.0,benefit)*0.025) if formal_hunts(w) else d+risk
			# Do not repeatedly choose prey which this same hunter recently
			# failed to reach. Local receipts are bounded and already saved.
			if failed.has(b.uid):cost+=100.0
			if cost<distance:best=b;distance=cost
		if best.is_empty():
			if not allow_survey:return false
			if not Profiles.bird(a):
				if not w.expanded_formal_kanto:a.bird_hunt_retry=w.minute+15
				return false
			if not a.has("bird_survey") and not start_raid(w,a): Life.survey_start(w,a,w.pos(a.cell),"survey")
			if Life.survey(w,a): return true
			a.bird_hunt_retry=w.minute+60
			return false
		if not w.Realtime.native_ready(a) and not remember_tackle(w,a): return false
		var expedition:=raid_center(a)
		a.erase("bird_survey")
		a.bird_hunt={"prey":best.uid,"started":w.minute,"caught":false,"last_seen":best.cell.duplicate()}
		if not expedition.is_empty():a.bird_hunt.raid_center=expedition.duplicate()
		hunt=a.bird_hunt
		w.event("hunt_started",a.uid,{"prey":best.uid,"estimate":best_value})
	if not w.animals.has(hunt.prey): end_hunt(w,a,"missing"); return false
	var b:Dictionary=w.animals[hunt.prey]
	if Profiles.aquatic_resident(a) and (not Profiles.aquatic_resident(b) or not w.Entities.liquid_at(w,w.pos(a.cell)) or not w.Entities.liquid_at(w,w.pos(b.cell))):
		end_hunt(w,a,"left_water"); return false
	if b.has("containment") or b.has("underground"):
		end_hunt(w,a,"left_world"); return false
	if w.minute-int(hunt.started)>(150 if formal_hunts(w) else 90) or (not contact_ready(w,a) if w.expanded_formal_kanto else a.energy<35 or a.thirst>=(80 if urgent_hunt(w,a) else 70) or (not formal_hunts(w) and a.hunger>=75)) or not b.alive:
		end_hunt(w,a,"lost_or_needs"); return false
	if hunt.caught:
		if b.hp!=0 or b.get("caught_by","")!=a.uid: end_hunt(w,a,"escaped"); return false
		var extent:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
		var delta:=Motor.point(a)-Motor.point(b)
		if w.Defense.grounded(a) and delta.length()<=maxf(extent.x,extent.y)+18.0:
			b.predation_consumed=true
			w.die(b,"predation",a.uid)
			var child:=child_for(w,a)
			if not child.is_empty() and child.hunger>=40 and a.hunger<55 and not a.has("bird_carry"):
				var pack:Dictionary=w.Meat.take(w,a,b,child)
				if not pack.is_empty():
					w.event("prey_carried",a.uid,{"prey":b.uid,"child":child.uid,"amount":pack.amount,"unit":"g"})
					end_hunt(w,a,"carried"); return true
			if w.Meat.eat_ground(w,a,b):
				if w.expanded_formal_kanto:w.FoodSearch.remember(w,a,"prey",w.pos(b.cell));w.FoodSearch.remember(w,a,"food",w.pos(b.cell))
				end_hunt(w,a,"fed"); return true
			end_hunt(w,a,"meat_left"); return true
	elif b.hp<=0 or not population_allows_hunt(w,a):
		end_hunt(w,a,"protected_population"); return false
	if not hunt.caught:
		var visible:=Life.seen(w,a,b,Life.hunt_radius(w,a) if w.expanded_formal_kanto else 320.0 if formal_hunts(w) else 224.0)
		if visible and w.Defense.concealed(w,b) and w.Defense.grounded(a) and w.distance(w.pos(a.cell),w.pos(b.cell))<=1:
			w.event("bird_refuge_found",a.uid,{"prey":b.uid,"refuge":b.defense.refuge})
			w.Defense.alert(w,b,a.uid,w.pos(a.cell),"predator")
			b.defense.phase="flee"; b.defense.refuge=""; b.activity="startle"
		if visible and not w.Defense.concealed(w,b) and b.attached=="":
			hunt.last_seen=b.cell.duplicate(); hunt.erase("search_until"); hunt.erase("probed"); a.erase("bird_survey")
			# Sunk travel is not a reason to keep chasing. Re-evaluate only
			# visible prey at a bounded biological cadence, before contact.
			if w.expanded_formal_kanto and w.minute-int(hunt.started)>=15 and w.minute%15==0 and w.duel_of(a.uid)=="":
				var estimate:=hunt_value(w,a,b,hunt_steps(w,a,b,hunt_reach(w,a)))
				if estimate.is_empty() or not estimate.viable:
					end_hunt(w,a,"unprofitable");return false
		else:
			if not hunt.has("last_seen"): end_hunt(w,a,"lost"); return false
			if not hunt.has("search_until"): hunt.search_until=w.minute+35
			if w.minute>=int(hunt.search_until): end_hunt(w,a,"search_failed"); return false
			if w.expanded_formal_kanto:
				if search_last_seen(w,a,hunt):return true
				end_hunt(w,a,"search_exhausted");return false
			if not Profiles.bird(a):
				var remembered:Vector2i=w.pos(hunt.last_seen)
				var reached:bool=w.approach(a,{"id":"","goal":remembered},"fly" if Profiles.flies(a) else "crawl")
				if reached:end_hunt(w,a,"search_exhausted");return false
				if a.has("rt_walk") or a.has("rt_space"):return true
				end_hunt(w,a,"search_blocked");return false
			var last:Vector2i=w.pos(hunt.last_seen)
			if not hunt.get("probed",false):
				for d in w.DIRS:
					var q:=last+Vector2i(d)
					if not w.SpatialMotion.landing_clear(w,a,q): continue
					if w.approach(a,{"id":"","goal":q},"fly") and w.Defense.grounded(a):
						hunt.probed=true
						w.event("bird_refuge_searched",a.uid,{"cell":a.cell.duplicate(),"last_seen":hunt.last_seen})
					return true
				hunt.probed=true
			if not a.has("bird_survey"): Life.survey_start(w,a,last,"search")
			if Life.survey(w,a): return true
			end_hunt(w,a,"search_exhausted"); return false
	if not hunt.caught and w.Combat.request_pack_join(w,a,b):return true
	if w.distance(w.pos(a.cell),w.pos(b.cell))<=4 and b.hp>0 and w.Defense.senses_enemy(w,b,a):
		w.Defense.alert(w,b,a.uid,w.pos(a.cell),"predator")
	if not hunt.caught and w.Combat.start_hunt(w,a,b): return true
	if not hunt.caught and w.Combat.start_air(w,a,b,"hunt"): return true
	if formal_hunts(w) and not hunt.caught and not Profiles.flies(a) and not Profiles.aquatic_resident(a):
		if chase_edge(w,a):return true
		end_hunt(w,a,"no_reachable_attack_stand");return false
	if Profiles.aquatic_resident(a):
		# Swim one swept, legal cell at a time. The existing contact duel pays
		# every hit; arrival here never awards food or damage.
		var here:Vector2i=w.pos(a.cell)
		var target:Vector2i=w.pos(b.cell)
		var aquatic_goal:=Vector2i(-1,-1)
		var aquatic_score:=99999
		var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
		var routes:Dictionary=reach.water_routes(w,here,w.ground_blockers(a.uid),24,a)
		var path:Array=[]
		for d in w.DIRS:
			var candidate:Vector2i=target+d*w.Combat.spacing(a,b,d)
			if not routes.has(candidate): continue
			var candidate_path:Array=reach.path_from(routes,here,candidate)
			var cost:int=candidate_path.size()
			if cost<aquatic_score:
				aquatic_score=cost; aquatic_goal=candidate;path=candidate_path
		if aquatic_goal.x<0:
			end_hunt(w,a,"no_water_approach"); return false
		if here==aquatic_goal:
			# A moving target may finish its edge at the next decision. A
			# stationary rejected contact must not pin the hunter indefinitely.
			if b.has("rt_walk") or b.has("rt_space"):return true
			end_hunt(w,a,"no_water_approach");return false
		if not path.is_empty() and Motor.queue_ground(w,a,path[0],"swim"): return true
		end_hunt(w,a,"no_water_approach");return false
	# Land at a legal adjacent attack position. Never teleport the prey or
	# credit a hit while flying above it.
	var goals:Array=[]
	for d in w.DIRS:
		var p:Vector2i=w.pos(b.cell)+d*w.Combat.spacing(a,b,d)
		if w.walkable(p) and p!=w.player_obstacle and w.SpatialMotion.landing_clear(w,a,p):goals.append(p)
	goals.sort_custom(func(x,y):return w.distance(w.pos(a.cell),x)<w.distance(w.pos(a.cell),y))
	for goal in goals:
		var before:=Motor.point3(w,a)
		var reached:bool=w.approach(a,{"id":b.uid if formal_hunts(w) and not hunt.caught else "","goal":goal,"keep_air":not hunt.caught and Profiles.flies(a)},"fly" if Profiles.flies(a) else "crawl")
		if a.has("rt_walk") or a.has("rt_space") or Motor.point3(w,a).distance_to(before)>0.001:return true
		if reached and not hunt.caught and (w.Combat.start_hunt(w,a,b) or w.Combat.start_air(w,a,b,"hunt")):return true
	end_hunt(w,a,"no_reachable_attack_stand");return false

static func valid(w,a:Dictionary,actors:Dictionary,rs:Dictionary,now:int=-1,departed:Dictionary={})->bool:
	if not Life.valid(w,a,actors,rs,now): return false
	if a.has("bird_fruit_credit") and (not Profiles.bird(a) or not Vitals.bounded(a.bird_fruit_credit,0,20)):return false
	if a.has("hunt_risk"):
		if not a.hunt_risk is Dictionary or a.hunt_risk.size()>12:return false
		for species in a.hunt_risk:
			var r:Variant=a.hunt_risk[species]
			if not Profiles.supports_species(species) or not r is Dictionary or r.size()!=3 or not Vitals.bounded(r.get("ratio"),0,12) or not w.Combat.integral(r.get("samples")) or r.samples<1 or r.samples>8 or not Life.stamp(w,r.get("last"),now):return false
	for field in ["seed_eaten","bird_feeds","bird_growth_origin"]:
		# Keep historical seed receipts of species that were migrated to
		# mineral nutrition. Their present diet is no longer seed.
		if a.has(field) and ((not Profiles.bird(a) and not (field=="seed_eaten" and (Profiles.get_profile(a).get("diet")=="seed" or (Profiles.capability(a,"legacy_seed_diet") or Profiles.capability(a,"edible_seed"))))) or not w.Combat.integral(a[field]) or a[field]<0): return false
	if a.has("bird_home"):
		if not Profiles.bird(a) or a.is_egg or not a.bird_home is String or not rs.has(a.bird_home) or rs[a.bird_home].kind!="tree" or a.parents.size()!=2: return false
	if a.has("bird_carry"):
		var c:Variant=a.bird_carry
		if not Profiles.bird(a) or not a.alive or not c is Dictionary or c.get("kind") not in ["seed","water","prey"] or not w.Combat.integral(c.get("amount")) or c.amount<1 or not actors.has(c.get("child")) or a.uid not in actors[c.child].get("parents",[]): return false
		if c.kind=="prey":
			if not actors.has(c.get("prey")) or not w.Combat.integral(c.get("source_level")) or c.source_level<1 or c.source_level>100: return false
			var prey:Dictionary=actors[c.prey]
			if c.get("meat",false):
				if prey.alive or not prey.has("meat") or c.get("holder")!=a.uid or c.source_level!=prey.level: return false
			elif prey.alive or not prey.get("predation_consumed",false) or prey.get("caught_by","")!=a.uid or not Profiles.prey_for(a,prey) or c.source_level!=prey.level or c.amount!=maxi(1,roundi(Profiles.Size.mass_kg(w,prey)*2.0)): return false
		elif c.amount>5 or not rs.has(c.get("resource")) or rs[c.resource].kind!=c.kind: return false
	if a.has("bird_hunt"):
		var h:Variant=a.bird_hunt
		if not Profiles.hunts(a) or not a.alive or not h is Dictionary or not actors.has(h.get("prey")) or not Profiles.prey_for(a,actors[h.prey]) or not w.Combat.integral(h.get("started")) or h.started<0 or not h.get("caught") is bool: return false
		if h.has("last_seen") and not Life.cell(w,h.last_seen): return false
		if h.has("raid_center") and (not Life.cell(w,h.raid_center) or not Profiles.bird(a)):return false
		if h.has("search_until") and not Life.stamp(w,h.search_until,now+35 if now>=0 else -1): return false
		if h.has("probed") and not h.probed is bool: return false
	if a.has("caught_by"):
		if a.hp!=0:return false
		var hunter:Dictionary=actors.get(a.caught_by,{})
		# A consumed carcass is a historical witness, not a live hunt
		# reservation. Its killer may legally leave the region. The
		# regional projection validates archive ownership and departure
		# receipts separately; never use an archive for a live pursuit.
		if hunter.is_empty() and not a.alive and a.get("predation_consumed",false):
			var row:Variant=departed.get(a.caught_by,{})
			if row is Dictionary and row.get("actor") is Dictionary and row.actor.get("uid")==a.caught_by:hunter=row.actor
		if hunter.is_empty() or not Profiles.prey_for(hunter,a):return false
	if a.has("predation_consumed") and (a.predation_consumed!=true or a.alive or not a.has("caught_by")): return false
	return true
static func valid_food_ledger(w,actors:Dictionary,totals:Dictionary)->bool:
	var mass:Variant=totals.get("prey_mass_food",0)
	var eaten:Variant=totals.get("prey_food_eaten",mass)
	var lost:Variant=totals.get("bird_prey_lost",0)
	for v in [mass,eaten,lost]:
		if not w.Combat.integral(v) or v<0: return false
	var carried:=0; var seen:Dictionary={}
	for a in actors.values():
		var pack:Dictionary=a.get("bird_carry",{})
		if pack.get("kind")=="prey" and not pack.get("meat",false):
			if seen.has(pack.prey): return false
			seen[pack.prey]=true; carried+=int(pack.amount)
	return int(mass)==int(eaten)+int(lost)+carried
