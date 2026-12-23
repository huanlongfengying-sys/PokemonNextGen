extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var OUT:=OS.get_environment("HABITAT_QA_OUT")
var trace_species:=OS.get_environment("HABITAT_QA_TRACE").split(",",false)
var DAYS:int=maxi(2,int(OS.get_environment("HABITAT_QA_DAYS")))
func _initialize():call_deferred("run")
func bump(d:Dictionary,k:String,n:int=1)->void:d[k]=int(d.get(k,0))+n
func run():
	var id:=OS.get_environment("HABITAT_QA_REGION")
	if OUT!="" and not OUT.ends_with("/"):OUT+="/"
	if OUT!="" and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)):print("QA_OUTPUT_DIR_MISSING");quit(2);return
	if id=="":id="8,5"
	var w:=S.create_at_epoch(id,360*96)
	if w==null:print("SOAK_ERROR initial creation");quit(2);return
	for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","persistent_motion_deadlines","mixed_motion_deadlines","local_rare_motion"]:w.set_meta(k,true)
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("lod_motion_stride",6);w.cohort_focus_changed()
	var start_minute:int=w.minute;var start_clock:=S.clock(w);var initial:Dictionary=w.snapshot()
	var goal:=start_clock+DAYS*1440*96
	var observed:=0;var severe:=0;var worst:Dictionary={};var dead_by:Dictionary={};var checkpoints:Dictionary={};var initial_species:Dictionary={}
	for a in initial.animals.values():
		if a.alive and not a.is_egg:bump(initial_species,a.species_id)
	var initial_ids:Array=initial.animals.keys();print("FOUNDERS ",JSON.stringify(initial.animals.values().map(func(a):return {"uid":a.uid,"species":a.species_id,"gender":a.gender,"cell":a.cell})));initial={}
	var t:=Time.get_ticks_usec();var next_day:=1;var reported:Dictionary={}
	var daily_severe:=0;var daily_observed:=0;var rows:Array=[];var bad_days:Array=[]
	print("SOAK_START ",JSON.stringify({"region":id,"days":DAYS,"start_minute":start_minute,"initial_species":initial_species,"initial_population":initial_ids.size(),"clock_goal":goal}))
	while S.clock(w)<goal:
		var end:=mini(goal,S.clock(w)+480)
		while not S.advance_native_toward(w,end,0):pass
		var elapsed:int=w.minute-start_minute
		if elapsed%60==0 and not trace_species.is_empty():
			var e:Array=w.events.filter(func(row):return row.minute>w.minute-60 and row.kind in ["survival_contact_rejected","survival_navigation_stalled","regional_migration_started","remote_cohort_hunt","remote_branch_departure","remote_bird_courtship_progress","remote_nursery_clutch","nest_material","cohort_bout_action"])
			for event in e:print("BIRD_EVENT ",JSON.stringify(event))
		if elapsed%60==0:
			var records:Dictionary=w.animals.duplicate(false)
			w.HabitatOwner.snapshot_records(w,records)
			for a in records.values():
				if not trace_species.is_empty() and (not a.alive or a.species_id in trace_species):
					if not a.alive and not reported.has(a.uid):
						reported[a.uid]=true
						print("ACTOR_DEATH ",JSON.stringify({"minute":w.minute,"actor":a,"events":w.events.filter(func(e):return e.uid==a.uid or e.get("data",{}).get("prey","")==a.uid or e.get("data",{}).get("target","")==a.uid)}))
					elif a.alive and w.minute%120==0:
						print("ACTOR_STATE ",JSON.stringify({"minute":w.minute,"uid":a.uid,"species":a.species_id,"gender":a.gender,"cell":a.cell,"hp":a.hp,"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"activity":a.activity,"attached":a.attached,"seed_eaten":a.get("seed_eaten",0),"fruit_credit":a.get("bird_fruit_credit",0),"body_temperature":a.get("body_temperature",0),"target":a.get("target",""),"memory":a.get("memory",[]),"recent":w.events.filter(func(e):return e.uid==a.uid).slice(-5)}))
				if not a.alive or a.is_egg:continue
				observed+=1;daily_observed+=1
				if a.hunger>=95 or a.thirst>=95:
					severe+=1;daily_severe+=1;bump(worst,a.species_id)
		if elapsed<next_day*1440:continue
		var s:Dictionary=w.snapshot();var living:=0;var eggs:=0;var dead:=0;var species:Dictionary={};var underground:=0;var fish:=0;var ripe:=0;var stocks:Dictionary={};var capacities:Dictionary={};var rivers:=0;var river_water:=0;var river_food:=0;var eroded:=0;var ripe_berries:=0;var ripe_fruit:=0;var fertile_plant:=0;var plant_count:=0;var readiness:Dictionary={}
		dead_by={}
		for a in s.animals.values():
			if not a.alive:dead+=1;bump(dead_by,a.species_id);continue
			if a.is_egg:eggs+=1;continue
			living+=1;bump(species,a.species_id)
			if w.Courtship.ready(w,a):bump(readiness,a.species_id+":"+a.gender)
			if a.has("underground"):
				underground+=1
				if w.Profiles.aquatic_resident(a):fish+=1
		for r in s.resources.values():
			bump(stocks,r.kind,int(r.stock));bump(capacities,r.kind,int(r.capacity))
			if r.kind in ["tree","shrub"]:
				var e:Dictionary=r.get("environment",{});var soil:Dictionary=s.soil.get(w.key(w.pos(r.cell)),{})
				plant_count+=1
				if e.get("health",0)>=45 and soil.get("fertility",0)>=10:fertile_plant+=1
				var fruit:int=int(e.get("products",{}).get("fruit",0))
				if w.Entities.Berries.is_plant(r):ripe_berries+=fruit
				else:ripe_fruit+=fruit
		for c in s.caves.values():
			if not c.has("river"):continue
			rivers+=1;river_water+=int(c.river.stock);eroded+=int(c.river.get("eroded",0))
			for n in c.river.get("food",{}).values():river_food+=int(n)
		var extinct:Array=initial_species.keys().filter(func(sp):return not species.has(sp))
		var retained:bool=initial_ids.all(func(uid):return s.animals.has(uid) or s.get("population_retired",{}).has(uid))
		var row:Dictionary={"day":next_day,"minute":w.minute,"living":living,"eggs":eggs,"dead":dead,"births":w.totals.births,"hatches":w.totals.hatches,"deaths":w.totals.deaths,"species":species,"initial_species_absent":extinct,"dead_by":dead_by,"severe":daily_severe,"observed":daily_observed,"cumulative_severe":severe,"cumulative_observed":observed,"active_records":w.animals.size(),"archived_records":w.habitat_records.size(),"groups":w.habitat_groups.size(),"underground":underground,"aquatic_underground":fish,"rivers":rivers,"river_water":river_water,"river_food":river_food,"eroded":eroded,"stock":stocks,"capacity":capacities,"retained":retained,"elapsed_ms":(Time.get_ticks_usec()-t)/1000.0}
		row.merge({"weather":w.Climate.daily(w).weather,"season":w.Climate.daily(w).season,"air_temperature":w.Climate.air_temperature(w),"snow_input":w.totals.get("soil_snow",0),"snow_melt":w.totals.get("soil_snow_melt",0),"ripe_berries":ripe_berries,"ripe_fruit":ripe_fruit,"fertile_plant":fertile_plant,"plant_count":plant_count,"ready":readiness,"diglett_capacity":w.RegionalGeneration.capacity_report(w,"DIGLETT"),"eevee_capacity":w.RegionalGeneration.capacity_report(w,"EEVEE")})
		if next_day in [1,10,30,60,100] or next_day==DAYS:
			var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(s)))
			var ok:bool=restored!=null
			row["restore"]=ok;checkpoints[str(next_day)]=ok
			if not ok and OUT!="":
				var f:=FileAccess.open(OUT+"failed-"+id+"-day"+str(next_day)+".json",FileAccess.WRITE)
				if f!=null:f.store_string(JSON.stringify(s));f.close()
		if not retained or daily_severe>ceili(daily_observed*0.01):bad_days.append(next_day)
		rows.append(row);print("SOAK_DAY ",JSON.stringify(row))
		if OUT!="":
			var report:=FileAccess.open(OUT+"daily-"+id+".json",FileAccess.WRITE)
			if report!=null:report.store_string(JSON.stringify(rows));report.close()
		next_day+=1;daily_severe=0;daily_observed=0
		# Keep the actual process responsive and release transient QA data.
		await process_frame
	var result:Dictionary={"region":id,"completed_days":next_day-1,"severe":severe,"observed":observed,"worst":worst,"bad_days":bad_days,"checkpoints":checkpoints,"final":rows.back(),"elapsed_ms":(Time.get_ticks_usec()-t)/1000.0}
	result.ok=next_day==DAYS+1 and severe<=ceili(observed*0.01) and checkpoints.values().all(func(v):return v) and rows.all(func(row):return row.retained)
	if OUT!="":
		var out:=FileAccess.open(OUT+"result-"+id+".json",FileAccess.WRITE)
		if out!=null:out.store_string(JSON.stringify(result));out.close()
	print("SOAK_RESULT ",JSON.stringify(result));quit(0 if result.ok else 1)
