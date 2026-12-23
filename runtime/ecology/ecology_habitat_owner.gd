extends RefCounted
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
## Separate simulation ownership: archived residents are NOT in animals.
## One habitat/species clock and resource allocation per ecological interval.
## Individual records are materialized only for an allocation/life event,
## snapshot export, or return to the detailed simulation.
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Profiles=Macro.Profiles
const Kernel=Macro.Coarse
const INTERVAL:=20
const BIRD_INTERVAL:=40
const QUIET_MAX:=120
const Injury=preload("res://runtime/ecology/ecology_injury.gd")

static func medical_due(a:Dictionary)->bool:
	return a.alive and not a.is_egg and (a.status!="NONE" or float(a.get("bleeding",0))>0 or float(a.get("infection_load",0))>0 or float(a.get("wound",0))>0)

static func sector_key(w,a:Dictionary)->String:
	var cave:String=a.get("underground",{}).get("cave","")
	if cave!="":return "cave:"+cave+":"+str(a.species_id)
	var p:Vector2i=w.pos(a.cell);var h:=Macro.key(Macro.sector(p))
	var basin:String=w.Entities.Basins.id_at(w,p) if Profiles.aquatic_resident(a) else ""
	return h+":"+basin+":"+str(a.species_id)

static func far_sector(w,p:Vector2i)->bool:
	var c:=Macro.sector(p)*Macro.SECTOR+Vector2i(12,12)
	var f:Vector2i=w.get_meta("lod_motion_focus",Vector2i(-1,-1))
	var radius:int=w.get_meta("lod_motion_radius",32)+12+Macro.SECTOR
	if w.inside(f) and maxi(absi(c.x-f.x),absi(c.y-f.y))<=radius:return false
	if w.inside(w.player_obstacle) and w.distance(c,w.player_obstacle)<=40+Macro.SECTOR:return false
	return true

static func far_record(w,a:Dictionary)->bool:
	var cave:String=a.get("underground",{}).get("cave","")
	if cave!="":
		if w.cave_player.get("cave","")==cave or w.get_meta("lod_cave_focus","")==cave or not w.caves.has(cave):return false
		for portal in w.caves[cave].portals:
			if not far_sector(w,w.pos(portal.surface)):return false
	return far_sector(w,w.pos(a.cell))

static func attachment_owned(w,a:Dictionary)->bool:
	return a.attached!="" and Profiles.bird(a) and w.resources.has(a.attached) and w.resources[a.attached].kind=="tree" and a.uid in w.resources[a.attached].occupants and a.has("branch_slot")
static func care_child(w,a:Dictionary)->bool:
	return Profiles.HumanSpecies.child(a) or w.Birds.dependent(a) or w.Rodents.dependent(a) or (a.is_egg and (attachment_owned(w,a) or a.has("underground")))
static func interval(w,a:Dictionary)->int:
	return BIRD_INTERVAL if attachment_owned(w,a) else INTERVAL
static func protected_ids(w)->Dictionary:
	var out:Dictionary={}
	for t in w.tribes.values():
		if not t.get("mission",{}).is_empty() or not t.get("challenge",{}).is_empty():
			for uid in t.members:out[uid]=true
	for a in w.animals.values():
		if not a.alive:continue
		if a.get("human_mind",{}).has("family_expectation"):
			var parent:Dictionary=w.animals.get(a.human_mind.family_expectation.partner,w.habitat_records.get(a.human_mind.family_expectation.partner,{}))
			if not parent.is_empty() and parent.alive and not (far_record(w,a) and far_record(w,parent)):
				out[a.uid]=true;out[parent.uid]=true
		if care_child(w,a):
			var cave:String=a.get("underground",{}).get("cave","")
			for uid in a.parents:
				var parent:Dictionary=w.animals.get(uid,w.habitat_records.get(uid,{}))
				if parent.is_empty() or not parent.alive:continue
				if far_record(w,a) and far_record(w,parent):
					if cave!="" and parent.get("underground",{}).get("cave","")==cave:continue
					if attachment_owned(w,a) and Profiles.bird(parent) and not parent.has("underground"):continue
				out[uid]=true;out[a.uid]=true
		for field in ["bird_hunt","defense","bird_carry","meat_carry","material_carry"]:
			var row:Dictionary=a.get(field,{})
			for k in ["prey","source","target","uid"]:
				var uid:String=str(row.get(k,""))
				if w.animals.has(uid):out[uid]=true
		if a.target!="" and w.animals.has(a.target):out[a.target]=true
	return out

static func eligible(w,a:Dictionary,protected:Dictionary)->bool:
	if a.has("projection"):return false
	if a.get("player_avatar",false):return false
	if w.get_meta("direct_control_uid","")==a.uid:return false
	if w.get_meta("human_hostile_uid","")==a.uid:return false
	if not a.get("human_job",{}).is_empty() or Macro.HumanNPC.native_goal(a,w.trainers):return false
	if protected.has(a.uid) or a.get("custody","wild")!="wild" or a.has("trainer_id") or a.has("quest_id") or str(a.get("nickname",""))!="" or not far_record(w,a):return false
	if a.has("underground") and (a.underground.has("motion") or a.underground.has("local_point")):return false
	if (a.attached!="" and not attachment_owned(w,a)) or a.has("rt_air") or a.has("rt_space") or a.get("space_airborne",false) or a.has("corpse_height") or w.duel_of(a.uid)!="" or w.rampage_ids.has(a.uid):return false
	for k in ["bird_hunt","bird_carry","bird_detail","bird_fledge","meat_carry","material_job","containment","space_destination","body_shape","rodent_visit","burrow_pair","surface_dig","exit_dig","caught_by"]:
		if a.has(k):return false
	if a.has("region_journey") and (a.has("underground") or a.attached!="" or Macro.Migration.ready(w,a)):return false
	if a.has("material_carry") or a.has("cave_food"):
		if not a.has("underground") or not Profiles.rodent(a):return false
		if a.get("cave_food",{}).has("child"):
			var child:Dictionary=w.animals.get(a.cave_food.child,w.habitat_records.get(a.cave_food.child,{}))
			if child.is_empty() or child.get("underground",{}).get("cave","")!=a.underground.cave:return false
	if a.get("leisure_id","")!="" or a.get("play_partner","")!="" or not a.get("courtship",{}).is_empty() or not a.get("defense",{}).is_empty():return false
	if medical_due(a):return false
	if not a.alive:
		return not a.get("meat",{}).get("lots",[]).any(func(lot):return lot.holder!="" or not lot.anchor)
	if a.is_egg:return true
	if (w.Birds.dependent(a) and not attachment_owned(w,a)) or (w.Rodents.dependent(a) and not a.has("underground")):return false
	if not Profiles.biological_mobile(a) and not Profiles.stage(a,"pupa") and Profiles.get_profile(a).get("diet","")!="root_light":return false
	if a.has("rt_walk") and a.rt_walk.activity not in ["crawl","seek_play","game_search","play_crawl","fly","hover","shore_step","obstacle_step","swim"]:return false
	return true

# Preserve exact contact ownership around paid native interactions. Unknown
# moving world carriers keep the old barrier until they expose swept bounds.
static func reserve_neighborhood(w,scope:Dictionary,p:Vector2i,radius:int)->void:
	if not w.inside(p):return
	var lo:=Macro.sector(Vector2i(maxi(0,p.x-radius),maxi(0,p.y-radius)))
	var hi:=Macro.sector(Vector2i(mini(w.map_width-1,p.x+radius),mini(w.map_height-1,p.y+radius)))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):scope.sectors[Vector2i(x,y)]=true

static func reserve_actor(w,scope:Dictionary,uid:String,radius:int)->void:
	if uid=="":return
	scope.ids[uid]=true
	var a:Dictionary=w.animals.get(uid,w.habitat_records.get(uid,{}))
	if a.is_empty():return
	var cave:String=a.get("underground",{}).get("cave","")
	if cave!="":scope.caves[cave]=true
	else:reserve_neighborhood(w,scope,w.pos(a.cell),radius)

static func interaction_scope(w)->Dictionary:
	var scope:Dictionary={"global":not w.rampage_ids.is_empty(),"ids":{},"sectors":{},"caves":{}}
	if scope.global:return scope
	# Party members retain native ownership even in detached regions.
	# Keep their living human trainers in that same executor, not the
	# coarse archive: training and care require both physical bodies.
	for member in w.animals.values():
		# A due recruiting decision needs its actual nearby candidates too.
		if member.species_id=="HUMAN" and not member.has("region_journey") and int(member.get("human_due",0))<=w.minute and Macro.HumanNPC.native_goal(member,w.trainers):
			reserve_actor(w,scope,member.uid,Macro.HumanNPC.RECRUIT_RADIUS)
		var owner_id:String=member.get("trainer_id","")
		if not member.alive or w.Trainer.stored(member) or not owner_id.begins_with("trainer:human:"):continue
		var uid:=owner_id.trim_prefix("trainer:human:")
		var trainer:Dictionary=w.animals.get(uid,w.habitat_records.get(uid,{}))
		if not trainer.is_empty() and trainer.alive and trainer.species_id=="HUMAN":scope.ids[uid]=true
	if w.world_fields.is_empty() and w.field_runners.is_empty():return scope
	# Worst-case 240 fixed steps between presentation calls, plus 180
	# carrier steps and one sector of clearance. All units are grid cells.
	var carrier_speed:float=0.0
	for spec in w.Realtime.Carrier.SPECS.values():carrier_speed=maxf(carrier_speed,float(spec.speed))
	var radius:=ceili((240.0*w.Motor.TEST_MAX_PX+180.0*carrier_speed)*w.Motor.DT/32.0)+Macro.SECTOR
	for id in w.world_fields:
		var f:Dictionary=w.world_fields[id].get("field",{})
		if f.is_empty() or f.has("training_target") or w.WorldFields.drifting(f):
			scope.global=true;return scope
		reserve_actor(w,scope,str(f.owner),radius)
		for uid in f.targets:reserve_actor(w,scope,str(uid),radius)
		var c:Vector3=w.Motor.unpack3(f.center)
		reserve_neighborhood(w,scope,Vector2i(roundi(c.x/32.0),roundi(c.y/32.0)),Macro.SECTOR)
	if not w.field_runners.is_empty():
		var known:Dictionary=w.Realtime.EntityRuntime.live_keys(w)
		for id in w.field_runners:
			if not known.has(id):scope.global=true;return scope
		for session in w.duels.values():
			for uid in session.ids:reserve_actor(w,scope,str(uid),radius)
			var rt:Dictionary=session.get("rt",{})
			for source in rt.get("motors",{}).values()+rt.get("fields",{}).values():
				var attack:Dictionary=source.get("attack",{})
				if attack.has("origin"):
					var origin:Array=attack.origin
					reserve_neighborhood(w,scope,Vector2i(roundi(float(origin[0])/32.0),roundi(float(origin[1])/32.0)),radius)
	return scope

static func interaction_reserved(w,a:Dictionary,scope:Dictionary)->bool:
	return scope.global or scope.ids.has(a.uid) or scope.caves.has(a.get("underground",{}).get("cave","")) or scope.sectors.has(Macro.sector(w.pos(a.cell)))

static func admit(w,scope:Dictionary={})->void:
	if not w.get_meta("habitat_owner_enabled",false) or not w.expanded_formal_kanto:return
	if scope.is_empty():scope=interaction_scope(w)
	if scope.global:return
	var protected:=protected_ids(w);var ids:Array=[]
	# The registry is not written until wake_groups()/the final handover.
	# Reuse this exact ordered source for ordinary admission, family ownership,
	# branch occupancy and cave exclusion instead of enumerating all bodies
	# four times. This is an admission-time source, never a world tick cache.
	var shared_source:bool=w.get_meta("habitat_admission_member_source",true)
	var admission_rows:Array=w.animals.values()
	var care_rows:Array=[];var active_trees:Dictionary={}
	for a in admission_rows:
		var reserved:bool=interaction_reserved(w,a,scope) or not eligible(w,a,protected)
		if shared_source:
			if care_child(w,a):care_rows.append(a)
			if a.attached!="" and w.resources.has(a.attached):active_trees[a.attached]=true
		if reserved:continue
		var key:=sector_key(w,a)
		if w.habitat_groups.has(key) and int(w.habitat_groups[key].base)!=w.minute:continue
		ids.append(a.uid)
	# A cave is a single ownership boundary even when it contains several
	# species. Never split an in-flight transaction between the registries.
	var selected:Dictionary={}
	for uid in ids:selected[uid]=true
	var family_wakes:Array=[];var nursery_members:Dictionary={}
	for a in (care_rows if shared_source else w.animals.values()):
		if not shared_source and not care_child(w,a):continue
		var family:Array=[a.uid]
		for uid in a.parents:
			var parent:Dictionary=w.animals.get(uid,w.habitat_records.get(uid,{}))
			if not parent.is_empty() and parent.alive:family.append(uid)
		var available:=true
		for uid in family:
			if w.animals.has(uid) and not selected.has(uid):available=false
			if w.habitat_member_keys.has(uid) and int(w.habitat_groups[w.habitat_member_keys[uid]].base)!=w.minute:available=false
		if available and attachment_owned(w,a):
			for uid in family:nursery_members[uid]=true
		if not available:
			for uid in family:
				selected.erase(uid)
				if w.habitat_member_keys.has(uid):family_wakes.append(w.habitat_member_keys[uid])
	# Branch occupancy is another shared ownership boundary.
	if not shared_source:
		for a in w.animals.values():
			if a.attached!="" and w.resources.has(a.attached):active_trees[a.attached]=true
	for rid in active_trees:
		var r:Dictionary=w.resources[rid]
		if r.kind!="tree" or r.occupants.is_empty():continue
		if r.occupants.any(func(uid):return w.animals.has(uid) and not selected.has(uid)):
			for uid in r.occupants:
				selected.erase(uid)
				if w.habitat_member_keys.has(uid):family_wakes.append(w.habitat_member_keys[uid])
	var blocked_caves:Dictionary={}
	for a in (admission_rows if shared_source else w.animals.values()):
		var cid:String=a.get("underground",{}).get("cave","")
		if cid!="" and not selected.has(a.uid):blocked_caves[cid]=true
	var wake:Array=family_wakes
	for tribe in w.tribes.values():
		var whole:=true
		for uid in tribe.members:
			if w.animals.has(uid) and not selected.has(uid):whole=false
			elif w.habitat_member_keys.has(uid) and int(w.habitat_groups[w.habitat_member_keys[uid]].base)!=w.minute and tribe.members.keys().any(func(id):return w.animals.has(id)):whole=false
		if not whole:
			for uid in tribe.members:
				selected.erase(uid)
				if w.habitat_member_keys.has(uid):wake.append(w.habitat_member_keys[uid])
	for key in w.habitat_groups:
		if not key.begins_with("cave:"):continue
		var cid:String=key.substr(5,key.rfind(":")-5)
		if blocked_caves.has(cid):wake.append(key)
		elif int(w.habitat_groups[key].base)!=w.minute:blocked_caves[cid]=true
	if not wake.is_empty():
		# Active complex transactions must not depend on an invisible actor.
		# Wake after the detailed biological pass, not during an actor step.
		wake_groups(w,wake)
	ids=ids.filter(func(uid):return selected.has(uid) and w.animals.has(uid) and not blocked_caves.has(w.animals[uid].get("underground",{}).get("cave","")))
	ids.sort()
	var admitted_groups:Dictionary={}
	for uid in ids:
		var key:=sector_key(w,w.animals[uid])
		if w.habitat_groups.has(key) and int(w.habitat_groups[key].base)!=w.minute:continue
		w.CohortClock.wake(w,uid)
		var a:Dictionary=w.animals[uid]
		# A voluntary local walk is not a reserved biological event. Preserve
		# the actual reached cell and all paid expenditure; no fake arrival.
		w.Motor.cancel_walk(a);w.task_calendar.cancel("cohort_travel",uid);w.FoodSearch.abandon(a);a.target=""
		if a.alive and not a.is_egg and not Profiles.stage(a,"pupa"):a.activity="rest" if a.hp>0 else "knockdown"
		w.space_segments.erase(uid)
		w.habitat_records[uid]=a;w.animals.erase(uid)
		w.journey_paths.erase(uid)
		var cadence:int=BIRD_INTERVAL if nursery_members.has(uid) else interval(w,a)
		if not w.habitat_groups.has(key):w.habitat_groups[key]={"ids":{},"base":w.minute,"due":w.minute+cadence,"anchor":Macro.sector(w.pos(a.cell)),"species":a.species_id,"interval":cadence}
		elif cadence>int(w.habitat_groups[key].get("interval",INTERVAL)):
			w.habitat_groups[key].interval=cadence;arm_deadline(w,key,w.minute+cadence)
		w.habitat_groups[key].ids[uid]=true;w.habitat_member_keys[uid]=key
		w.habitat_groups[key].erase("quiet_until");w.habitat_groups[key].erase("population");w.habitat_groups[key].erase("lifecycle_due");w.habitat_groups[key].erase("pair_possible");arm_deadline(w,key,w.minute+int(w.habitat_groups[key].get("interval",INTERVAL)))
		admitted_groups[key]=true
		w.habitat_admissions+=1
	for key in admitted_groups:plan_egg_hatch(w,key)
	if not ids.is_empty():w.motion_index_cache.clear();w.biological_admission_rows.clear()

static func ledger_state(w)->Dictionary:
	return {"animals":w.habitat_records,"resources":w.resources,"soil":w.soil,"water_cells":w.water_cells,"caves":w.caves,"totals":w.totals,"events":w.events,"tribes":w.tribes,"trainers":w.trainers,"next_tribe":w.next_tribe,"minute":w.minute,"next_uid":w.next_uid,"population_retired":w.population_retired,"rng_seed":str(w.rng.seed),"rng_state":str(w.rng.state),"ambient_energy":w.ambient_energy,"ambient_minute":w.ambient_minute}

static func basal(w,a:Dictionary,ticks:int,rate:Dictionary,at:int=-1)->float:
	if not a.alive or ticks<=0:return 0.0
	a.age=int(a.age)+ticks*5;a.stage_age=int(a.stage_age)+ticks*5
	if a.is_egg or Profiles.stage(a,"pupa"):return 0.0
	var n:=float(ticks)
	Kernel.basal(a,rate,0.20,ticks)
	var sleep:bool=Climate.sleep_due(w,a,at)
	if a.hp>0:a.activity="sleep" if sleep else "rest"
	a.sleep_pressure=clampf(float(a.sleep_pressure)+(-1.6 if sleep else 0.16*w.need_factor())*n,0.0,100.0)
	a.cleanliness=maxf(0.0,float(a.cleanliness)-0.06*w.need_factor()*n)
	a.stress=maxf(0.0,float(a.stress)-0.25*n)
	a.entertainment=clampf(float(a.entertainment)+0.20*n,0.0,100.0)
	a.social=clampf(float(a.social)+(0.10 if not Profiles.solitary(a) else -0.02)*n,0.0,100.0)
	Macro.Vitals.restore_energy(a,(1.5 if sleep else 0.45)*n,sleep)
	for c in Macro.Leisure.CATEGORIES:a.activity_saturation[c]=snappedf(maxf(0.0,float(a.activity_saturation[c])-0.08*n),0.001)
	var thermal_damage:=Climate.coarse_thermal(w,a,ticks,at)
	Macro.Stamina.advance_clock(a,ticks*480)
	Macro.Needs.normalize(a)
	return thermal_damage

# The archive owns the member index. Build only resource pools and group
# rows here; do not rediscover every dormant individual on every event.
static func event_index(w,s:Dictionary)->Dictionary:
	# Basin rebuild/upgrade replaces the authoritative topology object.
	# Cache only geometry, not stock, frozen/polluted cells, or resource pools.
	var owner:Dictionary=w.get_meta("water_basin_index",{})
	var layout:Dictionary={}
	if not owner.is_empty() and owner.size()==s.water_cells.size():
		var cached:Dictionary=w.get_meta("habitat_water_layout",{})
		if cached.is_empty() or not is_same(cached.owner,owner):
			cached={"owner":owner,"layout":Macro.water_layout(s)}
			w.set_meta("habitat_water_layout",cached)
		layout=cached.layout
	# The same authoritative resource topology owns the immutable ID pools.
	# Stocks and food quality are never cached. A native add/rebuild or
	# replacement water topology invalidates membership before the next event.
	var pool_index:Variant=null
	if not layout.is_empty() and w.get_meta("habitat_shared_pools",true):
		var cached:Dictionary=w.get_meta("habitat_pool_index",{})
		# Pool membership is resource ID/kind/cell, not collision health.
		# Reuse the native topology publication; geometry-only refreshes
		# cannot invalidate this index. Other owners retain the old epoch.
		var epoch:int=w.presentation_topology_revision if w.expanded_formal_kanto else w.native_ground_static_epoch
		if cached.is_empty() or cached.epoch!=epoch or cached.count!=s.resources.size() or not is_same(cached.owner,s.resources) or not is_same(cached.water,owner):
			cached={"epoch":epoch,"count":s.resources.size(),"owner":s.resources,"water":owner,"pools":Macro.resource_pools(s,layout.water)}
			w.set_meta("habitat_pool_index",cached)
		pool_index=cached.pools
	var idx:=Macro.index(s,false,layout,pool_index)
	# Every group already has an immutable descriptor from its first arm.
	# Do not reconstruct the entire cohort map on each actual due event.
	idx.groups=w.habitat_group_rows
	return idx

# A fully healthy ordinary cohort with no pending native event can stay
# represented by its immutable UID checkpoints and a single deadline.
# No breeding, injury, growth, residue, or special diet is skipped.
static func disarm_deadline(w,key:String)->void:
	w.task_calendar.cancel("habitat",key)
	w.habitat_hourly_groups.erase(key)
static func arm_deadline(w,key:String,at:int)->void:
	disarm_deadline(w,key)
	var g:Dictionary=w.habitat_groups[key]
	g.due=at
	w.task_calendar.schedule("habitat",key,at)
	# These are the only two sources of an additional hourly deadline.
	# Membership changes and the quiet write barrier always rearm here.
	if Macro.Tribes.POLICY.has(Macro.Tribes.family({"species_id":g.species})) or g.has("quiet_until") and not g.has("lifecycle_due") and bool(g.get("pair_possible",true)) and not Profiles.bird({"species_id":g.species}) and not Profiles.rodent({"species_id":g.species}):
		w.habitat_hourly_groups[key]=true
	if not w.habitat_group_rows.has(key):
		var sector:String=Macro.key(g.anchor)
		var cave:String=""
		var basin:String=""
		if key.begins_with("cave:"):cave=key.substr(5,key.rfind(":")-5)
		else:basin=key.substr(sector.length()+1,key.rfind(":")-sector.length()-1)
		w.habitat_group_rows[key]={"sector":sector,"basin":basin,"pool":sector+":"+basin if cave=="" else "cave:"+cave,"species":g.species,"cave":cave}

# Unlike an adult, an unhatched surface egg only ages until incubation is
# complete. No food, recovery, skill, migration or reproduction task is due
# during that prefix. The authoritative hatch transaction still checks the
# original native geometry, occupancy, identity and genetics at its deadline.
# Cave/nest eggs and mixed-stage groups retain their native care schedule.
static func plan_egg_hatch(w,key:String)->bool:
	var g:Dictionary=w.habitat_groups[key]
	if not w.get_meta("habitat_deadline_enabled",true) or not w.habitat_dispatch_enabled or g.ids.is_empty() or key.begins_with("cave:") or g.species=="HUMAN":return false
	var earliest:int=2147483647
	for uid in g.ids:
		var a:Dictionary=w.habitat_records[uid]
		if not a.alive or not a.is_egg or a.attached!="" or a.has("underground") or medical_due(a):return false
		var required:int=Macro.Reproduction.incubation(a)
		if required<=int(a.stage_age):return false
		earliest=mini(earliest,Kernel.stage_due_minute(w.minute,int(a.stage_age),required))
	# The final five minutes are still a real deadline, especially when a
	# checkpoint is restored just before hatching. Never round back to 20.
	if earliest<=w.minute:return false
	g.lifecycle_due="hatch"
	g.quiet_until=earliest
	arm_deadline(w,key,earliest)
	return true

static func next_quiet(w,key:String,rate:Dictionary)->void:
	var g:Dictionary=w.habitat_groups[key]
	g.erase("quiet_until");g.erase("population");g.erase("lifecycle_due");g.erase("pair_possible")
	if plan_egg_hatch(w,key):return
	var cadence:int=g.get("interval",INTERVAL)
	if g.species=="HUMAN":return
	if cadence!=INTERVAL or not w.get_meta("habitat_deadline_enabled",true):return
	var row:=Climate.daily(w);var phase_minute:=posmod(int(w.minute),1440)
	var boundary:=1440
	for mark in [int(row.dawn)-180,int(row.dawn),int(row.dawn)+180,int(row.dusk)-180,int(row.dusk),int(row.dusk)+180]:
		if mark>phase_minute:boundary=mini(boundary,mark)
	var span:=mini(QUIET_MAX,maxi(cadence,ceili(float(boundary-phase_minute)/cadence)*cadence));var sum_h:=0.0;var sum_t:=0.0;var count:=0;var genders:Dictionary={}
	var pair_possible:=false
	var factor:float=w.need_factor()
	var fast:bool=w.get_meta("habitat_guard_pruning",true)
	for uid in g.ids:
		var a:Dictionary=w.habitat_records[uid]
		if not a.alive:continue
		var p:=Profiles.get_profile(a)
		var resting:bool=Climate.rest_window(w,a)
		if not fast and Climate.thermal_risk(w,a):return
		if a.has("cohort_pair") and int(a.cohort_pair.last)+60>=w.minute:return
		if medical_due(a):return
		if a.is_egg or a.hp<=0 or not Profiles.stage(a,"adult") or a.attached!="" or a.has("underground") or Profiles.bird(a) or Profiles.rodent(a) or p.diet not in ["grass","tree","seed","flower","fruit","mineral","charge","gas","waste","life_energy"] or a.has("region_journey") or a.has("skill_chain") or a.has("family_guardian"):return
		if fast and Climate.thermal_risk(w,a):return
		if Macro.Vitals.percent(a)<99.9999 or int(a.get("digestive_residue",0))>=int(p.metabolism.deposit_threshold) or a.energy<30 or a.sleep_pressure>=60 or a.get("skill_clock",{}).get("delay",0)>0 or not a.get("skill_clock",{}).get("cooldowns",{}).is_empty():return
		if p.has("evolution") and int(a.level)>=int(p.evolution_level):return
		if resting:
			# Rest does not imply an inert world. Only a fully rested,
			# unwounded non-hunter without threat memory may skip the
			# intermediate non-work intervals. Sleepers and predators stay
			# on native deadlines; they have real changing activities.
			if Climate.sleep_due(w,a) or a.energy<85.0 or Profiles.hunts(a) or p.get("prey_tag","")!="" or not a.get("memories",[]).is_empty() or w.Tribes.on_duty(w,uid) or w.Defense.relocation_due(w,a):return
			# Unlike the old active-cohort heuristic, a sleeping habitat
			# cannot project across the first daylight/activity boundary.
			span=mini(span,maxi(cadence,floori(float(boundary-phase_minute)/cadence)*cadence))
			# Awake sleep pressure grows by 0.16 per five minutes. Schedule
			# before that state can cross the sleep decision threshold.
			var awake_steps:=maxi(0,floori((10.0-float(a.sleep_pressure)-0.001)/maxf(0.001,0.16*factor)))
			span=mini(span,maxi(cadence,floori(float(awake_steps*5)/cadence)*cadence))
		var steps:=mini(Kernel.steps_until(a.hunger,rate.hunger,30.0),Kernel.steps_until(a.thirst,rate.thirst,40.0))
		steps=mini(steps,maxi(0,floori((Profiles.adult_lifespan_minutes(a)*0.85-float(a[p.get("age_field","age")]))/5.0)))
		steps=mini(steps,maxi(0,floori((60.0-float(a.sleep_pressure))/maxf(0.001,0.16*factor))))
		# Quiet rest must stop BEFORE food, water or safety begins requiring
		# real work. An active cohort keeps the previous cadence bound.
		span=mini(span,maxi(cadence,(floori(float(steps*5)/cadence) if resting else ceili(float(steps*5)/cadence))*cadence))
		sum_h+=float(a.hunger);sum_t+=float(a.thirst);count+=1
		if float(Macro.Reproduction.policy(a)[5])>0:
			var ready_at:=Kernel.adult_courtship_earliest(w.minute,a,Profiles.Size.post_hatch_age(a),Macro.Reproduction.ready_age(a),Macro.Reproduction.interval(a))
			# Eligible in an adjacent sector still needs this group's member;
			# never require an opposite gender inside the same cohort.
			# A real mating attempt also requires the species' activity
			# window. This quiet deadline is already bounded by the next
			# dawn/dusk/twilight transition, so no active hour can be missed.
			if ready_at<=w.minute:
				if Climate.active(w,a):pair_possible=true
			else:span=mini(span,maxi(cadence,floori(float(ready_at-w.minute)/cadence)*cadence))
			var sex:String=a.gender
			genders[sex]=mini(int(genders.get(sex,2147483647)),ready_at)
	if count==0:return
	if pair_possible and genders.has("MALE") and genders.has("FEMALE"):
		var pair_at:int=maxi(genders.MALE,genders.FEMALE)
		span=mini(span,maxi(cadence,ceili(float(pair_at-w.minute)/cadence)*cadence))
	if span<=cadence:return
	g.pair_possible=pair_possible
	g.population={"count":count,"hunger":sum_h,"thirst":sum_t,"hunger_rate":float(rate.hunger)*count,"thirst_rate":float(rate.thirst)*count}
	g.quiet_until=w.minute+span;arm_deadline(w,key,int(g.quiet_until))

# Materialize only elapsed quiet intervals, never consume a due event.
# Use elapsed basal physiology; nonlinear recovery/temperature need not
# reproduce the obsolete 20-minute sampling cadence.
static func project_quiet(w,a:Dictionary,g:Dictionary,through:int,rate:Dictionary)->void:
	# A quiet span is already bounded by its next physiological/event
	# deadline. Materialize elapsed time once, not historical AI ticks.
	var ticks:=int(maxi(0,through-int(g.base))/5)
	if ticks>0:basal(w,a,ticks,rate,through)

static func touch(w,uid:String,through:int)->void:
	var key:String=w.habitat_member_keys.get(uid,"")
	if not w.habitat_groups.has(key):return
	var g:Dictionary=w.habitat_groups[key]
	if not g.has("quiet_until"):return
	# External resource/combat events may read or change this member.
	# Commit the safe prefix for the entire group and resume normal cadence.
	var cadence:int=g.get("interval",INTERVAL)
	var at:=mini(through,int(g.quiet_until)-cadence)
	if g.has("lifecycle_due"):
		at=int(g.base)+maxi(0,int((through-int(g.base))/5))*5
	else:at=int(g.base)+maxi(0,int((at-int(g.base))/cadence))*cadence
	var rate:=Kernel.rates(g.species,w.need_factor())
	for member in g.ids:project_quiet(w,w.habitat_records[member],g,at,rate)
	g.base=at;g.erase("quiet_until");g.erase("population");g.erase("lifecycle_due");g.erase("pair_possible")
	arm_deadline(w,key,maxi(at+cadence,through))
	# The caller may now kill, capture or move the egg. Do not rearm a long
	# incubation deadline until the changed record has actually been settled.

static func supply_order(s:Dictionary,g:Dictionary,idx:Dictionary,sample:Dictionary)->Array:
	var rows:Array=[]
	var profile:=Profiles.get_profile(sample);var diet:String=profile.get("diet","")
	for rid in idx.pools.get(g.pool,[]):
		var r:Dictionary=s.resources[rid];var f:=Macro.food_row(s,sample,r,false,true,profile)
		if f.is_empty() or int(f.stock)<=0:continue
		var primary:bool=f.kind==diet or f.kind=="aquatic" or f.kind=="grass" and diet=="tree"
		rows.append({"id":rid,"tier":2 if primary else 0 if f.get("fallback",false) else 1,"score":float(f.stock)*float(f.per)})
	rows.sort_custom(func(a,b):return a.tier>b.tier if a.tier!=b.tier else a.score>b.score if a.score!=b.score else a.id<b.id)
	return rows.map(func(r):return r.id)

# One water catchment per habitat, not a bank search per resident. Nearby
# real potable basins may supply the group; no synthetic water stock.
static func water_catchment(w,row:Dictionary,g:Dictionary,idx:Dictionary,shared:Dictionary)->Dictionary:
	if row.is_empty() or row.basin!="":return row
	var cache:Dictionary=shared.get("water_catchments",{})
	if not shared.has("water_catchments"):shared.water_catchments=cache
	var sector:String=row.sector
	if not cache.has(sector):
		var center:Vector2i=g.anchor*Macro.SECTOR+Vector2i(12,12)
		var sources:Dictionary={}
		var checked:Dictionary={}
		for q in w.indexed_banks(center,36):
			var distance:int=w.distance(center,q)
			if distance>36:continue
			for d in w.DIRS:
				var p:Vector2i=q+d
				if not checked.has(p):
					checked[p]=w.Entities.Basins.id_at(w,p) if w.Entities.potable_at(w,p) else ""
				var rid:String=checked[p]
				if rid=="" or not w.resources.has(rid):continue
				if not sources.has(rid) or distance<int(sources[rid].distance):sources[rid]={"id":rid,"distance":distance,"contact":w.xy(p)}
		var contacts:Array=sources.values();contacts.sort_custom(func(a,b):return int(a.distance)<int(b.distance) if a.distance!=b.distance else a.id<b.id)
		cache[sector]=contacts
	for source in cache[sector]:
		if int(w.resources[source.id].stock)>0 and w.Entities.potable_at(w,w.pos(source.contact)):
			var result:=row.duplicate(false);result.basin=source.id;result.water_contact=source.contact;return result
	return row

static func settle_group(w,key:String,through:int,shared:Dictionary={})->void:
	if not w.habitat_groups.has(key):return
	var g:Dictionary=w.habitat_groups[key];var ticks:=int((through-int(g.base))/5)
	if ticks<=0:
		arm_deadline(w,key,int(g.due));return
	var s:Dictionary=shared.s if not shared.is_empty() else ledger_state(w)
	var ledger:Macro.Ledger=shared.ledger if not shared.is_empty() else Macro.Ledger.new(s,str(w.get_meta("region_id",Macro.Atlas.ANCHOR)),w)
	ledger.individual=w.individual;ledger.detailed_records=w.animals;ledger.minute=through;s.minute=through
	# A transaction can outlive a scene. The ledger must not retain its owner.
	var owner:WeakRef=weakref(w)
	ledger.touch_record=func(uid):
		var live=owner.get_ref()
		if live!=null:touch(live,uid,through)
	var changed:Dictionary=shared.get("changed",{})
	ledger.changed_record=func(uid):changed[uid]=true
	if shared.is_empty():ledger.rng=w.rng
	var idx:Dictionary=shared.idx if not shared.is_empty() else event_index(w,s)
	var row:Dictionary=idx.groups.get(key,{}).duplicate(false)
	if not row.is_empty():row.ids=g.ids.keys()
	var rate:=Kernel.rates(g.species,w.need_factor())
	if g.has("quiet_until"):
		var prefix:=maxi(int(g.base),through-int(g.get("interval",INTERVAL)))
		for uid in g.ids:project_quiet(w,w.habitat_records[uid],g,prefix,rate)
		g.base=prefix;g.erase("quiet_until");g.erase("population");g.erase("pair_possible");ticks=int((through-prefix)/5)
	if not shared.is_empty():
		if not shared.has("changed"):shared.changed={}
		for uid in g.ids:shared.changed[uid]=true
	var hungry:Array=[];var thirsty:Array=[];var budgets:Dictionary={};var care_only:Dictionary={};var rest_only:Dictionary={}
	var cave_id:String=row.get("cave","")
	var river_links:=Macro.Caves.RiverLife.group_links(ledger,str(row.get("basin",""))) if cave_id=="" and Profiles.aquatic_resident({"species_id":g.species}) else []
	# One shared local candidate collection per habitat deadline. No new
	# native AI loops or global per-member predator scans.
	var threats:Array=Macro.habitat_neighborhood_hunters(s,idx,g.anchor) if cave_id=="" else []
	for uid in g.ids:
		var a:Dictionary=w.habitat_records[uid]
		if a.has("cohort_pair") and (not a.alive or int(a.cohort_pair.last)+60<through):a.erase("cohort_pair")
		if not a.alive:continue
		var old_h:float=a.hunger;var old_t:float=a.thirst
		if a.has("region_journey"):Macro.Migration.expire(ledger,a)
		var thermal_damage:=basal(w,a,ticks,rate,through)
		var retreat:Dictionary={}
		# A wound created by a real archived encounter is no longer quiet.
		# Settle the current five-minute medical tick, then reindex to the
		# detailed owner for any remaining injury or status.
		if medical_due(a):Injury.tick(ledger,a)
		if a.is_egg:
			a.egg_steps=ledger.individual.remaining_egg_steps(a);Macro.hatch(ledger,a);continue
		if Profiles.stage(a,"pupa"):
			Macro.pupa_tick(ledger,a,ticks);continue
		if a.hp<=0 or a.hunger>=95 or a.thirst>=95 or (Profiles.stage(a,"adult") and int(a[Profiles.get_profile(a).get("age_field","age")])>Profiles.adult_lifespan_minutes(a)*0.85):
			Macro.settle_vitality(ledger,a,rate,ticks,int(g.base),old_h,old_t)
			if not a.alive or a.hp<=0:continue
		if thermal_damage>0.0:
			Macro.Vitals.harm(ledger,a,thermal_damage)
			if a.hp<=0:Macro.Vitals.ko_tick(ledger,a);continue
		if not a.has("underground") and Profiles.mobile(a) and not threats.is_empty():
			var nearest:Dictionary={};var best:float=ledger.Defense.response_radius(ledger,a)
			for b in threats:
				var distance:float=Vector2(ledger.pos(a.cell)-ledger.pos(b.cell)).length()*32.0
				if distance>best or not ledger.Defense.senses_enemy(ledger,a,b):continue
				nearest=b;best=distance
			if not nearest.is_empty():
				ledger.Defense.remember_enemy(ledger,a,nearest)
				if best<=192.0 and (a.hunger<85 and a.thirst<85 or best<=64.0):retreat=nearest
		if a.has("underground"):
			var c:Dictionary=ledger.caves[a.underground.cave];c.last_used=through
			if a.has("material_carry") or a.has("cave_food"):
				var spent:=Macro.cave_transaction(s,ledger,a,ticks*5)
				# A blocked transaction remains a real carried packet; the
				# actor's ordinary needs may still settle, but not another job.
				if spent>0 or a.has("material_carry") or a.has("cave_food"):budgets[uid]=0;continue
			# A cave resource decision belongs to its group deadline, not to
			# native five-minute actor AI. Keep individual debit receipts.
			if not w.Rodents.dependent(a) and (a.hunger>=30 or a.thirst>=35 or (Profiles.aquatic_resident(a) and Macro.Caves.river_depth(c,w.pos(a.underground.cell))<=0)):
				var paid:=Macro.cave_supply(s,ledger,a,ticks*5)
				w.habitat_meals+=int(paid.meals);w.habitat_drinks+=int(paid.drinks)
				budgets[uid]=0
			else:
				budgets[uid]=0 if Climate.rest_window(w,a,through) else ticks*5
				# A resting parent may interrupt rest for dependent offspring,
				# not for elective construction, breeding or strategy.
				if budgets[uid]==0 and not w.Rodents.dependent(a) and a.energy>=40:care_only[uid]=mini(10,ticks*5)
			continue
		var root_spent:=0
		if Profiles.get_profile(a).get("diet","")=="root_light":
			if Macro.root_intake(s,ledger,a,ticks*5):w.habitat_meals+=1;root_spent=ledger.last_supply_minutes
			if not Profiles.mobile(a):budgets[uid]=0;continue
		if w.Birds.dependent(a):
			budgets[uid]=0
			continue
		if Climate.rest_window(w,a,through) and not a.has("region_journey") and not a.has("bird_carry") and retreat.is_empty() and not ledger.Defense.relocation_due(ledger,a):
			# rest_window already excludes severe needs. Permit the same
			# ordinary meal/drink thresholds before they become emergencies,
			# but never spend the remaining rest time on elective work.
			if not Profiles.bird(a) or a.attached=="":
				if (Macro.HumanNPC.Brain.need_goal(a)=="" if g.species=="HUMAN" else a.hunger<30 and a.thirst<40):budgets[uid]=0;continue
				rest_only[uid]=true
		var remaining:int=maxi(0,ticks*5-root_spent)
		if not retreat.is_empty() and Macro.risk_retreat(s,ledger,a,ledger.pos(retreat.cell),remaining,"",retreat.uid):
			remaining=maxi(0,remaining-ledger.last_supply_minutes)
		if g.species=="HUMAN":
			remaining-=Macro.human_survival_work(s,ledger,a,remaining)
			if remaining<5:budgets[uid]=0;continue
		if a.attached!="":
			if a.hunger>=30 or a.thirst>=40 or a.has("bird_home"):
				var descent:=Macro.branch_depart(ledger,a,remaining)
				if descent<=0:budgets[uid]=0;continue
				remaining-=descent
			else:budgets[uid]=remaining;continue
		if Profiles.aquatic_resident(a) and Macro.Caves.RiverLife.coarse_enter(ledger,a,remaining,river_links,func(actor,goal):return Macro.stage_site(ledger,actor,goal,true)):
			budgets[uid]=0;continue
		if (Macro.More.water_food_due(ledger,a) if Profiles.aquatic_resident(a) else a.hunger>=30):hungry.append(uid)
		if a.thirst>=(30 if g.species=="HUMAN" else 40) and remaining>=5:thirsty.append(uid)
		budgets[uid]=remaining
	# Source ordering is a group decision, with finite stock debited per
	# recipient. No per-recipient route search, motion or native AI tick.
	var order:=supply_order(s,row,idx,w.habitat_records[hungry[0]]) if not hungry.is_empty() and not row.is_empty() else []
	var exhausted:Dictionary={}
	var specialist:Dictionary={}
	if not hungry.is_empty() and Profiles.get_profile(w.habitat_records[hungry[0]]).diet in ["mineral","charge","gas","waste","life_energy"]:
		specialist=Macro.specialist_pool(s,ledger,w.habitat_records[hungry[0]],idx,row)
	thirsty.sort_custom(func(x,y):return float(w.habitat_records[x].thirst)>float(w.habitat_records[y].thirst))
	hungry.sort_custom(func(x,y):return float(w.habitat_records[x].hunger)>float(w.habitat_records[y].hunger))
	var deferred_water:Array=[]
	var water_routes:Dictionary={}
	for uid in thirsty:
		var a:Dictionary=w.habitat_records[uid]
		if a.hunger>=30 and not Macro.FoodSearch.water_first(ledger,a):
			deferred_water.append(uid);continue
		var work:=Macro.water_work(s,ledger,a,idx,int(budgets[uid]),a.thirst>=75 and not Macro.Migration.ready(ledger,a))
		w.habitat_drinks+=int(work.drinks);budgets[uid]=maxi(0,int(budgets[uid])-int(work.minutes))
		if work.route:
			water_routes[uid]=true
			if a.has("region_journey"):
				ledger.event("regional_migration_reconsidered",uid,{"to":a.region_journey.to,"supply":"freshwater_route"});a.erase("region_journey")
	for uid in hungry:
		var a:Dictionary=w.habitat_records[uid]
		if not specialist.is_empty() and Macro.specialist_allocate(s,ledger,a,specialist,int(budgets[uid])):
			w.habitat_meals+=1;budgets[uid]=maxi(0,int(budgets[uid])-ledger.last_supply_minutes)
		if not (Macro.More.water_food_due(ledger,a) if Profiles.aquatic_resident(a) else a.hunger>=30):continue
		var fed:=false
		for rid in order:
			if int(budgets[uid])<5 or (fed and a.hunger<45):break
			if exhausted.has(rid):continue
			while int(budgets[uid])>=5 and (not fed or a.hunger>=45):
				var f:=Macro.food_row(s,a,s.resources[rid],true,true)
				if f.is_empty() or int(f.stock)<=0:
					exhausted[rid]=true;break
				# A member-specific rejection (e.g. berry cooldown) is
				# not evidence that the shared source has been exhausted.
				if not Macro.eat(s,a,row,idx,ledger,rid,true,f):break
				w.habitat_meals+=1;budgets[uid]=maxi(0,int(budgets[uid])-5);fed=true
		# Special diets use the existing dormant event owner only when a
		# genuine hunger deadline is reached, not individual native AI.
		# Specialist source choice is already shared above. Only the actual
		# predator/prey event materializes a selected pair.
		if a.hunger>=45 and not row.is_empty() and int(budgets[uid])>=15:
			var retry:int=a.get("bird_hunt_retry",0)
			if Macro.hunt(s,ledger,a,row,idx):w.habitat_meals+=1
			if int(a.get("bird_hunt_retry",0))!=retry:budgets[uid]=maxi(0,int(budgets[uid])-15)
	for uid in deferred_water:
		var a:Dictionary=w.habitat_records[uid]
		var work:=Macro.water_work(s,ledger,a,idx,int(budgets[uid]),a.thirst>=75 and not Macro.Migration.ready(ledger,a))
		w.habitat_drinks+=int(work.drinks);budgets[uid]=maxi(0,int(budgets[uid])-int(work.minutes))
		if work.route:
			water_routes[uid]=true
			if a.has("region_journey"):
				ledger.event("regional_migration_reconsidered",uid,{"to":a.region_journey.to,"supply":"freshwater_route"});a.erase("region_journey")
	# The native active jobs below require at least 5 (supply) or 2
	# (migration) minutes. Select the original ordered budget members once
	# without reconsidering hunger, hunting, species, danger or courtship.
	# Every ensuing work transaction only DEBITS this budget, so a member
	# rejected here cannot become newly eligible before migration finishes.
	var work_ids:Array=Kernel.paid_work_ids(budgets,2)
	# Depleted habitat relocation is an exceptional paid event, not a native AI loop.
	var fast_guards:bool=w.get_meta("habitat_guard_pruning",true)
	if cave_id=="":
		for uid in work_ids:
			var a:Dictionary=w.habitat_records[uid]
			if water_routes.has(uid) or fast_guards and (int(budgets.get(uid,0))<5 or not a.alive or a.is_egg or a.hp<=0):continue
			if not a.alive or a.is_egg or a.hp<=0 or (a.has("region_journey") and ((a.thirst<75 and a.hunger<75) or Macro.Migration.ready(ledger,a))) or ((not fast_guards or a.hunger<75 and a.thirst<75) and w.Tribes.on_duty(w,uid) and a.hunger<75 and a.thirst<75) or int(budgets.get(uid,0))<5:continue
			var foraging_due:bool=Macro.More.water_food_due(ledger,a) if Profiles.aquatic_resident(a) else a.hunger>=45
			if not foraging_due and a.thirst<55:continue
			if a.thirst>=55 and Macro.drink_neighbor(s,ledger,a,int(budgets[uid]),idx):
				w.habitat_drinks+=1;budgets[uid]=maxi(0,int(budgets[uid])-ledger.last_supply_minutes)
			while foraging_due and int(budgets[uid])>=5 and Macro.forage_neighbor(s,ledger,a,idx,int(budgets[uid])):
				w.habitat_meals+=1;budgets[uid]=maxi(0,int(budgets[uid])-ledger.last_supply_minutes)
				foraging_due=Macro.More.water_food_due(ledger,a) if Profiles.aquatic_resident(a) else false
				if a.has("region_journey") and a.hunger<55 and a.thirst<60 and Macro.Migration.climate_advantage(ledger,a,a.region_journey.to)<1.0:
					ledger.event("regional_migration_reconsidered",a.uid,{"to":a.region_journey.to,"supply":"local_food"});a.erase("region_journey")
			var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
			var sought:=Macro.seek_supply(s,ledger,a,idx,int(budgets[uid]))
			w.perf_add("habitat_seek_supply",stamp)
			if sought:
				budgets[uid]=maxi(0,int(budgets[uid])-ledger.last_supply_minutes)
				if ledger.last_supply_water:
					water_routes[uid]=true
					if a.has("region_journey"):
						ledger.event("regional_migration_reconsidered",a.uid,{"to":a.region_journey.to,"supply":"freshwater_route"});a.erase("region_journey")
	for uid in rest_only:
		if budgets.has(uid):budgets[uid]=0
	if cave_id=="" and not Macro.Space.waiting_eggs(ledger).is_empty():
		for uid in budgets:
			if water_routes.has(uid) or int(budgets.get(uid,0))<5:continue
			var a:Dictionary=w.habitat_records[uid]
			budgets[uid]=maxi(0,int(budgets[uid])-Macro.stage_yield(s,ledger,a,int(budgets[uid])))
	var destination:=""
	if cave_id=="" and w.get_meta("regional_migration_enabled",false):
		var departures:Array=[]
		for uid in work_ids:
			var a:Dictionary=w.habitat_records[uid]
			if not a.alive or a.is_egg or a.hp<=0 or a.attached!="" or a.has("underground") or int(budgets.get(uid,0))<2:continue
			# Keep the existing membership transaction boundary until the
			# detached cross-region preflight is proven for urgent departures.
			if w.Tribes.group_of(w,uid)!="":continue
			if not water_routes.has(uid) and Macro.departure_due(ledger,a):departures.append(uid)
		departures.sort_custom(func(x,y):return w.habitat_records[x].has("region_journey") and not w.habitat_records[y].has("region_journey"))
		for uid in departures:
			var a:Dictionary=w.habitat_records[uid]
			var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
			var migrated:=Macro.migrate(s,ledger,a,int(budgets[uid]),destination)
			w.perf_add("habitat_migrate",stamp)
			if migrated:
				budgets[uid]=0
				if a.has("region_journey") and destination=="":destination=a.region_journey.to
		if destination!="" and departures.size()>1:ledger.event("remote_habitat_migration_wave",departures[0],{"habitat":key,"target":destination,"candidates":departures.size()})
	for uid in g.ids:
		var a:Dictionary=w.habitat_records[uid]
		if not a.alive or a.is_egg or a.hp<=0:continue
		if Profiles.larva_ready(a) and a.attached=="" and int(budgets.get(uid,0))>=5:Macro.pupate(ledger,a,int(budgets[uid]))
		Macro.evolve_adult(ledger,a);Macro.Waste.deposit(ledger,a);Macro.Vitals.recover(ledger,a);Macro.Needs.normalize(a)
	# Births use the original dormant genetics, reproductive probability
	# and actual placement owner, only at the demographic deadline.
	if shared.is_empty():Macro.retry_stages(ledger)
	if ticks*5>=5 and not row.is_empty() and (cave_id=="" or ticks*5>=20):
		var subset:=idx.duplicate(false);subset.groups={key:row}
		var region:String=str(w.get_meta("region_id",Macro.Atlas.ANCHOR))
		if cave_id!="":
			w.habitat_births+=Macro.breed_special(s,ledger,region,subset,budgets,ticks*5)
			if shared.is_empty():
				budgets.merge(care_only,false)
				for uid in care_only:budgets[uid]=care_only[uid]
				w.habitat_meals+=Macro.cave_nursery_provision(s,ledger,row,budgets)
				for uid in care_only:budgets[uid]=0
				Macro.cave_group_work(s,ledger,row,budgets)
			else:
				if not shared.has("nurseries"):shared.nurseries={}
				if not shared.nurseries.has(cave_id):shared.nurseries[cave_id]={"ids":[],"cave":cave_id,"budgets":{},"care_only":{}}
				var nursery:Dictionary=shared.nurseries[cave_id]
				nursery.ids.append_array(row.ids);nursery.budgets.merge(budgets,true)
				nursery.care_only.merge(care_only,true)
		else:
			if shared.is_empty():
				w.habitat_births+=Macro.breed(s,ledger,region,subset,ticks*5,budgets)
			else:
				if not shared.has("breed_groups"):shared.breed_groups={};shared.breed_budgets={}
				shared.breed_groups[key]=row;shared.breed_budgets.merge(budgets,true)
			if Profiles.bird({"species_id":g.species}):
				if shared.is_empty():w.habitat_births+=Macro.breed_special(s,ledger,region,subset,budgets,ticks*5)
				else:
					if not shared.has("bird_groups"):shared.bird_groups={}
					shared.bird_groups[key]=row
				if shared.is_empty():
					w.habitat_meals+=Macro.bird_provision(s,ledger,budgets,row.ids)
				else:
					if not shared.has("bird_care"):shared.bird_care={"ids":[],"budgets":{}}
					shared.bird_care.ids.append_array(row.ids);shared.bird_care.budgets.merge(budgets,true)
	if not shared.is_empty() and w.minute%60==0 and cave_id=="" and not Profiles.bird({"species_id":g.species}):
		if not shared.has("social_budgets"):shared.social_budgets={}
		shared.social_budgets.merge(budgets,true)
	if not shared.is_empty() and g.species=="HUMAN" and cave_id=="":
		if not shared.has("human_budgets"):shared.human_budgets={}
		shared.human_budgets.merge(budgets,true)
	if shared.is_empty():Macro.Meat.decay(ledger)
	w.next_uid=int(s.next_uid);w.ambient_energy=ledger.ambient_energy;w.ambient_minute=ledger.ambient_minute
	if Profiles.bird({"species_id":g.species}) and int(g.get("interval",INTERVAL))==INTERVAL:
		var ready:Dictionary={}
		for uid in g.ids:
			var a:Dictionary=w.habitat_records[uid]
			if a.alive and not a.is_egg and Macro.Courtship.ready(ledger,a) and not w.Birds.dependent(a):ready[a.gender]=true
		if ready.has("MALE") and ready.has("FEMALE"):g.interval=BIRD_INTERVAL
	g.base=through;arm_deadline(w,key,through+int(g.get("interval",INTERVAL)));w.habitat_group_events+=1;w.habitat_record_updates+=g.ids.size()
	# A movement/evolution event changes group membership; don't arm a
	# stale group until it has been reindexed.
	if g.ids.keys().all(func(uid):return sector_key(w,w.habitat_records[uid])==key):next_quiet(w,key,rate)

static func reindex(w,changed:Variant=null)->void:
	# Life events may change species, location or add a new egg. Keep the
	# canonical record, and merge only clocks that have the same base.
	for uid in (w.habitat_records.keys() if changed==null else changed):
		if not w.habitat_records.has(uid):continue
		var a:Dictionary=w.habitat_records[uid];var key:=sector_key(w,a)
		var path:Dictionary=w.journey_paths.get(uid,{})
		if not path.is_empty() and (not a.alive or path.get("action")=="remote_migration" and not a.has("region_journey") or path.get("action")=="remote_water" and a.thirst<40 or path.get("action")=="remote_food" and a.hunger<30):w.journey_paths.erase(uid)
		var prior:String=w.habitat_member_keys.get(uid,"")
		var medical:=medical_due(a)
		var native_goal:=Macro.HumanNPC.native_goal(a,w.trainers)
		if prior!="" and int(w.habitat_groups[prior].base)!=w.minute:
			if medical or native_goal:
				var pending:Dictionary=w.habitat_groups[prior]
				# The old biological prefix still belongs to this group. Do
				# not publish the body before it is settled; shorten the deadline.
				arm_deadline(w,prior,mini(int(pending.due),w.minute+5))
			continue
		var departure:bool=native_goal or (a.has("region_journey") and Macro.Migration.ready(w,a))
		if prior==key and (a.attached=="" or attachment_owned(w,a)) and far_record(w,a) and not departure and not medical:continue
		if prior!="":
			var old:Dictionary=w.habitat_groups[prior]
			old.ids.erase(uid);w.habitat_member_keys.erase(uid)
			if old.ids.is_empty():disarm_deadline(w,prior);w.habitat_groups.erase(prior);w.habitat_group_rows.erase(prior)
		if medical or departure or (a.attached!="" and not attachment_owned(w,a)) or not far_record(w,a) or (w.habitat_groups.has(key) and int(w.habitat_groups[key].base)!=w.minute):
			# Already settled this interval; publish only after the current
			# detailed biological pass has finished.
			w.habitat_pending_wake[uid]=true
			continue
		if not w.habitat_groups.has(key):w.habitat_groups[key]={"ids":{},"base":w.minute,"due":w.minute+interval(w,a),"anchor":Macro.sector(w.pos(a.cell)),"species":a.species_id,"interval":interval(w,a)}
		w.habitat_groups[key].ids[uid]=true;w.habitat_member_keys[uid]=key
		w.habitat_groups[key].erase("quiet_until");w.habitat_groups[key].erase("population");w.habitat_groups[key].erase("lifecycle_due");w.habitat_groups[key].erase("pair_possible");arm_deadline(w,key,w.minute+int(w.habitat_groups[key].get("interval",INTERVAL)))
		plan_egg_hatch(w,key)

static func publish_pending(w)->void:
	if w.habitat_pending_wake.is_empty():return
	var tribe_wakes:Array=[]
	for tribe in w.tribes.values():
		if not tribe.members.keys().any(func(uid):return w.habitat_pending_wake.has(uid)):continue
		for uid in tribe.members:
			var key:String=w.habitat_member_keys.get(uid,"")
			if key!="":tribe_wakes.append(key)
	for uid in w.habitat_pending_wake:
		if w.habitat_records.has(uid):
			w.journey_paths.erase(uid)
			w.habitat_records[uid].erase("cohort_pair");w.animals[uid]=w.habitat_records[uid];w.habitat_records.erase(uid);w.habitat_wakes+=1
	if not w.habitat_pending_wake.is_empty():w.motion_index_cache.clear()
	w.habitat_pending_wake.clear()
	if not tribe_wakes.is_empty():wake_groups(w,tribe_wakes)

static func finish_nurseries(w,shared:Dictionary)->void:
	if shared.has("bird_care"):w.habitat_meals+=Macro.bird_provision(shared.s,shared.ledger,shared.bird_care.budgets,shared.bird_care.ids)
	for nursery in shared.get("nurseries",{}).values():
		for uid in nursery.care_only:nursery.budgets[uid]=nursery.care_only[uid]
		w.habitat_meals+=Macro.cave_nursery_provision(shared.s,shared.ledger,nursery,nursery.budgets)
		for uid in nursery.care_only:nursery.budgets[uid]=0
		Macro.cave_group_work(shared.s,shared.ledger,nursery,nursery.budgets)

# A family rendezvous may cross adjacent habitat sectors. Process an
# entire family together, but yield between independent families. Stock
# scans are scoped to the same committed biological minute and demand is
# refreshed on every genuine birth. No time or birth gate is skipped.
static func family_batches(groups:Dictionary,ledger)->Array:
	var by_family:Dictionary={}
	for key in groups:
		var g:Dictionary=groups[key]
		var species:String=g.get("species","")
		if species=="" and not g.ids.is_empty():species=ledger.animals[g.ids[0]].species_id
		var family:String=Profiles.get_profile({"species_id":species}).get("tribe_family",species)
		if not by_family.has(family):by_family[family]={}
		by_family[family][key]=g
	return by_family.values()

static func advance(w)->bool:
	if w.habitat_phase.is_empty():
		if w.habitat_records.is_empty():
			w.task_calendar.clear_phase("habitat");w.habitat_hourly_groups.clear();w.habitat_group_rows.clear();return true
		var selected:Dictionary={}
		if w.habitat_dispatch_enabled:
			selected=w.task_calendar.due("habitat",w.minute)
		# Hourly social governance and pair admission are real independent
		# events. Non-hourly dispatch does not examine any idle group.
		if not w.habitat_dispatch_enabled:
			w.habitat_dispatch_scans+=1
			for key in w.habitat_groups:
				w.habitat_deadline_visits+=1
				var g:Dictionary=w.habitat_groups[key]
				var social_due:bool=w.minute%60==0 and Macro.Tribes.POLICY.has(Macro.Tribes.family({"species_id":g.species}))
				var pair_due:bool=w.minute%60==0 and g.has("quiet_until") and not Profiles.bird({"species_id":g.species}) and not Profiles.rodent({"species_id":g.species}) and g.ids.keys().any(func(uid):return Macro.Courtship.ready(w,w.habitat_records[uid]))
				if int(g.due)<=w.minute or social_due or pair_due:selected[key]=true
		elif w.minute%60==0:
			w.habitat_dispatch_scans+=1
			for key in w.habitat_hourly_groups:
				w.habitat_deadline_visits+=1
				var g:Dictionary=w.habitat_groups[key]
				var social_due:bool=Macro.Tribes.POLICY.has(Macro.Tribes.family({"species_id":g.species}))
				var pair_due:bool=g.has("quiet_until") and not Profiles.bird({"species_id":g.species}) and not Profiles.rodent({"species_id":g.species}) and g.ids.keys().any(func(uid):return Macro.Courtship.ready(w,w.habitat_records[uid]))
				if social_due or pair_due:selected[key]=true
		if selected.is_empty():
			if w.habitat_dispatch_enabled:w.habitat_dispatch_skips+=1
			return true
		var due:Array=selected.keys()
		if due.is_empty():return true
		due.sort();var s:=ledger_state(w);var ledger:=Macro.Ledger.new(s,str(w.get_meta("region_id",Macro.Atlas.ANCHOR)),w);ledger.rng=w.rng;ledger.individual=w.individual
		w.habitat_phase={"due":due,"cursor":0,"shared":{"s":s,"ledger":ledger,"idx":event_index(w,s),"changed":{}}}
	var phase:Dictionary=w.habitat_phase
	if int(phase.cursor)<phase.due.size():
		var key:String=phase.due[int(phase.cursor)];phase.cursor+=1
		settle_group(w,key,w.minute,phase.shared)
		return false
	if not phase.has("stage_retry"):
		phase.stage_retry=true
		Macro.retry_stages(phase.shared.ledger)
	if not phase.has("birth_stage") and not phase.shared.has("bird_groups") and not phase.shared.has("bird_care") and not phase.shared.has("nurseries") and not phase.shared.has("breed_groups"):phase.birth_stage=3
	if not phase.has("birth_stage"):
		phase.birth_stage=0
		phase.bird_batches=family_batches(phase.shared.get("bird_groups",{}),phase.shared.ledger)
		phase.land_batches=family_batches(phase.shared.get("breed_groups",{}),phase.shared.ledger)
		phase.birth_cursor=0
		return false
	var region:String=str(w.get_meta("region_id",Macro.Atlas.ANCHOR))
	if phase.birth_stage==0:
		if phase.birth_cursor<phase.bird_batches.size():
			var birds:Dictionary=phase.shared.idx.duplicate(false);birds.groups=phase.bird_batches[phase.birth_cursor]
			phase.birth_cursor+=1
			w.habitat_births+=Macro.breed_special(phase.shared.s,phase.shared.ledger,region,birds,phase.shared.bird_care.budgets,BIRD_INTERVAL)
			w.next_uid=int(phase.shared.s.next_uid)
			return false
		if phase.shared.has("bird_care"):
			for uid in phase.shared.bird_care.budgets:phase.shared.changed[uid]=true
		phase.birth_stage=1
		return false
	if phase.birth_stage==1:
		finish_nurseries(w,phase.shared)
		phase.birth_stage=2;phase.birth_cursor=0
		return false
	if phase.birth_stage==2:
		if phase.birth_cursor<phase.land_batches.size():
			var encounter:Dictionary=phase.shared.idx.duplicate(false);encounter.groups=phase.land_batches[phase.birth_cursor]
			phase.birth_cursor+=1
			var stamp:=Time.get_ticks_usec() if w.perf_collect else 0
			w.habitat_births+=Macro.breed(phase.shared.s,phase.shared.ledger,region,encounter,INTERVAL,phase.shared.breed_budgets)
			w.perf_add("habitat_breed",stamp)
			w.next_uid=int(phase.shared.s.next_uid)
			return false
		phase.birth_stage=3
		if phase.shared.has("breed_groups"):
			var budget:Dictionary=phase.shared.breed_budgets
			var social:Dictionary=phase.shared.get("social_budgets",{})
			for uid in social:
				if budget.has(uid):social[uid]=mini(int(social[uid]),int(budget[uid]))
			for uid in budget:
				var a:Dictionary=w.habitat_records.get(uid,{})
				if not a.has("cohort_pair") and int(a.get("breed_attempt_until",0))!=w.minute+360:continue
				var group:String=w.habitat_member_keys.get(uid,"")
				if w.habitat_groups.has(group):
					var g:Dictionary=w.habitat_groups[group]
					g.erase("quiet_until");g.erase("population");arm_deadline(w,group,w.minute+int(g.get("interval",INTERVAL)))
		return false
	if phase.birth_stage==3 and w.minute%60==0:
		# Bird nursery/feeding budgets are authoritative. Only their real
		# remainder joins ordinary social governance, never a fresh budget.
		var social:Dictionary=phase.shared.get("social_budgets",{})
		for uid in phase.shared.get("bird_care",{}).get("budgets",{}):
			var available:int=phase.shared.bird_care.budgets[uid]
			available=mini(available,int(phase.shared.get("breed_budgets",{}).get(uid,available)))
			social[uid]=maxi(0,available)
		phase.shared.social_budgets=social
		Macro.Tribes.cohort_tick(phase.shared.ledger,social)
		w.next_tribe=phase.shared.ledger.next_tribe
		phase.birth_stage=4
		return false
	if phase.birth_stage==3:phase.birth_stage=4
	if phase.birth_stage==4:
		phase.birth_stage=5
		if w.minute%60==0 and w.minute%Macro.Tribes.Strategy.INTERVAL==0:
			var strategic_budgets:Dictionary=phase.shared.get("breed_budgets",{}).duplicate()
			for uid in phase.shared.get("social_budgets",{}):
				strategic_budgets[uid]=mini(int(strategic_budgets.get(uid,phase.shared.social_budgets[uid])),int(phase.shared.social_budgets[uid]))
			for uid in phase.shared.get("bird_care",{}).get("budgets",{}):
				strategic_budgets[uid]=mini(int(strategic_budgets.get(uid,phase.shared.bird_care.budgets[uid])),int(phase.shared.bird_care.budgets[uid]))
			for nursery in phase.shared.get("nurseries",{}).values():strategic_budgets.merge(nursery.budgets,true)
			Macro.strategic_work(phase.shared.s,phase.shared.ledger,strategic_budgets)
			return false
	if phase.birth_stage==5 and phase.shared.has("human_budgets"):
		phase.birth_stage=6
		var work:Dictionary=phase.shared.human_budgets
		for uid in work:
			work[uid]=mini(int(work[uid]),mini(int(phase.shared.get("breed_budgets",{}).get(uid,work[uid])),int(phase.shared.get("social_budgets",{}).get(uid,work[uid]))))
		Macro.human_settlement_work(phase.shared.s,phase.shared.ledger,work)
		w.next_uid=int(phase.shared.s.next_uid)
		return false
	Macro.Meat.decay(phase.shared.ledger)
	var changed:Dictionary=phase.shared.changed
	for uid in phase.shared.ledger.spawned_ids:changed[uid]=true
	reindex(w,changed.keys());w.habitat_phase.clear()
	return true

static func focus(w)->void:
	var scope:=interaction_scope(w)
	var safe:bool=not scope.global
	var token:Array=[w.get_meta("habitat_owner_enabled",false),w.get_meta("lod_motion_focus",Vector2i(-1,-1)),w.get_meta("lod_motion_radius",32),w.player_obstacle,w.cave_player.get("cave",""),w.get_meta("lod_cave_focus",""),scope,w.minute if not scope.ids.is_empty() else -1]
	if token==w.habitat_focus_token:return
	w.habitat_focus_token=token
	var wakes:Array=[]
	for key in w.habitat_groups.keys():
		if not w.habitat_groups.has(key):continue
		var g:Dictionary=w.habitat_groups[key]
		if token[0] and safe and g.ids.keys().all(func(uid):return far_record(w,w.habitat_records[uid]) and not interaction_reserved(w,w.habitat_records[uid],scope)):continue
		wakes.append(key)
	wake_groups(w,wakes)
	if token[0] and safe:admit(w,scope)

static func wake_group(w,key:String)->void:
	var keys:Array=[key]
	if key.begins_with("cave:"):
		var prefix:=key.substr(0,key.rfind(":")+1)
		keys=w.habitat_groups.keys().filter(func(k):return str(k).begins_with(prefix))
	wake_groups(w,keys)

static func wake_groups(w,keys:Array)->void:
	if keys.is_empty():return
	var selected:Dictionary={}
	for key in keys:
		if w.habitat_groups.has(key):selected[key]=true
	var changed:=true
	while changed:
		changed=false
		for tribe in w.tribes.values():
			if not tribe.members.keys().any(func(uid):return selected.has(w.habitat_member_keys.get(uid,""))):continue
			for uid in tribe.members:
				var key:String=w.habitat_member_keys.get(uid,"")
				if key!="" and not selected.has(key):selected[key]=true;changed=true
		for a in w.habitat_records.values():
			if not care_child(w,a):continue
			var family:Array=[a.uid]+a.parents
			if a.attached!="" and w.resources.has(a.attached):family.append_array(w.resources[a.attached].occupants)
			if not family.any(func(uid):return selected.has(w.habitat_member_keys.get(uid,""))):continue
			for uid in family:
				var key:String=w.habitat_member_keys.get(uid,"")
				if key!="" and not selected.has(key):selected[key]=true;changed=true
		for key in selected.keys():
			if not str(key).begins_with("cave:"):continue
			var prefix:String=str(key).substr(0,str(key).rfind(":")+1)
			for other in w.habitat_groups:
				if str(other).begins_with(prefix) and not selected.has(other):selected[other]=true;changed=true
	keys=selected.keys()
	if keys.is_empty():return
	var s:=ledger_state(w);var ledger:=Macro.Ledger.new(s,str(w.get_meta("region_id",Macro.Atlas.ANCHOR)),w);ledger.rng=w.rng;ledger.individual=w.individual
	var shared:Dictionary={"s":s,"ledger":ledger,"idx":event_index(w,s),"changed":{}}
	keys.sort()
	for key in keys:
		if not w.habitat_groups.has(key):continue
		var g:Dictionary=w.habitat_groups[key]
		if g.has("quiet_until") and int(g.quiet_until)>w.minute:
			var rate:=Kernel.rates(g.species,w.need_factor())
			for uid in g.ids:project_quiet(w,w.habitat_records[uid],g,w.minute,rate)
			g.base=w.minute
		else:settle_group(w,key,w.minute,shared)
	finish_nurseries(w,shared)
	Macro.Meat.decay(ledger)
	for key in keys:
		if not w.habitat_groups.has(key):continue
		var g:Dictionary=w.habitat_groups[key]
		if key.begins_with("cave:"):
			var cid:String=key.substr(5,key.rfind(":")-5)
			if w.caves.has(cid):w.caves[cid].erase("cohort_care")
		for uid in g.ids:
			var a:Dictionary=w.habitat_records[uid]
			w.journey_paths.erase(uid)
			a.erase("cohort_pair");w.animals[uid]=a;w.habitat_records.erase(uid);w.habitat_member_keys.erase(uid);w.habitat_wakes+=1
		disarm_deadline(w,key);w.habitat_groups.erase(key);w.habitat_group_rows.erase(key)
	w.motion_index_cache.clear();w.biological_admission_rows.clear()
	reindex(w);publish_pending(w)

static func snapshot_records(w,records:Dictionary)->void:
	for key in w.habitat_groups:
		var g:Dictionary=w.habitat_groups[key];var ticks:=int((w.minute-int(g.base))/5);var rate:=Kernel.rates(g.species,w.need_factor())
		for uid in g.ids:
			var a:Dictionary=w.habitat_records[uid].duplicate(true)
			if g.has("quiet_until"):project_quiet(w,a,g,w.minute,rate)
			else:basal(w,a,ticks,rate)
			if a.is_egg:a.egg_steps=w.individual.remaining_egg_steps(a)
			records[uid]=a
	for uid in w.habitat_pending_wake:
		if w.habitat_records.has(uid):records[uid]=w.habitat_records[uid].duplicate(true)
