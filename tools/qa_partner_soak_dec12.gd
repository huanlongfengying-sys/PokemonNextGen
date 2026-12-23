extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const P=preload("res://runtime/ecology/ecology_partner.gd")
const OUT="res://qa_reports/partner_soak_dec12.json"
const CHECKPOINT="res://qa_reports/partner_soak_checkpoint_dec12.json"
func _initialize()->void:call_deferred("run")
func sample(w,first:Dictionary)->Dictionary:
	var rows:Dictionary=w.animals.duplicate(false)
	w.HabitatOwner.snapshot_records(w,rows)
	var result={"living":0,"eggs":0,"dead":0,"hidden":0,"shiny":0,"talented":0,"rare_parents":0,"founder_rare_alive":0,"births":w.totals.births,"hatches":w.totals.hatches,"deaths":w.totals.deaths,"death_causes":{},"rare_dead":0,"max_level":0,"hidden_with_parents":0}
	for a in rows.values():
		if not a.alive:
			result.dead+=1
			var cause:String=a.get("meat",{}).get("cause","unknown")
			for e in a.get("memories",[]):
				if e.kind=="death":cause=e.data.get("cause",cause)
			result.death_causes[cause]=int(result.death_causes.get(cause,0))+1
			if first.has(a.uid):result.rare_dead+=1
			continue
		if a.is_egg:result.eggs+=1;continue
		if a.species_id=="HUMAN":continue
		result.living+=1
		result.max_level=maxi(result.max_level,int(a.level))
		var spec:Dictionary=w.individual.species(a)
		var hidden:bool=a.ability in spec.get("hidden_abilities",[]) and a.ability not in spec.get("abilities",[])
		var rare:bool=hidden or a.shiny or not P.appraisal(w,a).is_empty()
		result.hidden+=int(hidden);result.shiny+=int(a.shiny);result.talented+=int(rare)
		if hidden and not a.get("parents",[]).is_empty():result.hidden_with_parents+=1
		if rare and not a.get("parents",[]).is_empty():result.rare_parents+=1
		if first.has(a.uid):result.founder_rare_alive+=1
	return result
func run()->void:
	var region:="8,5"
	var resumed:Dictionary={}
	if "resume" in OS.get_cmdline_user_args() and FileAccess.file_exists(CHECKPOINT):
		var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(CHECKPOINT))
		if raw is Dictionary:resumed=raw
	var w=S.create_at_epoch(region,360*96) if resumed.is_empty() else S.restore_native(region,resumed.snapshot)
	if w==null:quit(2);return
	for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","persistent_motion_deadlines","mixed_motion_deadlines","local_rare_motion"]:w.set_meta(k,true)
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("lod_motion_stride",6);w.cohort_focus_changed()
	var base:int=int(resumed.get("base",w.minute))
	var first:Dictionary=resumed.get("first",{})
	var records:Dictionary=w.animals.duplicate(false);w.HabitatOwner.snapshot_records(w,records)
	if resumed.is_empty():
		for a in records.values():
			if a.alive and not a.is_egg and not P.appraisal(w,a).is_empty():first[a.uid]=true
	var report:Array=resumed.get("daily",[sample(w,first).merged({"day":0,"minute":w.minute})])
	var start:=Time.get_ticks_msec();var day:=int((w.minute-base)/1440)
	print("PARTNER_SOAK_START ",JSON.stringify(report.back())," resume_minute=",w.minute)
	while day<100 and Time.get_ticks_msec()-start<45000:
		var goal:=S.clock(w)+480
		while not S.advance_native_toward(w,goal,0):pass
		var d:=int((w.minute-base)/1440)
		if d>day:
			day=d;var row:=sample(w,first).merged({"day":day,"minute":w.minute});report.append(row)
			print("PARTNER_SOAK_DAY ",JSON.stringify(row))
		if w.minute%60==0:await process_frame
	var snapshot:Dictionary=w.snapshot()
	var restored=S.restore_native(region,JSON.parse_string(JSON.stringify(snapshot)))
	var summary={"completed_days":day,"elapsed_minutes":w.minute-base,"initial_rare":first.size(),"end":sample(w,first),"reload":restored!=null,"daily":report}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT).get_base_dir())
	var file:=FileAccess.open(OUT,FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(summary));file.close()
	var cp:=FileAccess.open(CHECKPOINT,FileAccess.WRITE)
	if cp!=null:cp.store_string(JSON.stringify({"region":region,"base":base,"first":first,"snapshot":snapshot,"daily":report}));cp.close()
	print("PARTNER_SOAK_RESULT ",JSON.stringify(summary.merged({"daily":report.size()},true)))
	quit(0 if restored!=null and day==100 else 1)
