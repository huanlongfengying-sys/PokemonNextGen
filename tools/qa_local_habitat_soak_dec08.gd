extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize():call_deferred("run")
func configure(w,fast:bool):
	w.set_meta("local_cohort_policy",true);w.set_meta("remote_cohort_enabled",true);w.set_meta("local_cohort_allocation",fast);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("cohort_scoped_admission",true);w.set_meta("cohort_supply_routes",true);w.set_meta("sparse_local_route_mask",true);w.set_meta("lod_motion_stride",6);w.set_meta("mixed_motion_deadlines",true);w.set_meta("local_rare_motion",true);w.set_meta("remote_macro_enabled",false)
func measure(w,id:String,fast:bool)->Dictionary:
	configure(w,fast);var start:=S.clock(w);var goal:=start+360*96;var severe:=0;var observed:=0;var old_ids:Array=w.animals.keys();var t:=Time.get_ticks_usec()
	while S.clock(w)<goal:
		var next:=mini(goal,S.clock(w)+480)
		while not S.advance_native_toward(w,next,0):pass
		for a in w.animals.values():
			if not a.alive or a.is_egg:continue
			observed+=1
			if a.hunger>=95 or a.thirst>=95:severe+=1
		if w.minute%120==0:print("LOCAL_SOAK_PROGRESS ",fast," minute=",w.minute," severe=",severe)
	var elapsed:=float(Time.get_ticks_usec()-t)/1000.0
	return {"clock":S.clock(w)==goal,"identities":old_ids.all(func(uid):return w.animals.has(uid) or w.population_retired.has(uid)),"restore":S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"observed":observed,"severe":severe,"live":w.animals.values().filter(func(a):return a.alive).size(),"allocations":w.get_meta("local_cohort_allocations",0),"deferred":w.get_meta("local_cohort_deferred",0),"wall_ms":elapsed}
func run():
	var id:="7,5";var a:=S.create_at_epoch(id,360*96)
	if a==null:quit(2);return
	var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
	if b==null:quit(2);return
	var old:=measure(a,id,false);var new:=measure(b,id,true)
	var ok:bool=old.clock and new.clock and old.identities and new.identities and old.restore and new.restore and new.allocations>0 and new.severe<=maxi(old.severe,ceili(new.observed*0.01))
	print("LOCAL_SOAK_RESULT ",JSON.stringify({"ok":ok,"baseline":old,"cohort":new}))
	quit(0 if ok else 1)
