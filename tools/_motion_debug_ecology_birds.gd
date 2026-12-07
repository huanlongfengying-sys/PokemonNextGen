extends RefCounted
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Shared bird life policy. State is stored on the original individual/tree.
## No secondary population, HP, economy, or clock.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Life=preload("res://tools/_motion_debug_ecology_bird_life.gd")
const CHICK_MINUTES:=720
const SEED_CAPACITY:=30
static func install(w)->bool:
	if w.totals.get("bird_family_installed",false): return true
	var ids:Array=w.resources.keys(); ids.sort()
	var sites:Array=[]
	for id in ids:
		var r:Dictionary=w.resources[id]
		if r.kind!="flower": continue
		for d in [Vector2i(1,2),Vector2i(-1,2),Vector2i(2,-1),Vector2i(-2,-1)]:
			var p:Vector2i=w.pos(r.cell)+d
			if w.walkable(p) and w.resource_at(p)=="":
				var key:String="seed:"+str(id).get_slice(":",1)
				w.add_resource(key,"seed",p,SEED_CAPACITY)
				sites.append(p); break
	if sites.size()<6: return false
	w._rebuild_geometry()
	var i:=0
	for species in ["PIDGEY","PIDGEY","PIDGEOTTO","PIDGEOTTO","PIDGEOT","PIDGEOT"]:
		var uid:String=w.spawn(species,sites[(i*7)%sites.size()],"FEMALE" if i%2==0 else "MALE",false,[],true)
		if uid=="": return false
		remember_tackle(w,w.animals[uid])
		w.event("bird_founder",uid,{"species":species})
		i+=1
	w.totals.bird_family_installed=true
	w.totals.seed_initial=sites.size()*SEED_CAPACITY
	return true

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
	if not dependent(a): remember_tackle(w,a)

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
			if site.is_empty(): return false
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
	if pack.kind=="prey": eat_prey(w,child,pack)
	elif pack.kind=="seed": eat_seed(w,child,amount)
	else:
		child.thirst=maxf(0,float(child.thirst)-Profiles.Size.satiation(child,amount,12.0,Profiles.get_profile(child)))
		w.totals.water_drunk+=amount
		w.Experience.nutrition(w,child,"water",float(amount)/Profiles.Size.demand(child,Profiles.get_profile(child)))
	child.bird_feeds=int(child.get("bird_feeds",0))+1
	a.erase("bird_carry"); a.activity="feed_chick"; a.target=tree.id
	child.activity="bite" if pack.kind=="prey" else "eat_seed" if pack.kind=="seed" else "drink"
	a.energy=maxf(0,float(a.energy)-0.8)
	w.event("feed_chick",a.uid,{"child":child.uid,"resource":tree.id,"kind":pack.kind,"amount":amount,"prey":pack.get("prey","")})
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
	if hunt_tick(w,a): return true
	if Life.territory_tick(w,a): return true
	if Life.aerial_play(w,a): return true
	if Life.detail_tick(w,a): return true
	return false

static func conflict_authorized(w,a:Dictionary,b:Dictionary,kind:String)->bool:
	return Life.conflict_authorized(w,a,b,kind)
static func eat_prey(w,a:Dictionary,pack:Dictionary)->void:
	var amount:int=pack.amount
	a.hunger=maxf(0.0,float(a.hunger)-Profiles.Size.satiation(a,amount,12.0,Profiles.get_profile(a)))
	a.activity="bite"
	w.totals.prey_food_eaten=int(w.totals.get("prey_food_eaten",0))+amount
	w.totals.prey_consumed=int(w.totals.get("prey_consumed",0))+1
	w.event("prey_consumed",a.uid,{"prey":pack.prey,"amount":amount})
	w.Experience.grant(w,a,int(pack.source_level),float(amount)*12.0,"nutrition:prey",true,{"prey":pack.prey,"amount":amount})

static func prey_count(w)->int:
	var count:=0
	for b in w.animals.values():
		if b.alive and not b.is_egg and b.species_id=="CATERPIE" and b.hp>0: count+=1
	return count

static func hunt_ready(w,a:Dictionary)->bool:
	if a.has("bird_carry") or a.has("bird_avoid") or a.has("rt_air") or a.has("rt_space") or a.has("rt_walk") or not a.play_partner.is_empty(): return false
	return w.continuous_space_enabled and w.realtime_combat_enabled and Profiles.bird(a) and not dependent(a) and a.alive and a.hp>0 and a.hunger>=36 and a.hunger<65 and a.thirst<55 and a.energy>=60 and Vitals.percent(a)>=80 and a.leisure_id=="" and a.courtship.is_empty() and w.duel_of(a.uid)=="" and w.minute>=int(a.get("bird_hunt_retry",0)) and not w.Tribes.on_duty(w,a.uid)

static func end_hunt(w,a:Dictionary,reason:String)->void:
	if not a.has("bird_hunt"): return
	w.event("hunt_ended",a.uid,{"prey":a.bird_hunt.prey,"reason":reason})
	a.erase("bird_hunt"); a.bird_hunt_retry=w.minute+180
	a.erase("bird_survey")

static func hunt_tick(w,a:Dictionary)->bool:
	if a.species_id not in ["PIDGEOTTO","PIDGEOT"]: return false
	var hunt:Dictionary=a.get("bird_hunt",{})
	if hunt.is_empty():
		if not hunt_ready(w,a) or prey_count(w)<=4:
			a.erase("bird_survey"); return false
		if not a.has("bird_survey") and w.minute%60!=0: return false
		# Hunger and finite local prey govern hunting, not random scripted kills.
		var best:Dictionary={}; var distance:=INF
		for b in w.animals.values():
			if b.species_id!="CATERPIE" or not b.alive or b.is_egg or b.hp<=0 or b.attached!="" or w.duel_of(b.uid)!="" or w.Defense.concealed(w,b) or not Life.seen(w,a,b,224.0 if w.SpatialMotion.airborne(a) else 192.0): continue
			if w.animals.values().any(func(x):return x.get("bird_hunt",{}).get("prey","")==b.uid): continue
			var d:=Motor.point3(w,a).distance_to(Motor.point3(w,b))
			if d<distance: best=b; distance=d
		if best.is_empty():
			if not a.has("bird_survey"): Life.survey_start(w,a,w.pos(a.cell),"survey")
			if Life.survey(w,a): return true
			a.bird_hunt_retry=w.minute+60
			return false
		if not remember_tackle(w,a): return false
		a.erase("bird_survey")
		a.bird_hunt={"prey":best.uid,"started":w.minute,"caught":false,"last_seen":best.cell.duplicate()}
		hunt=a.bird_hunt
		w.event("hunt_started",a.uid,{"prey":best.uid})
	if not w.animals.has(hunt.prey): end_hunt(w,a,"missing"); return false
	var b:Dictionary=w.animals[hunt.prey]
	if w.minute-int(hunt.started)>90 or a.energy<35 or a.thirst>=70 or a.hunger>=75 or not b.alive:
		end_hunt(w,a,"lost_or_needs"); return false
	if hunt.caught:
		if b.hp!=0 or b.get("caught_by","")!=a.uid: end_hunt(w,a,"escaped"); return false
		var extent:Vector3=w.SpatialMotion.volume(a)+w.SpatialMotion.volume(b)
		var delta:=Motor.point(a)-Motor.point(b)
		if w.Defense.grounded(a) and delta.length()<=maxf(extent.x,extent.y)+18.0:
			var amount:=maxi(1,roundi(Profiles.Size.mass_kg(w,b)*2.0))
			if not w.totals.has("prey_food_eaten"): w.totals.prey_food_eaten=int(w.totals.get("prey_mass_food",0))
			b.predation_consumed=true
			w.die(b)
			w.totals.prey_mass_food=int(w.totals.get("prey_mass_food",0))+amount
			var pack:Dictionary={"kind":"prey","prey":b.uid,"amount":amount,"source_level":int(b.level)}
			var child:=child_for(w,a)
			if not child.is_empty() and child.hunger>=40 and a.hunger<55 and not a.has("bird_carry") and Profiles.Size.carry_capacity(w,a)>=Profiles.Size.mass_kg(w,b):
				pack.child=child.uid; a.bird_carry=pack
				w.event("prey_carried",a.uid,{"prey":b.uid,"child":child.uid,"amount":amount})
				end_hunt(w,a,"carried"); return true
			eat_prey(w,a,pack); end_hunt(w,a,"fed"); return true
	elif b.hp<=0 or prey_count(w)<=4:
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
	# Land at a legal adjacent attack position. Never teleport the prey or
	# credit a hit while flying above it.
	var goal:=Vector2i(-1,-1); var score:=999
	for d in w.DIRS:
		var p:Vector2i=w.pos(b.cell)+d*w.Combat.spacing(a,b,d)
		if not w.walkable(p) or p==w.player_obstacle or not w.SpatialMotion.landing_clear(w,a,p): continue
		var cost:int=w.distance(w.pos(a.cell),p)
		if cost<score: score=cost; goal=p
	if goal.x<0: end_hunt(w,a,"no_landing"); return false
	w.approach(a,{"id":"","goal":goal,"keep_air":not hunt.caught},"fly")
	return true

static func valid(w,a:Dictionary,actors:Dictionary,rs:Dictionary,now:int=-1)->bool:
	if not Life.valid(w,a,actors,rs,now): print("REJECT ecology_birds.gd:293 ",a.uid," ",JSON.stringify(a)); return false
	for field in ["seed_eaten","bird_feeds","bird_growth_origin"]:
		if a.has(field) and (not Profiles.bird(a) or not w.Combat.integral(a[field]) or a[field]<0): print("REJECT ecology_birds.gd:295 ",a.uid," ",JSON.stringify(a)); return false
	if a.has("bird_home"):
		if not Profiles.bird(a) or a.is_egg or not a.bird_home is String or not rs.has(a.bird_home) or rs[a.bird_home].kind!="tree" or a.parents.size()!=2: print("REJECT ecology_birds.gd:297 ",a.uid," ",JSON.stringify(a)); return false
	if a.has("bird_carry"):
		var c:Variant=a.bird_carry
		if not Profiles.bird(a) or not a.alive or not c is Dictionary or c.get("kind") not in ["seed","water","prey"] or not w.Combat.integral(c.get("amount")) or c.amount<1 or not actors.has(c.get("child")) or a.uid not in actors[c.child].get("parents",[]): print("REJECT ecology_birds.gd:300 ",a.uid," ",JSON.stringify(a)); return false
		if c.kind=="prey":
			if not actors.has(c.get("prey")) or not w.Combat.integral(c.get("source_level")) or c.source_level<1 or c.source_level>100: print("REJECT ecology_birds.gd:302 ",a.uid," ",JSON.stringify(a)); return false
			var prey:Dictionary=actors[c.prey]
			if prey.alive or not prey.get("predation_consumed",false) or prey.get("caught_by","")!=a.uid or prey.species_id!="CATERPIE" or c.source_level!=prey.level or c.amount!=maxi(1,roundi(Profiles.Size.mass_kg(w,prey)*2.0)): print("REJECT ecology_birds.gd:304 ",a.uid," ",JSON.stringify(a)); return false
		elif c.amount>5 or not rs.has(c.get("resource")) or rs[c.resource].kind!=c.kind: print("REJECT ecology_birds.gd:305 ",a.uid," ",JSON.stringify(a)); return false
	if a.has("bird_hunt"):
		var h:Variant=a.bird_hunt
		if not Profiles.bird(a) or not a.alive or not h is Dictionary or not actors.has(h.get("prey")) or actors[h.prey].get("species_id")!="CATERPIE" or not w.Combat.integral(h.get("started")) or h.started<0 or not h.get("caught") is bool: print("REJECT ecology_birds.gd:308 ",a.uid," ",JSON.stringify(a)); return false
		if h.has("last_seen") and not Life.cell(w,h.last_seen): print("REJECT ecology_birds.gd:309 ",a.uid," ",JSON.stringify(a)); return false
		if h.has("search_until") and not Life.stamp(w,h.search_until,now+35 if now>=0 else -1): print("REJECT ecology_birds.gd:310 ",a.uid," ",JSON.stringify(a)); return false
		if h.has("probed") and not h.probed is bool: print("REJECT ecology_birds.gd:311 ",a.uid," ",JSON.stringify(a)); return false
	if a.has("caught_by") and (a.species_id!="CATERPIE" or a.hp!=0 or not actors.has(a.caught_by) or not Profiles.bird(actors[a.caught_by])): print("REJECT ecology_birds.gd:312 ",a.uid," ",JSON.stringify(a)); return false
	if a.has("predation_consumed") and (a.predation_consumed!=true or a.alive or a.species_id!="CATERPIE" or not a.has("caught_by")): print("REJECT ecology_birds.gd:313 ",a.uid," ",JSON.stringify(a)); return false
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
		if pack.get("kind")=="prey":
			if seen.has(pack.prey): return false
			seen[pack.prey]=true; carried+=int(pack.amount)
	return int(mass)==int(eaten)+int(lost)+carried
