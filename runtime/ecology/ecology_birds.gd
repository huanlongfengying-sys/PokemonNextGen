extends RefCounted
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
	# Native level-one move, remembered by the canonical move owner. One
	# slot is reserved for the currently implemented real-time attack.
	for m in a.moves:
		if m.id=="TACKLE": return true
	if not w.individual.species(a).moves.any(func(x):return x[0]<=a.level and x[1]=="TACKLE"): return false
	var p=w.individual.unit(a)
	if not p.learn_move("TACKLE",-1 if a.moves.size()<4 else 0): return false
	return true

static func eat_seed(w,a:Dictionary,amount:int)->void:
	a.seed_eaten=int(a.get("seed_eaten",0))+amount
	w.totals.seed_eaten=int(w.totals.get("seed_eaten",0))+amount
	a.hunger=maxf(0,float(a.hunger)-Profiles.Size.satiation(a,amount,8.0,Profiles.get_profile(a)))
	a.activity="eat_seed"
	w.Experience.nutrition(w,a,"seed",float(amount)/Profiles.Size.demand(a,Profiles.get_profile(a)))
	if Profiles.bird(a) and not dependent(a): remember_tackle(w,a)

static func hatched(w,a:Dictionary)->void:
	if a.attached!="": a.bird_home=a.attached
	a.bird_feeds=0
	a.bird_growth_origin=1
	a.seed_eaten=0
	w.event("chick_hatched",a.uid,{"tree":a.attached,"parents":a.parents.duplicate()})

static func dependent(a:Dictionary)->bool:
	return Profiles.bird(a) and not a.is_egg and a.alive and a.get("bird_home","")!="" and a.attached==a.bird_home and (int(a.stage_age)<CHICK_MINUTES or int(a.get("bird_feeds",0))<2 and int(a.stage_age)<CHICK_MINUTES*2)

static func nursery_occupied(w,r:Dictionary)->bool:
	for uid in r.occupants:
		if w.animals.has(uid) and dependent(w.animals[uid]): return true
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
	a.energy=maxf(0,float(a.energy)-0.8)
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
	a.hunger=maxf(0.0,float(a.hunger)-Profiles.Size.satiation(a,amount,12.0,Profiles.get_profile(a)))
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
static func prey_floor(w)->int:
	return 0 if formal_hunts(w) else 4

# Critical hunger cannot itself prohibit a hungry animal from trying
# to acquire food. The existing movement/combat owner still pays every
# action; severe thirst, exhaustion and injury remain real limitations.
static func urgent_hunt(w,a:Dictionary)->bool:
	if not formal_hunts(w) or a.hunger<70.0 or a.thirst>=80.0:return false
	var rate:float=maxf(0.01,float(Profiles.get_profile(a).hunger_rate))
	return a.thirst<60.0 or (95.0-float(a.hunger))/rate<(95.0-float(a.thirst))/0.22
static func hunt_ready(w,a:Dictionary)->bool:
	if a.has("bird_carry") or a.has("bird_avoid") or a.has("rt_air") or a.has("rt_space") or a.has("rt_walk") or not a.play_partner.is_empty(): return false
	var urgent:=urgent_hunt(w,a)
	var ordinary:bool=a.hunger>=36 and a.hunger<(95 if formal_hunts(w) else 65) and a.thirst<55 and a.energy>=60 and Vitals.percent(a)>=80
	var desperate:bool=urgent and a.energy>=40 and Vitals.percent(a)>=50
	return w.continuous_space_enabled and w.realtime_combat_enabled and Profiles.hunts(a) and not dependent(a) and a.alive and a.hp>0 and (ordinary or desperate) and a.leisure_id=="" and a.courtship.is_empty() and w.duel_of(a.uid)=="" and w.minute>=int(a.get("bird_hunt_retry",0)) and not w.Tribes.on_duty(w,a.uid)

static func end_hunt(w,a:Dictionary,reason:String)->void:
	if not a.has("bird_hunt"): return
	w.event("hunt_ended",a.uid,{"prey":a.bird_hunt.prey,"reason":reason})
	a.erase("bird_hunt"); a.bird_hunt_retry=w.minute+(60 if urgent_hunt(w,a) and reason!="fed" else 180)
	a.erase("bird_survey")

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

static func hunt_tick(w,a:Dictionary)->bool:
	if not Profiles.hunts(a): return false
	var hunt:Dictionary=a.get("bird_hunt",{})
	if hunt.is_empty():
		if not hunt_ready(w,a) or prey_count(w,a)<=prey_floor(w):
			if not Profiles.bird(a): return false
			if a.get("bird_survey",{}).get("kind","")=="raid" and a.alive and a.hp>0 and a.energy>=35 and (a.thirst<55 and a.hunger<95 or urgent_hunt(w,a)) and a.leisure_id=="" and a.courtship.is_empty() and w.duel_of(a.uid)=="" and not w.Defense.active(a) and not a.has("rt_air") and not a.has("rt_walk") and not a.has("rt_space") and prey_count(w,a)>prey_floor(w):
				if Life.survey(w,a): return true
			a.erase("bird_survey"); return false
		if not formal_hunts(w) and not a.has("bird_survey") and w.minute%60!=0: return false
		# Hunger and finite local prey govern hunting, not random scripted kills.
		var best:Dictionary={}; var distance:=INF
		var reserved:Dictionary={}
		for hunter in w.animals.values():
			var claim:Dictionary=hunter.get("bird_hunt",{})
			if claim.has("prey"): reserved[claim.prey]=true
		for b in w.animals.values():
			if not Profiles.prey_for(a,b) or not b.alive or b.is_egg or b.hp<=0 or b.attached!="" or w.duel_of(b.uid)!="" or w.Defense.concealed(w,b) or not Life.seen(w,a,b,224.0 if w.SpatialMotion.airborne(a) else 192.0): continue
			if reserved.has(b.uid): continue
			var d:=Motor.point3(w,a).distance_to(Motor.point3(w,b))
			if d<distance: best=b; distance=d
		if best.is_empty():
			if not Profiles.bird(a):
				a.bird_hunt_retry=w.minute+60
				return false
			if not a.has("bird_survey") and not start_raid(w,a): Life.survey_start(w,a,w.pos(a.cell),"survey")
			if Life.survey(w,a): return true
			a.bird_hunt_retry=w.minute+60
			return false
		if not w.Realtime.native_ready(a) and not remember_tackle(w,a): return false
		a.erase("bird_survey")
		a.bird_hunt={"prey":best.uid,"started":w.minute,"caught":false,"last_seen":best.cell.duplicate()}
		hunt=a.bird_hunt
		w.event("hunt_started",a.uid,{"prey":best.uid})
	if not w.animals.has(hunt.prey): end_hunt(w,a,"missing"); return false
	var b:Dictionary=w.animals[hunt.prey]
	if Profiles.aquatic_resident(a) and (not Profiles.aquatic_resident(b) or not w.Entities.liquid_at(w,w.pos(a.cell)) or not w.Entities.liquid_at(w,w.pos(b.cell))):
		end_hunt(w,a,"left_water"); return false
	if b.has("containment") or b.has("underground"):
		end_hunt(w,a,"left_world"); return false
	if w.minute-int(hunt.started)>90 or a.energy<35 or a.thirst>=(80 if urgent_hunt(w,a) else 70) or (not formal_hunts(w) and a.hunger>=75) or not b.alive:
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
				end_hunt(w,a,"fed"); return true
			end_hunt(w,a,"meat_left"); return true
	elif b.hp<=0 or prey_count(w,a)<=prey_floor(w):
		end_hunt(w,a,"protected_population"); return false
	if not hunt.caught:
		var visible:=Life.seen(w,a,b,224.0)
		if visible and w.Defense.concealed(w,b) and w.Defense.grounded(a) and w.distance(w.pos(a.cell),w.pos(b.cell))<=1:
			w.event("bird_refuge_found",a.uid,{"prey":b.uid,"refuge":b.defense.refuge})
			w.Defense.alert(w,b,a.uid,w.pos(a.cell),"predator")
			b.defense.phase="flee"; b.defense.refuge=""; b.activity="startle"
		if visible and not w.Defense.concealed(w,b) and b.attached=="":
			hunt.last_seen=b.cell.duplicate(); hunt.erase("search_until"); hunt.erase("probed"); a.erase("bird_survey")
		else:
			if not hunt.has("last_seen"): end_hunt(w,a,"lost"); return false
			if not hunt.has("search_until"): hunt.search_until=w.minute+35
			if w.minute>=int(hunt.search_until): end_hunt(w,a,"search_failed"); return false
			if not Profiles.bird(a):
				var remembered:Vector2i=w.pos(hunt.last_seen)
				w.approach(a,{"id":"","goal":remembered},"crawl")
				return true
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
	if w.distance(w.pos(a.cell),w.pos(b.cell))<=4 and b.hp>0:
		w.Defense.alert(w,b,a.uid,w.pos(a.cell),"predator")
	if not hunt.caught and w.Combat.start_hunt(w,a,b): return true
	if not hunt.caught and w.Combat.start_air(w,a,b,"hunt"): return true
	if Profiles.aquatic_resident(a):
		# Swim one swept, legal cell at a time. The existing contact duel pays
		# every hit; arrival here never awards food or damage.
		var here:Vector2i=w.pos(a.cell)
		var target:Vector2i=w.pos(b.cell)
		var aquatic_goal:=Vector2i(-1,-1)
		var aquatic_score:=99999
		for d in w.DIRS:
			var candidate:Vector2i=target+d*w.Combat.spacing(a,b,d)
			if not w.Entities.liquid_at(w,candidate): continue
			var cost:int=w.distance(here,candidate)
			if cost<aquatic_score:
				aquatic_score=cost; aquatic_goal=candidate
		if aquatic_goal.x<0:
			end_hunt(w,a,"no_water_approach"); return false
		if here==aquatic_goal: return true
		var reach=preload("res://runtime/ecology/ecology_local_reach.gd")
		var path:Array=reach.path_from(reach.water_routes(w,here,w.ground_blockers(a.uid),64),here,aquatic_goal)
		if not path.is_empty() and Motor.queue_ground(w,a,path[0],"swim"): return true
		return false
	# Land at a legal adjacent attack position. Never teleport the prey or
	# credit a hit while flying above it.
	var goal:=Vector2i(-1,-1); var score:=999
	for d in w.DIRS:
		var p:Vector2i=w.pos(b.cell)+d*w.Combat.spacing(a,b,d)
		if not w.walkable(p) or p==w.player_obstacle or not w.SpatialMotion.landing_clear(w,a,p): continue
		var cost:int=w.distance(w.pos(a.cell),p)
		if cost<score: score=cost; goal=p
	if goal.x<0: end_hunt(w,a,"no_landing"); return false
	w.approach(a,{"id":"","goal":goal,"keep_air":not hunt.caught},"fly" if Profiles.flies(a) else "crawl")
	return true

static func valid(w,a:Dictionary,actors:Dictionary,rs:Dictionary,now:int=-1)->bool:
	if not Life.valid(w,a,actors,rs,now): return false
	for field in ["seed_eaten","bird_feeds","bird_growth_origin"]:
		if a.has(field) and ((not Profiles.bird(a) and not (field=="seed_eaten" and Profiles.get_profile(a).get("diet")=="seed")) or not w.Combat.integral(a[field]) or a[field]<0): return false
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
		if h.has("search_until") and not Life.stamp(w,h.search_until,now+35 if now>=0 else -1): return false
		if h.has("probed") and not h.probed is bool: return false
	if a.has("caught_by") and (a.hp!=0 or not actors.has(a.caught_by) or not Profiles.prey_for(actors[a.caught_by],a)): return false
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
