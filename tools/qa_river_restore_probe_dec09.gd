extends "res://runtime/ecology/caterpie_world.gd"
func restore(s:Variant,materialize:bool=true) -> bool:
	if not s is Dictionary or not Combat.integral(s.get("schema")) or int(s.schema) not in [1,2,3,4]: print("RESTORE_PROBE_FAIL 3013");return false
	if str(s.get("test_profile",""))!=(("kanto_large_v3" if expanded_formal_kanto else "kanto_large_v2") if kanto_test_profile else ""): print("RESTORE_PROBE_FAIL 3014");return false
	if expanded_formal_kanto and not HomeRanges.valid(self,s.get("home_ranges",{}),int(s.get("minute",0))): print("RESTORE_PROBE_FAIL 3015");return false
	if not individual.load_family(kanto_test_profile): print("RESTORE_PROBE_FAIL 3016");return false
	if kanto_test_profile and kanto_catalog.is_empty():
		var parsed:Variant=Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
		if not parsed is Dictionary or not parsed.get("native_evolution_edges") is Array: print("RESTORE_PROBE_FAIL 3019");return false
		kanto_catalog=parsed.duplicate(true)
	if rodent_family_enabled and (not caves_enabled or (not kanto_test_profile and not individual.load_rodents())): print("RESTORE_PROBE_FAIL 3021");return false
	var size_mode:Variant=s.get("size_variation_enabled",false)
	if not size_mode is bool or (size_mode and not spatial_motion_enabled): print("RESTORE_PROBE_FAIL 3023");return false
	var rt_mode:Variant=s.get("realtime_combat_enabled",false)
	if not rt_mode is bool or (rt_mode and (not size_mode or not realtime_combat_enabled or not Combat.integral(s.get("rt_subtick")) or s.rt_subtick<0)): print("RESTORE_PROBE_FAIL 3025");return false
	var ground_mode:Variant=s.get("continuous_ground_enabled",false)
	if not ground_mode is bool or (ground_mode and (not rt_mode or not continuous_ground_enabled)): print("RESTORE_PROBE_FAIL 3027");return false
	var space_mode:Variant=s.get("continuous_space_enabled",false)
	if not space_mode is bool or (space_mode and (not ground_mode or not continuous_space_enabled)): print("RESTORE_PROBE_FAIL 3029");return false
	if rt_mode and s.rt_subtick>=(CONTINUOUS_CLOCK_STEPS if space_mode else 48): print("RESTORE_PROBE_FAIL 3030");return false
	var restored_segments:Dictionary={}
	if rt_mode:
		if not s.get("rt_segments") is Dictionary or not Combat.integral(s.get("minute")): print("RESTORE_PROBE_FAIL 3033");return false
		for uid in s.rt_segments:
			var seg:Variant=s.rt_segments[uid]
			if not s.get("animals",{}) is Dictionary or not s.animals.has(uid) or not seg is Dictionary or seg.get("minute")!=s.minute: print("RESTORE_PROBE_FAIL 3036");return false
			for field in ["from","to"]:
				if not seg.get(field) is Array or seg[field].size()!=3: print("RESTORE_PROBE_FAIL 3038");return false
				for n in seg[field]:
					if not (n is float or n is int) or not is_finite(float(n)) or n< -96.0 or n>maxf(map_width,map_height)*32.0+96.0: print("RESTORE_PROBE_FAIL 3040");return false
			var f:=Vector3(seg.from[0],seg.from[1],seg.from[2]); var t:=Vector3(seg.to[0],seg.to[1],seg.to[2])
			if f.distance_to(t)>256.0 or f.z<0.0 or t.z<0.0: print("RESTORE_PROBE_FAIL 3042");return false
			restored_segments[uid]={"minute":int(s.minute),"from":f,"to":t}
	var legacy:bool=int(s.schema)==1
	var old_vitals:bool=int(s.schema)<4
	for k in ["resources","animals","water_cells","totals"]:
		if not s.get(k) is Dictionary: print("RESTORE_PROBE_FAIL 3047");return false
	if not s.get("events") is Array or not s.get("rng_seed") is String or not s.get("rng_state") is String: print("RESTORE_PROBE_FAIL 3048");return false
	if not s.rng_seed.is_valid_int() or not s.rng_state.is_valid_int() or int(s.get("minute",-1))<0 or int(s.get("next_uid",0))<1: print("RESTORE_PROBE_FAIL 3049");return false
	var occupied:Dictionary={}
	# Detached, restore-local ThingGrid: identical solid predicate, never live terrain.
	var saved_solids:Variant=null
	if get_meta("exact_restore_solid_index",true):
		for candidate in s.animals.values():
			if candidate is Dictionary and (candidate.has("rt_walk") or candidate.has("rt_air") or candidate.has("rt_space")):
				saved_solids={};break
	for id in s.resources:
		var r:Dictionary=s.resources[id]
		if r.get("id")!=id or (r.get("kind") not in ["tree","flower","water","grass","shrub","dust","leaf","seed","rock","berry"] and r.get("kind") not in Entities.More.KINDS and r.get("kind") not in Entities.Next.KINDS) or not r.get("cell") is Array or r.cell.size()!=2 or not inside(pos(r.cell)) or int(r.stock)<0 or int(r.stock)>int(r.capacity) or not r.get("occupants") is Array: print("RESTORE_PROBE_FAIL 3059");return false
		if r.kind in ["grass","shrub","dust","leaf"] and (not s.resources.has(r.get("source")) or s.resources[r.source].kind!="tree" or (r.capacity!=1 and not (environment_enabled and r.has("environment") and r.kind in ["grass","shrub"])) or not r.occupants.is_empty()): print("RESTORE_PROBE_FAIL 3060");return false
		if r.occupants.size()>Entities.tree_slots(r) or (r.kind=="rock" and not environment_enabled): print("RESTORE_PROBE_FAIL 3061");return false
		if saved_solids is Dictionary and r.kind not in ["water","leaf"] and Entities.solid(r):saved_solids[pos(r.cell)]=true
		if not Nests.valid(r,s.animals,int(s.minute)): print("RESTORE_PROBE_FAIL 3063");return false
		for uid in r.occupants:
			if occupied.has(uid) or not s.animals.has(uid) or s.animals[uid].get("attached")!=id: print("RESTORE_PROBE_FAIL 3065");return false
			occupied[uid]=id
	if not Entities.valid(self,s.resources,s.get("soil",{}),environment_enabled,int(s.minute),bool(s.totals.get("environment039",false)),s.water_cells): print("RESTORE_PROBE_FAIL 3067");return false
	if not Entities.Basins.valid(self,s.resources,s.water_cells,bool(s.totals.get("regional_water_v2",false))):print("RESTORE_PROBE_FAIL 3068");return false
	if not Entities.Basins.conserved(self,s.resources,s.animals,s.get("caves",{}),s.totals,s.water_cells):print("RESTORE_PROBE_FAIL 3069");return false
	if not AmbientTransport.valid(self,s.get("ambient_energy",{}),s.totals,s.get("soil",{}),s.water_cells,environment_enabled,s.get("ambient_minute",-1),int(s.minute),s.events,s.resources,s.get("caves",{})): print("RESTORE_PROBE_FAIL 3070");return false
	if not Entities.More.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get("soil",{})): print("RESTORE_PROBE_FAIL 3071");return false
	if not Entities.Next.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get("soil",{}),s.get("caves",{})): print("RESTORE_PROBE_FAIL 3072");return false
	var migrated:Dictionary={}
	var relationship_ids:Dictionary=s.animals.duplicate()
	if not s.get("population_retired",{}) is Dictionary:print("RESTORE_PROBE_FAIL 3075");return false
	relationship_ids.merge(s.get("population_retired",{}),false)
	if has_meta("region_id"):relationship_ids.merge(get_meta("regional_known_ids",{}),false)
	var max_uid:=0
	for id in s.animals:
		var a:Dictionary=s.animals[id]
		if not id is String or not id.begins_with("wild:caterpie:") or not id.get_slice(":",2).is_valid_int(): print("RESTORE_PROBE_FAIL 3081");return false
		var numeric_id:=int(id.get_slice(":",2))
		if numeric_id<1 or id!="wild:caterpie:%06d"%numeric_id: print("RESTORE_PROBE_FAIL 3083");return false
		if not has_meta("region_id") or RegionalMigration.Atlas.uid_origin(id)==str(get_meta("region_id")):max_uid=maxi(max_uid,numeric_id)
		if a.get("uid")!=id or a.get("species" if legacy else "species_id") not in SPECIES or not a.get("cell") is Array or a.cell.size()!=2 or not inside(pos(a.cell)): print("RESTORE_PROBE_FAIL 3085");return false
		if expanded_formal_kanto and a.get("species_id","") in KantoTrialMap.RETIRED_SPECIES: print("RESTORE_PROBE_FAIL 3086");return false
		if Profiles.rodent({"species_id":a.get("species" if legacy else "species_id")}) and not rodent_family_enabled: print("RESTORE_PROBE_FAIL 3087");return false
		if not str(a.get("attached","")).is_empty() and not occupied.has(id): print("RESTORE_PROBE_FAIL 3088");return false
		if not a.get("alive") is bool or not a.get("egg" if legacy else "is_egg") is bool: print("RESTORE_PROBE_FAIL 3089");return false
		for k in ["hunger","thirst","energy","reserve"]:
			if not Vitals.bounded(a.get(k),0,100): print("RESTORE_PROBE_FAIL 3091");return false
		if old_vitals and not Vitals.bounded(a.get("health"),0,100): print("RESTORE_PROBE_FAIL 3092");return false
		if not old_vitals and (a.has("health") or a.has("battle_stamina") or a.has("enjoyment")): print("RESTORE_PROBE_FAIL 3093");return false
		for k in ["entertainment","social"]:
			if a.has(k) and (not (a[k] is int or a[k] is float) or not is_finite(float(a[k])) or float(a[k])<0 or float(a[k])>100): print("RESTORE_PROBE_FAIL 3095");return false
		if a.has("friends"):
			if not legacy: print("RESTORE_PROBE_FAIL 3097");return false
			if not a.friends is Dictionary: print("RESTORE_PROBE_FAIL 3098");return false
			for friend in a.friends:
				if friend==id or not s.animals.has(friend) or not (a.friends[friend] is int or a.friends[friend] is float) or a.friends[friend]<0 or a.friends[friend]>100: print("RESTORE_PROBE_FAIL 3100");return false
		if a.has("play_partner"):
			if not a.play_partner is String: print("RESTORE_PROBE_FAIL 3102");return false
			if a.play_partner!="" and (a.play_partner==id or not s.animals.has(a.play_partner) or s.animals[a.play_partner].get("play_partner")!=id): print("RESTORE_PROBE_FAIL 3103");return false
		if a.has("play_minutes") and (not (a.play_minutes is int or a.play_minutes is float) or a.play_minutes!=floor(float(a.play_minutes)) or int(a.play_minutes) not in [0,5,10,15]): print("RESTORE_PROBE_FAIL 3104");return false
		var converted:=individual.migrate(a,legacy)
		if converted.is_empty(): print("RESTORE_PROBE_FAIL 3106");return false
		if old_vitals:
			if a.has("battle_stamina") and not rt_mode: print("RESTORE_PROBE_FAIL 3108");return false
			if not Realtime.Stamina.migrate(converted): print("RESTORE_PROBE_FAIL 3109");return false
		if not Vitals.valid(converted,int(s.minute)): print("RESTORE_PROBE_FAIL 3110");return false
		if converted.has("size_value") and not size_mode: print("RESTORE_PROBE_FAIL 3111");return false
		if legacy:
			converted.origin="ecology_lab"; converted.birth_cell=[]
			Needs.defaults(converted)
			Social.defaults(converted)
		else:
			for k in ["entertainment","social","play_partner","play_minutes","relationships","memories","origin","birth_cell"]:
				if not converted.has(k): print("RESTORE_PROBE_FAIL 3118");return false
		if not Birds.valid(self,converted,s.animals,s.resources,int(s.minute)): print("RESTORE_PROBE_FAIL 3119");return false
		if not Materials.valid(self,converted,s.resources,s.get("caves",{}),int(s.minute)): print("RESTORE_PROBE_FAIL 3120");return false
		if not Experience.valid(self,converted,int(s.minute)): print("RESTORE_PROBE_FAIL 3121");return false
		if not Realtime.Program.valid_actor(converted,int(s.totals.get("battle_serial",0)),int(s.minute)): print("RESTORE_PROBE_FAIL 3122");return false
		if converted.has("skill_chain") and not Realtime.Program.plan_allowed(self,converted,converted.skill_chain): print("RESTORE_PROBE_FAIL 3123");return false
		for row in converted.get("move_memory",{}).values():
			if int(row.last_serial)>int(s.totals.get("battle_serial",0)): print("RESTORE_PROBE_FAIL 3125");return false
		if not Needs.validate(converted): print("RESTORE_PROBE_FAIL 3126");return false
		if converted.has("special_food_minute") and (not Combat.integral(converted.special_food_minute) or int(converted.special_food_minute)<0 or int(converted.special_food_minute)>int(s.minute)): print("RESTORE_PROBE_FAIL 3127");return false
		if not Entities.Thermal.valid(converted): print("RESTORE_PROBE_FAIL 3128");return false
		if not Injury.valid(converted): print("RESTORE_PROBE_FAIL 3129");return false
		if not Defense.valid(self,converted,s.animals,s.resources,int(s.minute)): print("RESTORE_PROBE_FAIL 3130");return false
		if not SpatialMotion.valid(converted): print("RESTORE_PROBE_FAIL 3131");return false
		if Profiles.aquatic_resident(converted) and converted.alive and not converted.is_egg and not Trainer.contained(converted) and (not s.water_cells.has(key(pos(converted.cell))) or not Entities.Basins.supports(self,converted,pos(converted.cell),s.resources)): print("RESTORE_PROBE_FAIL 3132");return false
		if converted.has("rt_position") and (not rt_mode or not Motor.valid_position(self,converted)): print("RESTORE_PROBE_FAIL 3133");return false
		if converted.has("rt_jump") and not converted.has("rt_air"): print("RESTORE_PROBE_FAIL 3134");return false
		if converted.has("rt_air") and (not space_mode or not Motor.valid_air(self,converted)): print("RESTORE_PROBE_FAIL 3135");return false
		if converted.has("rt_air") and converted.hp>0 and Profiles.hovers(converted) and not Profiles.flies(converted) and not Motor.saved_walkable(self,converted,pos(converted.cell),s.water_cells,s.resources,int(s.minute),saved_solids): print("RESTORE_PROBE_FAIL 3136");return false
		if converted.has("rt_walk") and (not ground_mode or not Motor.valid_walk(self,converted,s.water_cells,s.resources,int(s.minute),saved_solids)): print("RESTORE_PROBE_FAIL 3137");return false
		if converted.has("rt_space") and (not space_mode or not Motor.valid_space(self,converted,s.resources,s.water_cells,int(s.minute),saved_solids)): print("RESTORE_PROBE_FAIL 3138");return false
		if not valid_journey(converted,s.resources): print("RESTORE_PROBE_FAIL 3139");return false
		if not Profiles.flies(converted) and converted.has("corpse_height") and not space_mode: print("RESTORE_PROBE_FAIL 3140");return false
		if converted.has("skill_clock") and (not rt_mode or not Realtime.Stamina.valid(converted)): print("RESTORE_PROBE_FAIL 3141");return false
		if converted.has("space_destination"):
			var reservation:Dictionary=converted.space_destination
			if not s.resources.has(reservation.resource) or s.resources[reservation.resource].kind not in ["flower","water"] or not inside(pos(reservation.goal)): print("RESTORE_PROBE_FAIL 3144");return false
		for field in ["space_route_goal","space_rejected_goal"]:
			if converted.has(field):
				var point:Variant=converted[field]
				if not point is Array or point.size()!=2 or not inside(pos(point)): print("RESTORE_PROBE_FAIL 3148");return false
		if converted.has("branch_slot"):
			var slot:Variant=converted.branch_slot
			if converted.attached=="" or not (slot is int or slot is float) or slot!=floor(float(slot)) or int(slot) not in range(Entities.tree_slots(s.resources[converted.attached])): print("RESTORE_PROBE_FAIL 3151");return false
		if old_vitals:
			if int(s.schema)>=3:
				for k in ["leisure_id","boredom","interest","curiosity","discoveries","spin_minutes"]:
					if not converted.has(k): print("RESTORE_PROBE_FAIL 3155");return false
			if not Leisure.migrate_preferences(converted,int(s.minute)): print("RESTORE_PROBE_FAIL 3156");return false
			if int(s.schema)<3: converted.spin_minutes=0
		else:
			for k in ["leisure_id","activity_saturation","last_discovery_age","discoveries","spin_minutes"]:
				if not converted.has(k): print("RESTORE_PROBE_FAIL 3160");return false
		Leisure.Traits.defaults(converted)
		if not Leisure.valid_actor(converted): print("RESTORE_PROBE_FAIL 3162");return false
		Courtship.defaults(converted)
		if int(converted.spin_minutes) not in [0,5,10]: print("RESTORE_PROBE_FAIL 3164");return false
		if not s.get("trainers",{}) is Dictionary or not Relations.validate(converted,relationship_ids,int(s.minute),s.get("trainers",{})): print("RESTORE_PROBE_FAIL 3165");return false
		if not Competition.valid_memories(self,converted,relationship_ids): print("RESTORE_PROBE_FAIL 3166");return false
		if not PopulationLimit.valid_guardian(self,converted,relationship_ids):print("RESTORE_PROBE_FAIL 3167");return false
		if not FoodSearch.valid(self,converted,int(s.minute)): print("RESTORE_PROBE_FAIL 3168");return false
		if not RegionalMigration.valid(self,converted,int(s.minute)) or not RegionalHistory.arrival_valid(self,converted,s):print("RESTORE_PROBE_FAIL 3169");return false
		if converted.has("ecology_home"):
			var home:Variant=converted.ecology_home
			if not home is Array or home.size()!=2 or not Combat.integral(home[0]) or not Combat.integral(home[1]) or not inside(pos(home)): print("RESTORE_PROBE_FAIL 3172");return false
		if not converted.alive and converted.hp!=0: print("RESTORE_PROBE_FAIL 3173");return false
		for field in ["spar_retry","ko_recover_at","death_minute","corpse_until","battle_action_minute","last_hit_minute","last_injury_tick"]:
			if not converted.has(field): continue
			var n:Variant=converted[field]
			if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)) or n<0: print("RESTORE_PROBE_FAIL 3177");return false
		if converted.has("death_minute") or converted.has("corpse_until"):
			if converted.alive or not converted.has("death_minute") or not converted.has("corpse_until") or converted.death_minute>s.minute or converted.corpse_until!=converted.death_minute+720: print("RESTORE_PROBE_FAIL 3179");return false
		if converted.get("battle_action_minute",0)>s.minute: print("RESTORE_PROBE_FAIL 3180");return false
		if converted.get("last_hit_minute",0)>s.minute: print("RESTORE_PROBE_FAIL 3181");return false
		if converted.get("last_injury_tick",0)>s.minute: print("RESTORE_PROBE_FAIL 3182");return false
		if converted.has("flight_level"):
			var height:Variant=converted.flight_level
			if not (height is int or height is float) or not is_finite(float(height)) or height!=floor(float(height)) or height<0 or height>=Flight.LEVELS: print("RESTORE_PROBE_FAIL 3185");return false
		if converted.is_egg and int(converted.egg_steps)!=individual.remaining_egg_steps(converted): print("RESTORE_PROBE_FAIL 3186");return false
		migrated[id]=converted
	if not Trainer.valid(self,s.get("trainers",{}),migrated): print("RESTORE_PROBE_FAIL 3188");return false
	var history_projection:=RegionalHistory.projection(self,s,migrated)
	if not history_projection.get("ok",false) or not RegionalHistory.active_fields_local(s,migrated):print("RESTORE_PROBE_FAIL 3190");return false
	var history_actors:Dictionary=history_projection.actors
	if int(s.next_uid)<=max_uid or not Birds.valid_food_ledger(self,migrated,s.totals): print("RESTORE_PROBE_FAIL 3192");return false
	var residue_owners:=migrated.duplicate();residue_owners.merge(s.get("population_retired",{}),false)
	if not Waste.valid(residue_owners,s.get("soil",{}),s.totals,environment_enabled): print("RESTORE_PROBE_FAIL 3194");return false
	if not Meat.valid(self,migrated,s.totals,s.get("caves",{}),int(s.minute),history_actors): print("RESTORE_PROBE_FAIL 3195");return false
	if s.has("caves") and not caves_enabled: print("RESTORE_PROBE_FAIL 3196");return false
	if not s.get("duels",{}) is Dictionary or not s.get("tribes",{}) is Dictionary: print("RESTORE_PROBE_FAIL 3197");return false
	if not Combat.integral(s.get("next_cave",1)) or not Caves.valid_world(self,s.get("caves",{}),migrated,s.resources,s.water_cells,int(s.minute),int(s.get("next_cave",1)),s.totals): print("RESTORE_PROBE_FAIL 3198");return false
	if not Materials.valid_balance(self,migrated,s.get("caves",{}),s.totals): print("RESTORE_PROBE_FAIL 3199");return false
	for uid in migrated:
		if not migrated[uid].has("underground"): continue
		for duel in s.get("duels",{}).values():
			if uid in duel.ids and duel.get("cave","")!=migrated[uid].underground.cave: print("RESTORE_PROBE_FAIL 3203");return false
		for group in s.get("tribes",{}).values():
			if group.get("mission",{}).get("slots",{}).has(uid): print("RESTORE_PROBE_FAIL 3205");return false
	var refuges:Dictionary={}
	for a in migrated.values():
		var refuge:String=a.get("defense",{}).get("refuge","")
		if refuge=="": continue
		if refuges.has(refuge): print("RESTORE_PROBE_FAIL 3210");return false
		refuges[refuge]=a.uid
	var pending_tree_slots:Dictionary={}
	if space_mode:
		for a in migrated.values():
			var tree_id:String=a.get("rt_space",{}).get("tree","")
			if tree_id=="":continue
			if not pending_tree_slots.has(tree_id):pending_tree_slots[tree_id]=[]
			pending_tree_slots[tree_id].append(a)
	for r in s.resources.values():
		var slots:Array=[]; var total_mass:=0.0
		for uid in r.occupants:
			if not migrated[uid].has("branch_slot"):
				if size_mode: print("RESTORE_PROBE_FAIL 3223");return false
				continue
			var slot:int=int(migrated[uid].branch_slot)
			if slot in slots: print("RESTORE_PROBE_FAIL 3226");return false
			slots.append(slot)
			if size_mode:
				var a:Dictionary=migrated[uid]
				var kg:=SpatialMotion.branch_weight(self,a) if Profiles.stage(a,"pupa") and not a.is_egg and a.alive else Profiles.Size.mass_kg(self,a)
				if kg>SpatialMotion.branch_capacity(r,slot): print("RESTORE_PROBE_FAIL 3231");return false
				total_mass+=kg
		if space_mode and r.kind=="tree":
			for a in pending_tree_slots.get(r.id,[]):
				var j:Dictionary=a.get("rt_space",{})
				if j.get("tree","")!=r.id: continue
				if int(j.slot) in slots or a.uid in r.occupants: print("RESTORE_PROBE_FAIL 3237");return false
				slots.append(int(j.slot))
				var kg:=SpatialMotion.branch_weight(self,a)
				if kg>SpatialMotion.branch_capacity(r,int(j.slot)): print("RESTORE_PROBE_FAIL 3240");return false
				total_mass+=kg
		if size_mode and r.kind=="tree" and total_mass>SpatialMotion.tree_capacity(r): print("RESTORE_PROBE_FAIL 3242");return false
	for a in migrated.values():
		if not Courtship.valid(self,a,migrated,s.resources,int(s.minute)): print("RESTORE_PROBE_FAIL 3244");return false
	var sessions:Dictionary={}; var activity_counter:=1
	if int(s.schema)>=3:
		if not s.get("activities") is Dictionary or not (s.get("next_activity") is int or s.get("next_activity") is float): print("RESTORE_PROBE_FAIL 3247");return false
		sessions=s.activities.duplicate(true); activity_counter=int(s.next_activity)
		if not Leisure.valid_sessions(self,sessions,migrated,s.resources,int(s.minute),activity_counter): print("RESTORE_PROBE_FAIL 3249");return false
	for a in migrated.values():
		if not Motor.exercise_job(a) or a.rt_space.returning: continue
		var job:Dictionary=a.rt_space; var session:Dictionary=sessions.get(job.session,{})
		if session.get("mode","")!=job.action or not session.get("members",{}).has(a.uid) or session.members[a.uid].role!="performer" or session.members[a.uid].has("exercise_done"): print("RESTORE_PROBE_FAIL 3253");return false
	for session in sessions.values():
		for uid in session.members:
			if not session.members[uid].has("exercise_done"): continue
			if not space_mode or Motor.exercise_job(migrated[uid]): print("RESTORE_PROBE_FAIL 3257");return false
			var receipt:=false
			for e in s.events:
				if e.kind=="exercise_completed" and e.uid==uid and e.data.get("session","")==session.id and e.data.get("mode","")==session.mode and int(e.minute)>=int(s.minute)-5: receipt=true
			if not receipt: print("RESTORE_PROBE_FAIL 3261");return false
	var carriers:Dictionary={}
	for r in s.resources.values():
		if r.kind!="leaf": continue
		if r.has("home_cell") and (not r.home_cell is Array or r.home_cell.size()!=2 or not inside(pos(r.home_cell))): print("RESTORE_PROBE_FAIL 3265");return false
		var carrier:Variant=r.get("carrier","")
		if not carrier is String: print("RESTORE_PROBE_FAIL 3267");return false
		if carrier=="" : continue
		if not migrated.has(carrier) or carriers.has(carrier) or int(r.stock)!=1: print("RESTORE_PROBE_FAIL 3269");return false
		var actor:Dictionary=migrated[carrier]
		var session:Dictionary=sessions.get(actor.leisure_id,{})
		if not actor.alive or actor.cell!=r.cell or session.get("task",{}).get("token","")!=r.id: print("RESTORE_PROBE_FAIL 3272");return false
		carriers[carrier]=true
	var restored_duels:Variant=s.get("duels",{})
	var duel_counter:Variant=s.get("next_duel",1)
	if not restored_duels is Dictionary or not (duel_counter is int or duel_counter is float) or duel_counter!=floor(float(duel_counter)) or not Combat.valid(self,restored_duels,migrated,int(s.minute),int(duel_counter)): print("RESTORE_PROBE_FAIL 3276");return false
	for session in restored_duels.values():
		if session.has("competition"):
			if not Competition.valid_claim(self,session.competition,s.resources): print("RESTORE_PROBE_FAIL 3279");return false
			if not s.events.any(func(e):return e.kind=="competition_started" and e.uid==session.ids[0] and e.data.get("session","")==session.id and e.data.get("other","")==session.ids[1] and e.data.get("claim",{})==session.competition): print("RESTORE_PROBE_FAIL 3280");return false
	for d in restored_duels.values():
		if d.phase=="realtime" and not rt_mode: print("RESTORE_PROBE_FAIL 3282");return false
	if not rt_mode:
		for e in s.events:
			if e is Dictionary and e.get("data",{}) is Dictionary and (e.data.has("rt") or e.get("kind")=="rt_move_released"): print("RESTORE_PROBE_FAIL 3285");return false
	for e in s.events:
		if e.get("data",{}).get("rt",{}).has("cave"):
			var id:Variant=e.data.rt.cave
			if not id is String or not s.get("caves",{}).has(id): print("RESTORE_PROBE_FAIL 3289");return false
	if not Combat.valid_receipts(self,s.events,history_actors,s.totals,int(s.minute)): print("RESTORE_PROBE_FAIL 3290");return false
	if not Realtime.Program.Energy.valid_history(self,history_actors,s.events) or not Realtime.Program.Wisdom.valid_history(self,history_actors,s.events): print("RESTORE_PROBE_FAIL 3291");return false
	if not WorldFields.valid_history(self,s,history_actors) or not Realtime.AirSkill.Water.history(self,s) or not Realtime.EntityRuntime.Dynamic.valid_history(self,s.events,restored_duels,s.get("world_fields",{})): print("RESTORE_PROBE_FAIL 3292");return false
	if not Realtime.Program.Branch.valid_history(restored_duels,s.events): print("RESTORE_PROBE_FAIL 3293");return false
	if not Realtime.Fields.valid_history(restored_duels,s.events) or not Realtime.Program.Delivery.Topology.valid_history(restored_duels,s.events): print("RESTORE_PROBE_FAIL 3294");return false
	if not Realtime.Program.Payload.Guard.valid_history(self,restored_duels,s.events,history_actors): print("RESTORE_PROBE_FAIL 3295");return false
	if not Realtime.Boost.valid_active(restored_duels,s.events) or not Realtime.Grip.valid_active(restored_duels,s.events) or not Realtime.Counter.valid_history(self,restored_duels,s.events) or not Realtime.Combo.valid_history(restored_duels,s.events) or not Realtime.Sound.valid_active(restored_duels,s.events): print("RESTORE_PROBE_FAIL 3296");return false
	if not Realtime.Morph.valid_history(history_actors,s.events,int(s.minute)): print("RESTORE_PROBE_FAIL 3297");return false
	if not Realtime.SpaceSkill.valid_history(restored_duels,s.events): print("RESTORE_PROBE_FAIL 3298");return false
	if not Realtime.Secondary.valid_active(restored_duels,s.events): print("RESTORE_PROBE_FAIL 3299");return false
	if not Realtime.StatusSkill.valid_history(self,history_actors,s.events,int(s.minute)): print("RESTORE_PROBE_FAIL 3300");return false
	if not Realtime.StatusSkill.valid_new_history(self,history_actors,s.events,int(s.minute)): print("RESTORE_PROBE_FAIL 3301");return false
	if not Realtime.Items.valid_history(self,history_actors,s.events): print("RESTORE_PROBE_FAIL 3302");return false
	if not Realtime.Group.valid_history(restored_duels,s.events) or not Realtime.Group.valid_requests(s.get("field_requests",[]),migrated,s.events,int(s.minute),s.get("trainers",{})): print("RESTORE_PROBE_FAIL 3303");return false
	if not Realtime.CopySkill.valid_history(self,restored_duels,s.events,history_actors): print("RESTORE_PROBE_FAIL 3304");return false
	if not Realtime.TransformSkill.valid_history(self,restored_duels,history_actors,s.events): print("RESTORE_PROBE_FAIL 3305");return false
	if not Realtime.Program.valid_research_receipts(history_actors,s.events) or not Realtime.Program.valid_chain_history(history_actors,s.events): print("RESTORE_PROBE_FAIL 3306");return false
	var restored_tribes:Variant=s.get("tribes",{}); var tribe_counter:Variant=s.get("next_tribe",1)
	if not Tribes.valid(restored_tribes,migrated,int(s.minute),tribe_counter,Vector2i(map_width,map_height)): print("RESTORE_PROBE_FAIL 3308");return false
	for g in restored_tribes.values():
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty() and not s.resources.has(mission.resource): print("RESTORE_PROBE_FAIL 3311");return false
		var challenge:Dictionary=g.get("challenge",{})
		if not challenge.is_empty():
			if not restored_duels.has(challenge.session): print("RESTORE_PROBE_FAIL 3314");return false
			var pair:Array=restored_duels[challenge.session].ids
			if pair.size()!=2 or challenge.challenger not in pair or challenge.incumbent not in pair: print("RESTORE_PROBE_FAIL 3316");return false
	# Modern dormant regions have already passed the same validators as an
	# active region. No simulation object, geometry or duplicate mutable
	# state is needed just to validate the journal. Legacy migrations must
	# still execute the complete materializing path below.
	if not materialize and int(s.schema)==4 and expanded_formal_kanto and environment_enabled and caves_enabled and s.totals.get("environment039",false) and s.totals.get("aquatic_basins_v1",false) and s.totals.get("regional_water_v2",false) and not s.get("caves",{}).is_empty():
		return Entities.Basins.conserved(self,s.resources,migrated,s.caves,s.totals,s.water_cells)
	size_variation_enabled=size_mode
	realtime_combat_enabled=rt_mode; rt_subtick=int(s.get("rt_subtick",0)); rt_fraction=0.0
	continuous_ground_enabled=ground_mode
	continuous_space_enabled=space_mode
	tribes=restored_tribes.duplicate(true); next_tribe=int(tribe_counter)
	for g in tribes.values():
		for key in ["created","nominated_at","leader_since","last_invite"]: g[key]=int(g[key])
		for key in ["last_mission","last_challenge","retired_until","split_since"]:
			if g.has(key): g[key]=int(g[key])
		if g.has("territory"): g.territory=xy(pos(g.territory))
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty():
			mission.center=xy(pos(mission.center)); mission.started=int(mission.started); mission.watch=int(mission.watch)
			for uid in mission.slots: mission.slots[uid]=xy(pos(mission.slots[uid]))
		for uid in g.members: g.members[uid]=int(g.members[uid])
	Realtime.Program.Framework.reset_fields(self)
	coherent_queue.clear(); coherent_members.clear()
	world_fields=s.get("world_fields",{}).duplicate(true); world_field_permit={}; rampage_ids.clear()
	duels=restored_duels.duplicate(true); duel_members_valid=false; next_duel=int(duel_counter); field_requests=s.get("field_requests",[]).duplicate(true)
	activities=sessions; next_activity=activity_counter
	cohort_clock_members.clear();cohort_clock_groups.clear();cohort_clock_focus.clear()
	habitat_records.clear();habitat_groups.clear();habitat_member_keys.clear();habitat_focus_token.clear();habitat_pending_wake.clear();habitat_phase.clear()
	cohort_travel_reconcile_token.clear();cohort_travel_ids.clear();cohort_travel_cursor=0
	persistent_parked.clear();persistent_buckets.clear()
	minute=int(s.minute); next_uid=int(s.next_uid); resources=s.resources.duplicate(true); animals=migrated; water_cells=s.water_cells.duplicate(true); Entities.Basins.rebuild(self); events=s.events.duplicate(true); totals=s.totals.duplicate(true); rng.seed=int(s.rng_seed); rng.state=int(s.rng_state); initialized=true
	trainers=s.get("trainers",{}).duplicate(true);regional_history=s.get("regional_history",{}).duplicate(true)
	population_retired=s.get("population_retired",{}).duplicate(true)
	soil=s.get("soil",{}).duplicate(true); caves=s.get("caves",{}).duplicate(true); next_cave=int(s.get("next_cave",1)); cave_player={}
	ambient_energy=s.get("ambient_energy",{}).duplicate(true)
	ambient_minute=int(s.get("ambient_minute",-1))
	space_segments=restored_segments
	if expanded_formal_kanto: home_ranges=s.home_ranges.duplicate(true)
	for a in animals.values(): Social.defaults(a)
	for k in ["play_minutes","play_sessions"]:
		if not totals.has(k): totals[k]=0
	for k in ["solo_minutes","watch_minutes"]:
		if not totals.has(k): totals[k]=0
	if not totals.has("leisure_modes"): totals.leisure_modes={}
	for k in ["leaf_litter_growth","leaf_litter_decay"]:
		if not totals.has(k): totals[k]=0
	_rebuild_geometry()
	var before_habitat:=resources.size()
	Habitat.install(self)
	# A v3 journal owns its exact resource inventory. The older bird-cover
	# installer would add thousands of new patch IDs during every first reload.
	if not expanded_formal_kanto: Habitat.install_bird_cover(self)
	Nests.migrate(self)
	# Both habitat installers only add resources; nest migration changes
	# nest metadata, not terrain. No second rebuild if topology is unchanged.
	if not get_meta("exact_sparse_geometry",true) or not expanded_formal_kanto or resources.size()!=before_habitat:_rebuild_geometry()
	Entities.install(self,false)
	if caves_enabled and not Caves.install(self): print("RESTORE_PROBE_FAIL 3374");return false
	if rodent_family_enabled and not kanto_test_profile and not Rodents.install(self): print("RESTORE_PROBE_FAIL 3375");return false
	# Old expanded maps gain empty producer roots once, never free food.
	# Subsequent growth debits the existing shore nutrient ledger.
	if expanded_formal_kanto and totals.get("kanto_large_map",false) and not totals.get("aquatic_basins_v1",false):
		Entities.More.install_water_producers(self,false)
		_rebuild_geometry()
	if not Entities.Basins.upgrade_anchor(self):print("RESTORE_PROBE_FAIL 3381");return false
	if not Entities.Basins.conserved(self,resources,animals,caves,totals,water_cells):print("RESTORE_PROBE_FAIL 3382");return false
	Entities.Berries.install(self)
	Caves.widen_mountain(self)
	return true
