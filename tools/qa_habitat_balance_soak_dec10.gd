extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var days:=maxi(1,int(OS.get_environment("HABITAT_QA_DAYS")))
func _initialize():call_deferred("run")
func run():
	var id:="8,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	for k in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","persistent_motion_deadlines","mixed_motion_deadlines","local_rare_motion"]:w.set_meta(k,true)
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("lod_motion_stride",6);w.cohort_focus_changed()
	var start:=S.clock(w);var goal:=start+days*1440*96
	var init:Dictionary=w.snapshot();var ids:Array=init.animals.keys();init={}
	var severe:=0;var observed:=0;var day:=0;var minute:=w.minute;var worst:Dictionary={};var start_us:=Time.get_ticks_usec()
	print("BALANCE_SOAK_START ",JSON.stringify({"days":days,"initial":ids.size(),"goal":goal,"region":id}))
	while S.clock(w)<goal:
		var end:=mini(goal,S.clock(w)+480)
		while not S.advance_native_toward(w,end,0):pass
		var elapsed:int=w.minute-minute
		if elapsed%60==0:
			var records:Dictionary=w.animals.duplicate(false)
			w.HabitatOwner.snapshot_records(w,records)
			for a in records.values():
				if not a.alive or a.is_egg:continue
				observed+=1
				if a.hunger>=95 or a.thirst>=95:
					severe+=1;worst[a.species_id]=int(worst.get(a.species_id,0))+1
		if elapsed<(day+1)*1440:continue
		day+=1
		var s:Dictionary=w.snapshot();var living:=0;var eggs:=0;var species:Dictionary={};var stocks:Dictionary={}
		for a in s.animals.values():
			if not a.alive:continue
			if a.is_egg:eggs+=1;continue
			living+=1;species[a.species_id]=int(species.get(a.species_id,0))+1
		for r in s.resources.values():stocks[r.kind]=int(stocks.get(r.kind,0))+int(r.stock)
		print("BALANCE_SOAK_DAY ",JSON.stringify({"day":day,"living":living,"eggs":eggs,"births":w.totals.births,"deaths":w.totals.deaths,"species":species,"stocks":stocks,"severe":severe,"observed":observed,"fruit_budget":w.RegionalGeneration.capacity_report(w,"CLEFAIRY").land_supply[4],"elapsed_ms":(Time.get_ticks_usec()-start_us)/1000.0}))
		await process_frame
	var s:Dictionary=w.snapshot()
	var retained:bool=ids.all(func(uid):return s.animals.has(uid) or s.get("population_retired",{}).has(uid))
	var restored:bool=S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null
	var complete:bool=S.clock(w)==goal and day==days and not w.biology_pending()
	var ok:bool=complete and retained and restored and observed>0 and float(severe)<=float(observed)*0.01
	print("BALANCE_SOAK_RESULT ",JSON.stringify({"ok":ok,"complete":complete,"days":day,"retained":retained,"restore":restored,"observed":observed,"severe":severe,"worst":worst,"births":w.totals.births,"deaths":w.totals.deaths,"elapsed_ms":(Time.get_ticks_usec()-start_us)/1000.0}))
	quit(0 if ok else 1)
