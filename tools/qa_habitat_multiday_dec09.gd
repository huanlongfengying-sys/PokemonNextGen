extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func run():
	var id:=OS.get_environment("HABITAT_QA_REGION")
	if id=="":id="7,5"
	var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","persistent_motion_deadlines","mixed_motion_deadlines","local_rare_motion"]:w.set_meta(k,true)
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("lod_motion_stride",6);w.cohort_focus_changed()
	var days:=maxi(2,int(OS.get_environment("HABITAT_QA_DAYS")))
	var goal:=S.clock(w)+days*1440*96;var severe:=0;var observed:=0;var initial:Array=w.snapshot().animals.keys();var t:=Time.get_ticks_usec();var worst:Dictionary={}
	while S.clock(w)<goal:
		var end:=mini(goal,S.clock(w)+480)
		while not S.advance_native_toward(w,end,0):pass
		if w.minute%60!=0:continue
		for a in w.snapshot().animals.values():
			if not a.alive or a.is_egg:continue
			observed+=1
			if a.hunger>=95 or a.thirst>=95:severe+=1;worst[a.species_id]=int(worst.get(a.species_id,0))+1
			if "--trace-shortage" in OS.get_cmdline_user_args() and a.species_id in ["ONIX","EEVEE"] and w.minute%360==0:print("SHORTAGE ",JSON.stringify({"minute":w.minute,"uid":a.uid,"hunger":a.hunger,"thirst":a.thirst,"cell":a.cell,"energy":a.energy,"cave":a.get("underground",{}),"journey":a.get("region_journey",{})}))
	var s:Dictionary=w.snapshot();var retained:bool=initial.all(func(uid):return s.animals.has(uid) or s.get("population_retired",{}).has(uid));var restore:bool=S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null
	var ok:bool=S.clock(w)==goal and retained and restore and severe<=ceili(observed*0.01)
	print("HABITAT_DAY_RESULT ",JSON.stringify({"ok":ok,"region":id,"days":days,"elapsed_ms":(Time.get_ticks_usec()-t)/1000.0,"retained":retained,"restore":restore,"severe":severe,"observed":observed,"worst":worst,"active":w.animals.size(),"archived":w.habitat_records.size(),"meals":w.habitat_meals,"drinks":w.habitat_drinks,"births":w.habitat_births,"deaths":w.totals.deaths,"events":w.habitat_group_events}));quit(0 if ok else 1)
