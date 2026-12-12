extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Owner=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func _initialize():call_deferred("run")
func run():
	var id:="7,5"
	var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	for key in ["habitat_owner_enabled","local_cohort_policy","remote_cohort_enabled","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled"]:w.set_meta(key,true)
	w.set_meta("live_archive_enabled",false);w.set_meta("cohort_clock_enabled",false);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var initial:Array=w.animals.keys()
	Owner.admit(w)
	w.perf_collect=true
	var peaks:Dictionary={};var counts:Dictionary={};var total:=0;var start:=Time.get_ticks_usec()
	for i in range(48):
		w.begin_biology()
		while w.biology_pending():
			var stage:int=w.bio_stage
			var tail:int=w.habitat_phase.get("birth_stage",-1)
			w.perf_times.clear()
			var t:=Time.get_ticks_usec()
			w.advance_biology(1)
			var elapsed:=Time.get_ticks_usec()-t
			if stage==13:
				for k in w.perf_times:
					if str(k).begins_with("habitat_"):
						peaks[k]=maxi(int(peaks.get(k,0)),int(w.perf_times[k]));counts[k]=int(counts.get(k,0))+int(w.perf_times[k])
				var k:=str(tail)
				peaks[k]=maxi(int(peaks.get(k,0)),elapsed)
				counts[k]=int(counts.get(k,0))+1;total+=elapsed
	var elapsed:=Time.get_ticks_usec()-start
	var snap:Dictionary=w.snapshot()
	var digest:=JSON.stringify(snap).sha256_text()
	var retained:bool=initial.all(func(uid):return snap.animals.has(uid) or snap.get("population_retired",{}).has(uid))
	var restored:bool=S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))!=null
	print("HABITAT_BREAKDOWN_RESULT ",JSON.stringify({"minute":w.minute,"digest":digest,"retained":retained,"restored":restored,"initial":initial.size(),"events":w.habitat_group_events,"peaks_us":peaks,"counts":counts,"total_habitat_us":total,"elapsed_us":elapsed}))
	quit(0 if w.minute==600 and retained and restored and w.habitat_group_events>0 else 1)
