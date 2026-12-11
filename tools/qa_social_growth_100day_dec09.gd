extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const OUT="res://.motion-unification/social-growth-100day-dec09/"
var worlds:Dictionary={}
const days:=100
var founders:Dictionary={}
var tracked:Dictionary={}
var transfers:=0
var rejected:=0
var severe:=0
var observed:=0
var rows:Array=[]
var reversals:=0
var premature:=0
var deaths_seen:Dictionary={}
var death_causes:Dictionary={}
var survey_depth:Dictionary={}
var discovered:Dictionary={}
var family_founders:Dictionary={}
var daily_observed:=0
var daily_severe:=0
var critical_species:Dictionary={}
var start_usec:=0
var checkpoint_results:Dictionary={}
var discovery_population:=0
var initial_population:=0
var daily_resources:Dictionary={}
var growth_events:Dictionary={}
var exp_sources:Dictionary={}
var event_seen:Dictionary={}
var previous_levels:Dictionary={}
var level_increases:=0
var max_level_ever:=0
var ever_dominant:Dictionary={}
var ever_chief:Dictionary={}
func observe_social(model,id:String)->void:
	var current:Dictionary={}
	for e in model.events:
		if e.minute<model.minute-5:continue
		if e.kind not in ["experience_gained","tribe_formed","tribe_leader_elected","tribe_leader_left","tribe_split","tribe_challenge","tribe_challenge_resolved","remote_tribe_challenge_resolved","remote_territory_encounter","strategic_contest_learned","evolution"]:continue
		var k:String=str(e.minute)+"|"+e.uid+"|"+e.kind+"|"+JSON.stringify(e.data)
		current[k]=true
		if event_seen.get(id,{}).has(k):continue
		bump(growth_events,e.kind)
		if e.kind=="experience_gained":bump(exp_sources,str(e.data.get("reason","unknown")),int(e.data.get("amount",0)))
	event_seen[id]=current

func bump(d:Dictionary,k:String,n:int=1)->void:d[k]=int(d.get(k,0))+n
func record_death(uid:String,data:Dictionary,id:String,minute:int)->void:
	if deaths_seen.has(uid):return
	deaths_seen[uid]=true
	var cause:String=data.get("cause","unknown")
	bump(death_causes,cause)
	print("MULTI_DEATH ",JSON.stringify({"region":id,"uid":uid,"minute":minute,"data":data}))
func discover(w,id:String)->void:
	var roster:Dictionary={}
	for a in w.animals.values():
		if not a.alive:continue
		discovery_population+=1
		discovered[a.uid]=a.species_id;previous_levels[a.uid]=int(a.level)
		bump(roster,a.species_id)
		var family:String=w.Profiles.get_profile(a).get("tribe_family",a.species_id)
		bump(family_founders,family)
	print("DISCOVERY ",JSON.stringify({"region":id,"minute":w.minute,"founders":roster,"total_discovered_founders":discovery_population}))
func resource_report(model,snap:Dictionary)->Dictionary:
	var stock:Dictionary={};var capacity:Dictionary={};var vegetation:Dictionary={}
	var berry_plants:=0;var berry_ripe:=0;var edible_ripe:=0;var ordinary_fruit:=0;var loose_berry:=0;var loose_edible:=0;var fresh:=0;var marine:=0
	var river_water:=0;var river_food:=0;var rivers:=0;var erosion:=0
	var berry_rows:Dictionary=model.Entities.Berries.rows()
	for r in snap.resources.values():
		bump(stock,r.kind,int(r.stock));bump(capacity,r.kind,int(r.capacity))
		var e:Dictionary=r.get("environment",{})
		var bid:String=model.Entities.Berries.id_of(r)
		if r.kind in ["tree","shrub","flower","grass"] and float(e.get("health",100))>0:bump(vegetation,r.kind)
		if r.kind in ["tree","shrub"] and float(e.get("health",100))>0:
			var fruit:int=e.get("products",{}).get("fruit",0)
			if berry_rows.has(bid):
				berry_plants+=1;berry_ripe+=fruit
				if berry_rows[bid].get("wild_food",true):edible_ripe+=fruit
			else:ordinary_fruit+=fruit
		if r.kind=="berry":
			loose_berry+=int(r.stock)
			if berry_rows.get(bid,{}).get("wild_food",false):loose_edible+=int(r.stock)
		if r.kind=="water":
			if e.get("water_medium","fresh")=="fresh":fresh+=int(r.stock)
			else:marine+=int(r.stock)
	for c in snap.caves.values():
		if not c.has("river"):continue
		rivers+=1;river_water+=int(c.river.stock);erosion+=int(c.river.get("eroded",0))
		for n in c.river.get("food",{}).values():river_food+=int(n)
	return {"stock":stock,"capacity":capacity,"vegetation":vegetation,"berry_plants":berry_plants,"berry_ripe":berry_ripe,"edible_ripe":edible_ripe,"ordinary_fruit":ordinary_fruit,"loose_berry":loose_berry,"loose_edible":loose_edible,"freshwater":fresh,"marine_water":marine,"rivers":rivers,"river_water":river_water,"river_food":river_food,"river_eroded":erosion}

func _initialize():call_deferred("run")
func configure(w):
	w.set_meta("regional_migration_enabled",false)
	for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","persistent_motion_deadlines","mixed_motion_deadlines","local_rare_motion"]:w.set_meta(k,true)
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("lod_motion_stride",6);w.cohort_focus_changed()
func known()->Dictionary:
	var result:Dictionary={}
	for w in worlds.values():
		for table in [w.animals,w.habitat_records,w.population_retired,w.trainers]:
			for uid in table:result[uid]=true
	return result
func commit_departures(goal:int)->bool:
	# Same production transfer contract, no test-only teleport. New regions
	# are discovered on the actual departure clock, just like the worker.
	for id in worlds.keys():
		var w=worlds[id]
		var pending:Array=[]
		for uid in w.animals:
			if w.animals[uid].has("region_journey") and T.M.ready(w,w.animals[uid]):pending.append(uid)
		for uid in pending:
			w=worlds[id]
			if not w.animals.has(uid) or not T.M.ready(w,w.animals[uid]):continue
			var target:String=w.animals[uid].region_journey.to
			if not worlds.has(target):
				var dest:=S.create_at_epoch(target,goal)
				if dest==null:print("MULTI_BLOCKER no native discovery ",target);return false
				worlds[target]=dest;discover(dest,target);configure(dest)
			var tx:=T.prepare(w,worlds[target],id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known(),true)
			if not tx.ok:tx=T.prepare(w,worlds[target],id,target,"wild",uid,Vector2i.ZERO,Vector2i(-1,-1),known())
			if not tx.ok:
				rejected+=1
				w.animals[uid].erase("region_journey");w.animals[uid].last_region_move=w.minute
				print("MULTI_REJECT ",JSON.stringify({"uid":uid,"from":id,"to":target,"reason":tx.reason,"minute":w.minute}))
				continue
			for moved_uid in tx.uids:
				var old:Dictionary=w.animals[moved_uid];var arrival:Dictionary=old.get("regional_arrival",{})
				var reverse:bool=arrival.get("from","")==target and w.minute-int(arrival.get("minute",-100000))<1440
				var short:bool=reverse and int(survey_depth.get(moved_uid,{}).get("depth",0))<T.M.ARRIVAL_SURVEY_RADIUS
				reversals+=int(reverse);premature+=int(short and old.hunger<95 and old.thirst<95)
				print("MIGRANT ",JSON.stringify({"uid":moved_uid,"species":old.species_id,"minute":w.minute,"from":id,"to":target,"hunger":old.hunger,"thirst":old.thirst,"return":reverse,"short":short,"arrival_age":w.minute-int(arrival.get("minute",w.minute))}))
			for moved_uid in tx.uids:survey_depth[moved_uid]={"minute":tx.destination.minute,"depth":0}
			worlds[id]=tx.source;worlds[target]=tx.destination
			configure(tx.source);configure(tx.destination);transfers+=tx.uids.size()
			print("MULTI_TRANSFER ",JSON.stringify({"uids":tx.uids,"from":id,"to":target,"minute":tx.source.minute}))
	return true
func run():
	var root_id:="8,5";var w:=S.create_at_epoch(root_id,360*96)
	if w==null:quit(2);return
	worlds[root_id]=w;discover(w,root_id);initial_population=discovery_population
	for a in w.animals.values():
		founders[a.uid]=a.species_id
		if a.species_id=="VENONAT":tracked[a.uid]=a.gender
	configure(w)
	var start:=S.clock(w);var now:=start;start_usec=Time.get_ticks_usec()
	print("MULTI_START ",JSON.stringify({"days":days,"root":root_id,"initial_population":initial_population,"initial_species":family_founders,"start":w.minute}))

	while now<start+days*1440*96:
		now+=480
		for id in worlds.keys():
			var model=worlds[id]
			while not S.advance_native_toward(model,now,0):pass
			for table in [model.animals,model.habitat_records]:
				for actor in table.values():
					if not actor.alive or not actor.has("regional_arrival"):continue
					var a:Dictionary=actor.regional_arrival
					var depth:int=T.M.entry_depth(model,actor,model.pos(actor.cell))
					var row:Dictionary=survey_depth.get(actor.uid,{"minute":a.minute,"depth":0})
					if int(row.minute)!=int(a.minute):row={"minute":a.minute,"depth":0}
					row.depth=maxi(int(row.depth),depth);survey_depth[actor.uid]=row
			observe_social(model,id)
			for event in model.events:
				if event.kind!="death" or deaths_seen.has(event.uid):continue
				record_death(event.uid,event.data,id,event.minute)
		if not commit_departures(now):quit(2);return
		if worlds.size()!=1:print("UNEXPECTED_REGION_CHANGE");quit(2);return
		var elapsed:=int((now-start)/96)
		if elapsed%60==0:
			for id in worlds:
				var model=worlds[id];var records:Dictionary=model.animals.duplicate(false);model.HabitatOwner.snapshot_records(model,records)
				for a in records.values():
					if not a.alive or a.is_egg:continue
					observed+=1;daily_observed+=1
					if a.hunger>=95 or a.thirst>=95:
						severe+=1;daily_severe+=1;bump(critical_species,a.species_id)
		if elapsed%60==0:
			var mem:Dictionary=OS.get_memory_info()
			var free:int=mem.get("free",-1)
			if free>0 and free<1610612736:
				print("MULTI_BLOCKER ",JSON.stringify({"reason":"host_memory_below_1_5GiB","elapsed_minutes":elapsed,"available_bytes":free,"regions":worlds.size()}));quit(3);return
		if elapsed%1440!=0:continue
		var states:Dictionary={};var live:=0;var eggs:=0;var deaths:=0;var births:=0;var species:Dictionary={};var vn:Dictionary={};var originals:=0;var families:Dictionary={};var egg_families:Dictionary={};var regions:Dictionary={};var retired_alive:=0;var all_originals_alive:=0;var underground:=0;var aquatic_underground:=0;var hatches:=0
		var histogram:Dictionary={};var bands:Dictionary={};var leaders:Array=[];var dominants:Array=[];var strongest:Array=[];var exp_total:=0;var tribes_total:=0;var species_levels:Dictionary={}
		for id in worlds:
			var model=worlds[id];var snap:Dictionary=model.snapshot();states[id]=snap
			deaths+=int(model.totals.deaths);births+=int(model.totals.births);hatches+=int(model.totals.hatches)
			var local:Dictionary=resource_report(model,snap)
			local["living"]=0;local["eggs"]=0;local["species"]={};local["families"]={};local["births"]=int(model.totals.births);local["deaths"]=int(model.totals.deaths);local["active_records"]=model.animals.size();local["archived_records"]=model.habitat_records.size();local["groups"]=model.habitat_groups.size()
			for a in snap.get("population_retired",{}).values():
				if a.alive:retired_alive+=1
			regions[id]=local
			exp_total+=int(snap.totals.get("exp_earned",0))
			tribes_total+=snap.tribes.size()
			for g in snap.tribes.values():
				if g.leader=="" or not snap.animals.has(g.leader):continue
				var leader:Dictionary=snap.animals[g.leader]
				if not leader.alive:continue
				ever_chief[g.leader]=true
				leaders.append({"uid":g.leader,"species":leader.species_id,"level":leader.level,"region":id,"members":g.members.size(),"since":g.leader_since,"territory":g.get("territory",[]),"goal":g.get("strategy",{}).get("goal","")})
			for a in snap.animals.values():
				if tracked.has(a.uid):vn[a.uid]={"region":id,"alive":a.alive,"hunger":a.hunger,"hp":a.hp,"cell":a.cell,"species":a.species_id}
				if not a.alive:
					if not deaths_seen.has(a.uid):
						for m in a.get("memories",[]):
							if m.get("kind","")=="death":record_death(a.uid,m.get("data",{}),id,int(m.get("minute",model.minute)));break
					continue
				var fam:String=model.Profiles.get_profile(a).get("tribe_family",a.species_id)
				if a.is_egg:eggs+=1;local.eggs+=1;bump(egg_families,fam);continue
				var level:int=a.level
				bump(histogram,str(level));bump(bands,model.Experience.strength_band(level));max_level_ever=maxi(max_level_ever,level)
				if previous_levels.has(a.uid):level_increases+=maxi(0,level-int(previous_levels[a.uid]))
				previous_levels[a.uid]=level
				var stats:Dictionary=species_levels.get(a.species_id,{"min":level,"max":level,"total":0,"count":0})
				stats.min=mini(int(stats.min),level);stats.max=maxi(int(stats.max),level);stats.total+=level;stats.count+=1;species_levels[a.species_id]=stats
				strongest.append({"uid":a.uid,"species":a.species_id,"level":level,"exp":a.exp,"region":id})
				if a.has("strategic_self"):
					var inf:Dictionary=model.Tribes.Strategy.influence(model,a)
					if inf.active:ever_dominant[a.uid]=true;dominants.append({"uid":a.uid,"species":a.species_id,"level":level,"region":id,"cave":a.strategic_self.get("cave",""),"center":a.strategic_self.center,"evidence":inf})
				live+=1;local.living+=1;bump(species,a.species_id);bump(families,fam);bump(local.species,a.species_id);bump(local.families,fam)
				if discovered.has(a.uid):all_originals_alive+=1
				if a.has("underground"):
					underground+=1
					if model.Profiles.aquatic_resident(a):aquatic_underground+=1
				if founders.has(a.uid):originals+=1
		var directory:=S.identity_directory(states)
		var ok:bool=directory.get("ok",false) and discovered.keys().all(func(uid):return directory.owners.has(uid))
		if int(elapsed/1440) in [1,10,30,60,100,days]:
			for id in states:
				if S.restore_native(id,JSON.parse_string(JSON.stringify(states[id])),directory.get("known",{}))==null:ok=false
			checkpoint_results[str(int(elapsed/1440))]=ok
		var row:Dictionary={"day":int(elapsed/1440),"regions":worlds.size(),"living":live,"eggs":eggs,"births":births,"deaths":deaths,"originals_alive":originals,"venonat":vn,"species":species,"transfers":transfers,"rejected":rejected,"severe":severe,"observed":observed,"identity_ok":ok,"recent_reversals":reversals,"premature_reversals":premature,"death_causes":death_causes.duplicate()}
		row.merge({"discovered_founders":discovery_population,"all_founders_alive":all_originals_alive,"newborn_hatches":hatches,"retired_alive":retired_alive,"population_balance_delta":discovery_population+births-deaths-live-eggs-retired_alive,"families":families,"egg_families":egg_families,"absent_discovered_families":family_founders.keys().filter(func(f):return not families.has(f) and not egg_families.has(f)),"daily_severe":daily_severe,"daily_observed":daily_observed,"critical_species":critical_species.duplicate(),"deaths_unclassified":deaths-deaths_seen.size(),"underground":underground,"aquatic_underground":aquatic_underground,"region_details":regions,"elapsed_ms":(Time.get_ticks_usec()-start_usec)/1000.0,"memory_bytes":OS.get_static_memory_usage(),"host_memory":OS.get_memory_info()})
		strongest.sort_custom(func(a,b):return a.level>b.level if a.level!=b.level else a.exp>b.exp)
		row.merge({"level_histogram":histogram,"strength_bands":bands,"max_level_ever":max_level_ever,"top_level":strongest.slice(0,20),"species_levels":species_levels,"observed_level_increases":level_increases,"experience_total":exp_total,"observed_exp_sources":exp_sources.duplicate(),"social_events":growth_events.duplicate(),"tribes":tribes_total,"ever_chiefs":ever_chief.size(),"ever_dominants":ever_dominant.size(),"leaders":leaders,"regional_dominants":dominants})
		daily_observed=0;daily_severe=0
		rows.append(row);print("MULTI_DAY ",JSON.stringify(row))
		var f:=FileAccess.open(OUT+"daily.json",FileAccess.WRITE);f.store_string(JSON.stringify(rows));f.close()
		if not ok:quit(1);return
		await process_frame
	var result:Dictionary={"days":days,"scope":"single_region_closed_migration","checkpoints":checkpoint_results,"final":rows.back(),"ok":severe<=ceili(float(observed)*0.01) and transfers==0 and premature==0 and tracked.keys().all(func(uid):return rows.back().venonat.get(uid,{}).get("alive",false)) and deaths_seen.size()==int(rows.back().deaths) and rows.all(func(r):return r.identity_ok and int(r.population_balance_delta)==0)}
	var report:=FileAccess.open(OUT+"result.json",FileAccess.WRITE)
	if report!=null:report.store_string(JSON.stringify(result));report.close()
	print("MULTI_RESULT ",JSON.stringify(result));quit(0 if result.ok else 1)
