extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
## Runtime authority partition. Individual dictionaries are canonical identity
## records, not independent scheduled AI. The cohort queue owns quiet wild
## residents until an event requires a detailed owner. No separate save format.
const Cohorts=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
const Supply=preload("res://runtime/ecology/ecology_local_supply.gd")
const Kernel=preload("res://runtime/ecology/ecology_cohort_kernel.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")

static func can_archive(w,a:Dictionary)->bool:
	if a.has("projection"):return false
	if a.get("player_avatar",false):return false
	if w.get_meta("direct_control_uid","")==a.uid:return false
	if w.get_meta("human_hostile_uid","")==a.uid:return false
	if not a.get("human_job",{}).is_empty():return false
	if not Cohorts.local_far(w,a) or not a.alive or a.is_egg or a.hp<=0 or a.get("custody","wild")!="wild" or a.has("trainer_id") or a.has("quest_id") or str(a.get("nickname",""))!="":return false
	if not Profiles.biological_mobile(a) or not w.Defense.grounded(a) or Cohorts._has_unresolved_action(a) or a.has("underground") or w.duel_of(a.uid)!="" or w.rampage_ids.has(a.uid) or w.Tribes.on_duty(w,a.uid) or w.Birds.dependent(a) or w.Rodents.dependent(a) or Profiles.larva_ready(a) or a.status!="NONE":return false
	for k in ["bird_hunt","bird_carry","bird_fledge","bird_warn","bird_avoid","bird_survey","bird_detail","material_job","skill_research","caught_by","body_shape","rodent_visit","burrow_pair","surface_dig","exit_dig"]:
		if a.has(k):return false
	var p:=Profiles.get_profile(a)
	if Profiles.stage(a,"pupa"):return false
	# Learned locations and failed-search history are passive identity data,
	# not live navigation jobs. Only an actual reserved expedition blocks.
	if a.activity not in ["rest","sleep","idle","eat_leaf","eat_seed","eat_meat","drink","eat_waste","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","observe","wake","search_failed"] or a.get("forage_search",{}).has("goal"):return false
	if not Cohorts.centered(w,a):return false
	if a.target!="" and a.activity in ["rest","sleep","idle","observe","wake","search_failed"]:return false
	if Profiles.aquatic_resident(a) and (not w.Entities.liquid_at(w,w.pos(a.cell)) or not w.Entities.Basins.supports(w,a,w.pos(a.cell))):return false
	if a.hunger>=70 or a.thirst>=60 or a.energy<22 or a.cleanliness<=55 or a.social<25 or a.stress>=60 or w.Vitals.percent(a)<80:return false
	if Profiles.stage(a,"adult") and float(a[p.get("age_field","age")])+5>Profiles.adult_lifespan_minutes(a)*0.85:return false
	if p.has("evolution") and a.age+5>=1440 and int(a.level)>=int(p.evolution_level):return false
	if ["impact_pain","wound","infection_load","bleeding"].any(func(k):return float(a.get(k,0.0))>0.0) or int(a.get("ko_recover_at",0))>w.minute or a.has("ko_danger_since") or int(a.get("skill_clock",{}).get("delay",0))>0:return false
	return not w.Caves.near_portal(w,w.pos(a.cell),2)

static func requires_event(w,a:Dictionary,row:Dictionary)->bool:
	# A specialist can be a dormant record without losing its specialized
	# owner. Invoke that owner at a real need or habitat deadline only.
	var p:=Profiles.get_profile(a);var diet:String=p.diet
	if a.thirst+float(row.rate.thirst)>=58 and (not w.get_meta("cohort_group_supply_enabled",false) or diet=="root_light"):return true
	if diet=="root_light":return a.hunger>=14 or a.thirst>=19
	if diet in ["charge","gas","life_energy","mineral","waste"] and a.hunger>=24:return true
	if Profiles.hunts(a) and a.hunger>=24:return true
	if Profiles.aquatic_resident(a) and (a.hunger>=29 or w.Entities.More.water_food_due(w,a)):return true
	if diet not in ["grass","tree","seed","flower","fruit"] and a.hunger>=29:return true
	if w.Birds.dependent(a) or w.Rodents.dependent(a):return true
	if row.due and (Profiles.bird(a) or Profiles.digs(a) or w.Caves.residence(a)):return true
	if not Cohorts.centered(w,a):return true
	return false

static func prepare(w,cohort:Dictionary)->Dictionary:
	var out:Dictionary={"members":{},"groups":{},"order":[],"cursor":0,"member_cursor":0,"admitted":0,"settled":0,"wakes":0}
	if cohort.is_empty():return out
	# Build the ownership partition independently of the former ordinary
	# food AI whitelist. Reuse its habitat resource cache where possible.
	var groups:Dictionary={};var habitats:Dictionary=cohort.habitats
	var parents:Dictionary={};var tribal:Dictionary={}
	for t in w.tribes.values():
		for uid in t.members:tribal[uid]=t.id
	for a in w.animals.values():
		if a.alive and (a.is_egg or w.Birds.dependent(a) or w.Rodents.dependent(a)):
			for uid in a.parents:parents[uid]=true
	for a in w.animals.values():
		if w.cohort_clock_members.has(a.uid) or parents.has(a.uid) or not can_archive(w,a):continue
		var q:Vector2i=w.pos(a.cell);var sector:=Vector2i(q.x/24,q.y/24)
		var basin:String=w.Entities.Basins.id_at(w,q) if Profiles.aquatic_resident(a) else ""
		var habitat_key:="%d,%d:%s"%[sector.x,sector.y,basin]
		var key:=Cohorts._group_key(a,str(tribal.get(a.uid,"")),habitat_key)
		if not habitats.has(habitat_key):habitats[habitat_key]={"center":sector*24+Vector2i(12,12),"basin":basin,"groups":[],"pools":{},"attempts":0}
		if not groups.has(key):groups[key]={"ids":[],"habitat":habitat_key}
		groups[key].ids.append(a.uid)
	var order:Array=groups.keys();order.sort()
	# Predator presence keeps potential prey with the detailed defense owner.
	# A shared 24-cell sector query replaces a separate threat scan per member.
	var predators:Dictionary={}
	for a in w.animals.values():
		if not a.alive or a.is_egg or a.hp<=0 or a.has("underground") or not (Profiles.hunts(a) or w.rampage_ids.has(a.uid)):continue
		var p:Vector2i=w.pos(a.cell);var k:=Vector2i(p.x/24,p.y/24)
		if not predators.has(k):predators[k]=[]
		predators[k].append(a)
	for key in order:
		var g:Dictionary=groups[key];var ids:Array=[]
		var habitat:Dictionary=habitats[g.habitat]
		var center:Vector2i=habitat.center;var sector:=Vector2i(center.x/24,center.y/24)
		var threats:Array=[]
		for y in range(-2,3):
			for x in range(-2,3):threats.append_array(predators.get(sector+Vector2i(x,y),[]))
		for uid in g.ids:
			var a:Dictionary=w.animals[uid]
			var response:float=w.Defense.response_radius(w,a)
			var point:Vector3=w.Motor.point3(w,a)
			if threats.any(func(b):return (w.rampage_ids.has(b.uid) or w.Defense.natural_enemy(a,b)) and point.distance_to(w.Motor.point3(w,b))<=response+64.0):continue
			ids.append(uid)
		if ids.is_empty():continue
		# Shared species pressure and one deadline per group. Urgent needs
		# are individually attributed, never averaged away.
		ids.sort_custom(func(x,y):
			var a:Dictionary=w.animals[x];var b:Dictionary=w.animals[y]
			var pa:=maxf(float(a.hunger)/45.0,float(a.thirst)/60.0);var pb:=maxf(float(b.hunger)/45.0,float(b.thirst)/60.0)
			return pa>pb if pa!=pb else x<y)
		var a:Dictionary=w.animals[ids[0]];var rate:=Kernel.rates(a.species_id,w.need_factor())
		var due:bool=posmod(hash(key),3)==posmod(int(w.minute/5),3)
		out.groups[key]={"ids":ids,"habitat":habitat,"rate":rate,"due":due,"diet":Profiles.get_profile(a).diet,"meals":0}
		out.order.append(key)
		for uid in ids:out.members[uid]=key
		out.admitted+=ids.size()
	return out

static func plan_supply(w,row:Dictionary)->void:
	if not w.get_meta("cohort_group_supply_enabled",false) or row.has("supply_plan"):return
	var pools:Dictionary={};var h:Dictionary=row.habitat;var diet:String=row.diet
	var hungry:bool=row.ids.any(func(uid):return w.animals.has(uid) and float(w.animals[uid].hunger)+float(row.rate.hunger)>=(30.0 if row.due else 65.0))
	if hungry and diet in ["grass","tree","seed","flower","fruit"]:
		pools[diet]=Cohorts.pool(w,h,diet)
		if diet=="tree":pools.grass=Cohorts.pool(w,h,"grass")
		if diet!="fruit":pools.fruit=Cohorts.pool(w,h,"fruit")
	row.supply_plan=Supply.plan(w,row,pools)

static func settle(w,a:Dictionary,row:Dictionary)->void:
	# Called after the shared biological prelude; important changes wake
	# the original owner before incrementing age/needs, so no double tick.
	if not can_archive(w,a) or requires_event(w,a,row):
		w.live_archive_state.members.erase(a.uid);w.live_archive_state.wakes+=1;w.tick_animal(a);return
	a.age=int(a.age)+5;a.stage_age=int(a.stage_age)+5
	Kernel.basal(a,row.rate,w.basal_energy_factor(a))
	var group:Dictionary=row.get("supply_plan",{})
	if not group.is_empty() and a.thirst>=45 and (row.due or a.thirst>=58) and (a.hunger<30 or w.FoodSearch.water_first(w,a)):
		if Supply.drink_group(w,a,row.habitat,group):return
	if row.diet in ["grass","tree","seed","flower","fruit"] and a.hunger>=30 and (row.due or a.hunger>=65):
		var h:Dictionary=row.habitat;var diet:String=row.diet
		var fed:=Supply.feed(w,a,h,diet,Cohorts.pool(w,h,diet),group)
		if not fed and diet=="tree" and Profiles.capability(a,"grazes"):fed=Supply.feed(w,a,h,"grass",Cohorts.pool(w,h,"grass"),group)
		if not fed and diet!="fruit":fed=Supply.feed(w,a,h,"fruit",Cohorts.pool(w,h,"fruit"),group)
		if fed:row.meals+=1;return
		# A failed local allocation with real pressure is an expedition event.
		if a.hunger>=55:
			w.live_archive_state.members.erase(a.uid);w.live_archive_state.wakes+=1
			if w.FoodSearch.nutrition_job(w,a):return
			if Cohorts.food(w,a,h,diet) or Cohorts.food(w,a,h,"fruit"):return
	if not group.is_empty() and a.thirst>=45 and (row.due or a.thirst>=58):
		if Supply.drink_group(w,a,row.habitat,group):return
	if a.thirst>=58:
		w.live_archive_state.members.erase(a.uid);w.live_archive_state.wakes+=1
		w.drink(a);return
	if a.energy<22 or a.sleep_pressure>=70:
		a.activity="sleep";w.Vitals.restore_energy(a,1.5,true);return
	a.activity="rest";w.Vitals.restore_energy(a,0.45)
	# Five actual minutes of quiet non-resource relaxation; not a fabricated
	# play session or a fake social partner. Important social needs wake.
	if row.due and a.entertainment<55 and a.hunger<39 and a.thirst<50 and a.energy>=48 and a.sleep_pressure<65:
		var joy:float=w.Leisure.MODES.sunbathe.joy if Climate.sunbathe(w) else w.Leisure.MODES.stretching.joy
		var cost:float=0.0 if Climate.sunbathe(w) else 0.3
		Profiles.Size.pay_energy(a,maxf(0.0,float(a.energy)-cost))
		a.entertainment=minf(100.0,float(a.entertainment)+joy*maxf(0.2,1.0-float(a.activity_saturation.relax)/100.0))
		a.activity_saturation.relax=minf(100.0,float(a.activity_saturation.relax)+1.0)
		w.set_meta("archive_relaxations",int(w.get_meta("archive_relaxations",0))+1)
