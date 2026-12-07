extends "res://runtime/ecology/caterpie_world.gd"
const DiagCombat=preload("res://tools/rim_combat_diagnostic.gd")
func reject_line(line:int)->bool:
	print("RIM_RESTORE_REJECT_LINE ",line);return false
func restore(s:Variant) -> bool:
	if not s is Dictionary or not Combat.integral(s.get("schema")) or int(s.schema) not in [1,2,3,4]: return reject_line(1688)
	if str(s.get("test_profile",""))!=(("kanto_large_v3" if expanded_formal_kanto else "kanto_large_v2") if kanto_test_profile else ""): return reject_line(1689)
	if expanded_formal_kanto and not HomeRanges.valid(self,s.get("home_ranges",{}),int(s.get("minute",0))): return reject_line(1690)
	if not individual.load_family(kanto_test_profile): return reject_line(1691)
	if kanto_test_profile and kanto_catalog.is_empty():
		var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_catalog.json"))
		if not parsed is Dictionary or not parsed.get("native_evolution_edges") is Array: return reject_line(1694)
		kanto_catalog=parsed
	if rodent_family_enabled and (not caves_enabled or (not kanto_test_profile and not individual.load_rodents())): return reject_line(1696)
	var size_mode:Variant=s.get("size_variation_enabled",false)
	if not size_mode is bool or (size_mode and not spatial_motion_enabled): return reject_line(1698)
	var rt_mode:Variant=s.get("realtime_combat_enabled",false)
	if not rt_mode is bool or (rt_mode and (not size_mode or not realtime_combat_enabled or not Combat.integral(s.get("rt_subtick")) or s.rt_subtick<0)): return reject_line(1700)
	var ground_mode:Variant=s.get("continuous_ground_enabled",false)
	if not ground_mode is bool or (ground_mode and (not rt_mode or not continuous_ground_enabled)): return reject_line(1702)
	var space_mode:Variant=s.get("continuous_space_enabled",false)
	if not space_mode is bool or (space_mode and (not ground_mode or not continuous_space_enabled)): return reject_line(1704)
	if rt_mode and s.rt_subtick>=(CONTINUOUS_CLOCK_STEPS if space_mode else 48): return reject_line(1705)
	var restored_segments:Dictionary={}
	if rt_mode:
		if not s.get("rt_segments") is Dictionary or not Combat.integral(s.get("minute")): return reject_line(1708)
		for uid in s.rt_segments:
			var seg:Variant=s.rt_segments[uid]
			if not s.get("animals",{}) is Dictionary or not s.animals.has(uid) or not seg is Dictionary or seg.get("minute")!=s.minute: return reject_line(1711)
			for field in ["from","to"]:
				if not seg.get(field) is Array or seg[field].size()!=3: return reject_line(1713)
				for n in seg[field]:
					if not (n is float or n is int) or not is_finite(float(n)) or n< -96.0 or n>maxf(map_width,map_height)*32.0+96.0: return reject_line(1715)
			var f:=Vector3(seg.from[0],seg.from[1],seg.from[2]); var t:=Vector3(seg.to[0],seg.to[1],seg.to[2])
			if f.distance_to(t)>256.0 or f.z<0.0 or t.z<0.0: return reject_line(1717)
			restored_segments[uid]={"minute":int(s.minute),"from":f,"to":t}
	var legacy:bool=int(s.schema)==1
	var old_vitals:bool=int(s.schema)<4
	for k in ["resources","animals","water_cells","totals"]:
		if not s.get(k) is Dictionary: return reject_line(1722)
	if not s.get("events") is Array or not s.get("rng_seed") is String or not s.get("rng_state") is String: return reject_line(1723)
	if not s.rng_seed.is_valid_int() or not s.rng_state.is_valid_int() or int(s.get("minute",-1))<0 or int(s.get("next_uid",0))<1: return reject_line(1724)
	var occupied:Dictionary={}
	for id in s.resources:
		var r:Dictionary=s.resources[id]
		if r.get("id")!=id or (r.get("kind") not in ["tree","flower","water","grass","shrub","dust","leaf","seed","rock"] and r.get("kind") not in Entities.More.KINDS and r.get("kind") not in Entities.Next.KINDS) or not r.get("cell") is Array or r.cell.size()!=2 or not inside(pos(r.cell)) or int(r.stock)<0 or int(r.stock)>int(r.capacity) or not r.get("occupants") is Array: return reject_line(1728)
		if r.kind in ["grass","shrub","dust","leaf"] and (not s.resources.has(r.get("source")) or s.resources[r.source].kind!="tree" or (r.capacity!=1 and not (environment_enabled and r.has("environment") and r.kind in ["grass","shrub"])) or not r.occupants.is_empty()): return reject_line(1729)
		if r.occupants.size()>Entities.tree_slots(r) or (r.kind=="rock" and not environment_enabled): return reject_line(1730)
		if not Nests.valid(r,s.animals,int(s.minute)): return reject_line(1731)
		for uid in r.occupants:
			if occupied.has(uid) or not s.animals.has(uid) or s.animals[uid].get("attached")!=id: return reject_line(1733)
			occupied[uid]=id
	if not Entities.valid(self,s.resources,s.get("soil",{}),environment_enabled,int(s.minute),bool(s.totals.get("environment039",false)),s.water_cells): return reject_line(1735)
	if not AmbientTransport.valid(self,s.get("ambient_energy",{}),s.totals,s.get("soil",{}),s.water_cells,environment_enabled,s.get("ambient_minute",-1),int(s.minute),s.events,s.resources,s.get("caves",{})): return reject_line(1736)
	if not Entities.More.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get("soil",{})): return reject_line(1737)
	if not Entities.Next.valid(self,s.resources,s.water_cells,s.totals,environment_enabled,s.get("soil",{}),s.get("caves",{})): return reject_line(1738)
	var migrated:Dictionary={}
	var max_uid:=0
	for id in s.animals:
		var a:Dictionary=s.animals[id]
		if not id is String or not id.begins_with("wild:caterpie:") or not id.get_slice(":",2).is_valid_int(): return reject_line(1743)
		var numeric_id:=int(id.get_slice(":",2))
		if numeric_id<1 or id!="wild:caterpie:%06d"%numeric_id: return reject_line(1745)
		max_uid=maxi(max_uid,numeric_id)
		if a.get("uid")!=id or a.get("species" if legacy else "species_id") not in SPECIES or not a.get("cell") is Array or a.cell.size()!=2 or not inside(pos(a.cell)): return reject_line(1747)
		if expanded_formal_kanto and a.get("species_id","") in KantoTrialMap.RETIRED_SPECIES: return reject_line(1748)
		if Profiles.rodent({"species_id":a.get("species" if legacy else "species_id")}) and not rodent_family_enabled: return reject_line(1749)
		if not str(a.get("attached","")).is_empty() and not occupied.has(id): return reject_line(1750)
		if not a.get("alive") is bool or not a.get("egg" if legacy else "is_egg") is bool: return reject_line(1751)
		for k in ["hunger","thirst","energy","reserve"]:
			if not Vitals.bounded(a.get(k),0,100): return reject_line(1753)
		if old_vitals and not Vitals.bounded(a.get("health"),0,100): return reject_line(1754)
		if not old_vitals and (a.has("health") or a.has("battle_stamina") or a.has("enjoyment")): return reject_line(1755)
		for k in ["entertainment","social"]:
			if a.has(k) and (not (a[k] is int or a[k] is float) or not is_finite(float(a[k])) or float(a[k])<0 or float(a[k])>100): return reject_line(1757)
		if a.has("friends"):
			if not legacy: return reject_line(1759)
			if not a.friends is Dictionary: return reject_line(1760)
			for friend in a.friends:
				if friend==id or not s.animals.has(friend) or not (a.friends[friend] is int or a.friends[friend] is float) or a.friends[friend]<0 or a.friends[friend]>100: return reject_line(1762)
		if a.has("play_partner"):
			if not a.play_partner is String: return reject_line(1764)
			if a.play_partner!="" and (a.play_partner==id or not s.animals.has(a.play_partner) or s.animals[a.play_partner].get("play_partner")!=id): return reject_line(1765)
		if a.has("play_minutes") and (not (a.play_minutes is int or a.play_minutes is float) or a.play_minutes!=floor(float(a.play_minutes)) or int(a.play_minutes) not in [0,5,10,15]): return reject_line(1766)
		var converted:=individual.migrate(a,legacy)
		if converted.is_empty(): return reject_line(1768)
		if old_vitals:
			if a.has("battle_stamina") and not rt_mode: return reject_line(1770)
			if not Realtime.Stamina.migrate(converted): return reject_line(1771)
		if not Vitals.valid(converted,int(s.minute)): return reject_line(1772)
		if converted.has("size_value") and not size_mode: return reject_line(1773)
		if legacy:
			converted.origin="ecology_lab"; converted.birth_cell=[]
			Needs.defaults(converted)
			Social.defaults(converted)
		else:
			for k in ["entertainment","social","play_partner","play_minutes","relationships","memories","origin","birth_cell"]:
				if not converted.has(k): return reject_line(1780)
		if not Birds.valid(self,converted,s.animals,s.resources,int(s.minute)): return reject_line(1781)
		if not Materials.valid(self,converted,s.resources,s.get("caves",{}),int(s.minute)): return reject_line(1782)
		if not Experience.valid(self,converted,int(s.minute)): return reject_line(1783)
		if not Realtime.Program.valid_actor(converted,int(s.totals.get("battle_serial",0))): return reject_line(1784)
		if converted.has("skill_chain") and not Realtime.Program.plan_allowed(self,converted,converted.skill_chain): return reject_line(1785)
		for row in converted.get("move_memory",{}).values():
			if int(row.last_serial)>int(s.totals.get("battle_serial",0)): return reject_line(1787)
		if not Needs.validate(converted): return reject_line(1788)
		if converted.has("special_food_minute") and (not Combat.integral(converted.special_food_minute) or int(converted.special_food_minute)<0 or int(converted.special_food_minute)>int(s.minute)): return reject_line(1789)
		if not Entities.Thermal.valid(converted): return reject_line(1790)
		if not Injury.valid(converted): return reject_line(1791)
		if not Defense.valid(self,converted,s.animals,s.resources,int(s.minute)): return reject_line(1792)
		if not SpatialMotion.valid(converted): return reject_line(1793)
		if Profiles.aquatic_resident(converted) and converted.alive and not converted.is_egg and not s.water_cells.has(key(pos(converted.cell))): return reject_line(1794)
		if converted.has("rt_position") and (not rt_mode or not Motor.valid_position(self,converted)): return reject_line(1795)
		if converted.has("rt_air") and (not space_mode or not Motor.valid_air(self,converted)): return reject_line(1796)
		if converted.has("rt_walk") and (not ground_mode or not Motor.valid_walk(self,converted,s.water_cells,s.resources,int(s.minute))): return reject_line(1797)
		if converted.has("rt_space") and (not space_mode or not Motor.valid_space(self,converted,s.resources,s.water_cells,int(s.minute))): return reject_line(1798)
		if not valid_journey(converted,s.resources): return reject_line(1799)
		if not Profiles.flies(converted) and converted.has("corpse_height") and not space_mode: return reject_line(1800)
		if converted.has("skill_clock") and (not rt_mode or not Realtime.Stamina.valid(converted)): return reject_line(1801)
		if converted.has("space_destination"):
			var reservation:Dictionary=converted.space_destination
			if not s.resources.has(reservation.resource) or s.resources[reservation.resource].kind not in ["flower","water"] or not inside(pos(reservation.goal)): return reject_line(1804)
		for field in ["space_route_goal","space_rejected_goal"]:
			if converted.has(field):
				var point:Variant=converted[field]
				if not point is Array or point.size()!=2 or not inside(pos(point)): return reject_line(1808)
		if converted.has("branch_slot"):
			var slot:Variant=converted.branch_slot
			if converted.attached=="" or not (slot is int or slot is float) or slot!=floor(float(slot)) or int(slot) not in range(Entities.tree_slots(s.resources[converted.attached])): return reject_line(1811)
		if old_vitals:
			if int(s.schema)>=3:
				for k in ["leisure_id","boredom","interest","curiosity","discoveries","spin_minutes"]:
					if not converted.has(k): return reject_line(1815)
			if not Leisure.migrate_preferences(converted,int(s.minute)): return reject_line(1816)
			if int(s.schema)<3: converted.spin_minutes=0
		else:
			for k in ["leisure_id","activity_saturation","last_discovery_age","discoveries","spin_minutes"]:
				if not converted.has(k): return reject_line(1820)
		Leisure.Traits.defaults(converted)
		if not Leisure.valid_actor(converted): return reject_line(1822)
		Courtship.defaults(converted)
		if int(converted.spin_minutes) not in [0,5,10]: return reject_line(1824)
		if not Relations.validate(converted,s.animals,int(s.minute)): return reject_line(1825)
		if not Competition.valid_memories(self,converted,s.animals): return reject_line(1826)
		if converted.has("ecology_home"):
			var home:Variant=converted.ecology_home
			if not home is Array or home.size()!=2 or not Combat.integral(home[0]) or not Combat.integral(home[1]) or not inside(pos(home)): return reject_line(1829)
		if not converted.alive and converted.hp!=0: return reject_line(1830)
		for field in ["spar_retry","ko_recover_at","death_minute","corpse_until","battle_action_minute","last_hit_minute","last_injury_tick"]:
			if not converted.has(field): continue
			var n:Variant=converted[field]
			if not (n is int or n is float) or not is_finite(float(n)) or n!=floor(float(n)) or n<0: return reject_line(1834)
		if converted.has("death_minute") or converted.has("corpse_until"):
			if converted.alive or not converted.has("death_minute") or not converted.has("corpse_until") or converted.death_minute>s.minute or converted.corpse_until!=converted.death_minute+720: return reject_line(1836)
		if converted.get("battle_action_minute",0)>s.minute: return reject_line(1837)
		if converted.get("last_hit_minute",0)>s.minute: return reject_line(1838)
		if converted.get("last_injury_tick",0)>s.minute: return reject_line(1839)
		if converted.has("flight_level"):
			var height:Variant=converted.flight_level
			if not (height is int or height is float) or not is_finite(float(height)) or height!=floor(float(height)) or height<0 or height>=Flight.LEVELS: return reject_line(1842)
		if converted.is_egg and int(converted.egg_steps)!=individual.remaining_egg_steps(converted): return reject_line(1843)
		migrated[id]=converted
	if int(s.next_uid)<=max_uid or not Birds.valid_food_ledger(self,migrated,s.totals): return reject_line(1845)
	if not Waste.valid(migrated,s.get("soil",{}),s.totals,environment_enabled): return reject_line(1846)
	if not Meat.valid(self,migrated,s.totals,s.get("caves",{}),int(s.minute)): return reject_line(1847)
	if s.has("caves") and not caves_enabled: return reject_line(1848)
	if not s.get("duels",{}) is Dictionary or not s.get("tribes",{}) is Dictionary: return reject_line(1849)
	if not Combat.integral(s.get("next_cave",1)) or not Caves.valid_world(self,s.get("caves",{}),migrated,s.resources,s.water_cells,int(s.minute),int(s.get("next_cave",1)),s.totals): return reject_line(1850)
	if not Materials.valid_balance(self,migrated,s.get("caves",{}),s.totals): return reject_line(1851)
	for uid in migrated:
		if not migrated[uid].has("underground"): continue
		for duel in s.get("duels",{}).values():
			if uid in duel.ids and duel.get("cave","")!=migrated[uid].underground.cave: return reject_line(1855)
		for group in s.get("tribes",{}).values():
			if group.get("mission",{}).get("slots",{}).has(uid): return reject_line(1857)
	var refuges:Dictionary={}
	for a in migrated.values():
		var refuge:String=a.get("defense",{}).get("refuge","")
		if refuge=="": continue
		if refuges.has(refuge): return reject_line(1862)
		refuges[refuge]=a.uid
	for r in s.resources.values():
		var slots:Array=[]; var total_mass:=0.0
		for uid in r.occupants:
			if not migrated[uid].has("branch_slot"):
				if size_mode: return reject_line(1868)
				continue
			var slot:int=int(migrated[uid].branch_slot)
			if slot in slots: return reject_line(1871)
			slots.append(slot)
			if size_mode:
				var a:Dictionary=migrated[uid]
				var kg:=SpatialMotion.branch_weight(self,a) if Profiles.stage(a,"pupa") and not a.is_egg and a.alive else Profiles.Size.mass_kg(self,a)
				if kg>SpatialMotion.branch_capacity(r,slot): return reject_line(1876)
				total_mass+=kg
		if space_mode and r.kind=="tree":
			for a in migrated.values():
				var j:Dictionary=a.get("rt_space",{})
				if j.get("tree","")!=r.id: continue
				if int(j.slot) in slots or a.uid in r.occupants: return reject_line(1882)
				slots.append(int(j.slot))
				var kg:=SpatialMotion.branch_weight(self,a)
				if kg>SpatialMotion.branch_capacity(r,int(j.slot)): return reject_line(1885)
				total_mass+=kg
		if size_mode and r.kind=="tree" and total_mass>SpatialMotion.tree_capacity(r): return reject_line(1887)
	for a in migrated.values():
		if not Courtship.valid(self,a,migrated,s.resources,int(s.minute)): return reject_line(1889)
	var sessions:Dictionary={}; var activity_counter:=1
	if int(s.schema)>=3:
		if not s.get("activities") is Dictionary or not (s.get("next_activity") is int or s.get("next_activity") is float): return reject_line(1892)
		sessions=s.activities.duplicate(true); activity_counter=int(s.next_activity)
		if not Leisure.valid_sessions(self,sessions,migrated,s.resources,int(s.minute),activity_counter): return reject_line(1894)
	for a in migrated.values():
		if not Motor.exercise_job(a) or a.rt_space.returning: continue
		var job:Dictionary=a.rt_space; var session:Dictionary=sessions.get(job.session,{})
		if session.get("mode","")!=job.action or not session.get("members",{}).has(a.uid) or session.members[a.uid].role!="performer" or session.members[a.uid].has("exercise_done"): return reject_line(1898)
	for session in sessions.values():
		for uid in session.members:
			if not session.members[uid].has("exercise_done"): continue
			if not space_mode or Motor.exercise_job(migrated[uid]): return reject_line(1902)
			var receipt:=false
			for e in s.events:
				if e.kind=="exercise_completed" and e.uid==uid and e.data.get("session","")==session.id and e.data.get("mode","")==session.mode and int(e.minute)>=int(s.minute)-5: receipt=true
			if not receipt: return reject_line(1906)
	var carriers:Dictionary={}
	for r in s.resources.values():
		if r.kind!="leaf": continue
		if r.has("home_cell") and (not r.home_cell is Array or r.home_cell.size()!=2 or not inside(pos(r.home_cell))): return reject_line(1910)
		var carrier:Variant=r.get("carrier","")
		if not carrier is String: return reject_line(1912)
		if carrier=="" : continue
		if not migrated.has(carrier) or carriers.has(carrier) or int(r.stock)!=1: return reject_line(1914)
		var actor:Dictionary=migrated[carrier]
		var session:Dictionary=sessions.get(actor.leisure_id,{})
		if not actor.alive or actor.cell!=r.cell or session.get("task",{}).get("token","")!=r.id: return reject_line(1917)
		carriers[carrier]=true
	var restored_duels:Variant=s.get("duels",{})
	var duel_counter:Variant=s.get("next_duel",1)
	if not restored_duels is Dictionary or not (duel_counter is int or duel_counter is float) or duel_counter!=floor(float(duel_counter)) or not DiagCombat.valid(self,restored_duels,migrated,int(s.minute),int(duel_counter)): return reject_line(1921)
	for session in restored_duels.values():
		if session.has("competition"):
			if not Competition.valid_claim(self,session.competition,s.resources): return reject_line(1924)
			if not s.events.any(func(e):return e.kind=="competition_started" and e.uid==session.ids[0] and e.data.get("session","")==session.id and e.data.get("other","")==session.ids[1] and e.data.get("claim",{})==session.competition): return reject_line(1925)
	for d in restored_duels.values():
		if d.phase=="realtime" and not rt_mode: return reject_line(1927)
	if not rt_mode:
		for e in s.events:
			if e is Dictionary and e.get("data",{}) is Dictionary and (e.data.has("rt") or e.get("kind")=="rt_move_released"): return reject_line(1930)
	for e in s.events:
		if e.get("data",{}).get("rt",{}).has("cave"):
			var id:Variant=e.data.rt.cave
			if not id is String or not s.get("caves",{}).has(id): return reject_line(1934)
	if not Combat.valid_receipts(self,s.events,migrated,s.totals,int(s.minute)): return reject_line(1935)
	if not WorldFields.valid_history(self,s,migrated) or not Realtime.AirSkill.Water.history(self,s) or not Realtime.EntityRuntime.Dynamic.valid_history(self,s.events,restored_duels,s.get("world_fields",{})): return reject_line(1936)
	if not Realtime.Program.Branch.valid_history(restored_duels,s.events): return reject_line(1937)
	if not Realtime.Fields.valid_history(restored_duels,s.events) or not Realtime.Program.Delivery.Topology.valid_history(restored_duels,s.events): return reject_line(1938)
	if not Realtime.Program.Payload.Guard.valid_history(self,restored_duels,s.events,migrated): return reject_line(1939)
	if not Realtime.Boost.valid_active(restored_duels,s.events) or not Realtime.Grip.valid_active(restored_duels,s.events) or not Realtime.Counter.valid_history(self,restored_duels,s.events) or not Realtime.Combo.valid_history(restored_duels,s.events) or not Realtime.Sound.valid_active(restored_duels,s.events): return reject_line(1940)
	if not Realtime.Morph.valid_history(migrated,s.events,int(s.minute)): return reject_line(1941)
	if not Realtime.SpaceSkill.valid_history(restored_duels,s.events): return reject_line(1942)
	if not Realtime.Secondary.valid_active(restored_duels,s.events): return reject_line(1943)
	if not Realtime.StatusSkill.valid_history(self,migrated,s.events,int(s.minute)): return reject_line(1944)
	if not Realtime.StatusSkill.valid_new_history(self,migrated,s.events,int(s.minute)): return reject_line(1945)
	if not Realtime.Items.valid_history(self,migrated,s.events): return reject_line(1946)
	if not Realtime.Group.valid_history(restored_duels,s.events): return reject_line(1947)
	if not Realtime.CopySkill.valid_history(self,restored_duels,s.events,migrated): return reject_line(1948)
	if not Realtime.TransformSkill.valid_history(self,restored_duels,migrated,s.events): return reject_line(1949)
	if not Realtime.Program.valid_research_receipts(migrated,s.events) or not Realtime.Program.valid_chain_history(migrated,s.events): return reject_line(1950)
	var restored_tribes:Variant=s.get("tribes",{}); var tribe_counter:Variant=s.get("next_tribe",1)
	if not Tribes.valid(restored_tribes,migrated,int(s.minute),tribe_counter): return reject_line(1952)
	for g in restored_tribes.values():
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty() and not s.resources.has(mission.resource): return reject_line(1955)
		var challenge:Dictionary=g.get("challenge",{})
		if not challenge.is_empty():
			if not restored_duels.has(challenge.session): return reject_line(1958)
			var pair:Array=restored_duels[challenge.session].ids
			if pair.size()!=2 or challenge.challenger not in pair or challenge.incumbent not in pair: return reject_line(1960)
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
	duels=restored_duels.duplicate(true); next_duel=int(duel_counter)
	activities=sessions; next_activity=activity_counter
	minute=int(s.minute); next_uid=int(s.next_uid); resources=s.resources.duplicate(true); animals=migrated; water_cells=s.water_cells.duplicate(true); events=s.events.duplicate(true); totals=s.totals.duplicate(true); rng.seed=int(s.rng_seed); rng.state=int(s.rng_state); initialized=true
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
	Habitat.install(self)
	Habitat.install_bird_cover(self)
	Nests.migrate(self)
	_rebuild_geometry()
	Entities.install(self,false)
	if caves_enabled and not Caves.install(self): return reject_line(2001)
	if rodent_family_enabled and not kanto_test_profile and not Rodents.install(self): return reject_line(2002)
	return true
