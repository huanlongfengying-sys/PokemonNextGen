extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("MEMORY ","PASS " if ok else "FAIL ",label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,480*96)
	if w==null:quit(2);return
	w.set_meta("local_cohort_policy",true);w.set_meta("remote_cohort_enabled",true);w.set_meta("local_cohort_allocation",true);w.set_meta("live_archive_enabled",true);w.set_meta("cohort_group_supply_enabled",true);w.set_meta("cohort_clock_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var chosen:Dictionary={}
	for a in w.animals.values():
		if w.LiveArchive.can_archive(w,a) and w.RemoteCohorts.eligible(w,a):chosen=a;break
	ck(not chosen.is_empty(),"native eligible resident")
	if chosen.is_empty():quit(1);return
	var uid:String=chosen.uid;var p:Vector2i=w.pos(chosen.cell)
	w.FoodSearch.remember(w,chosen,"food",p)
	ck(chosen.has("forage_search") and chosen.forage_search.memory.size()>0 and w.LiveArchive.can_archive(w,chosen),"actual remembered location no longer blocks archive")
	chosen.rt_position=w.Motor.pack(Vector2(p)*32.0)
	ck(w.RemoteCohorts.eligible(w,chosen) and w.LiveArchive.can_archive(w,chosen),"centered physical record is accepted")
	chosen.rt_position=w.Motor.pack(Vector2(p)*32.0+Vector2(1.0,0.0))
	ck(not w.RemoteCohorts.eligible(w,chosen) and not w.LiveArchive.can_archive(w,chosen),"fractional physical body remains detailed")
	chosen.erase("rt_position")
	chosen.forage_search.goal=w.xy(p);chosen.forage_search.until=w.minute+30
	ck(not w.LiveArchive.can_archive(w,chosen),"real pending expedition remains detailed")
	w.FoodSearch.abandon(chosen)
	ck(w.LiveArchive.can_archive(w,chosen),"cancelled expedition retains memory without blocking")
	var memory:Dictionary=chosen.forage_search.duplicate(true)
	for n in range(12):w.tick()
	ck(w.animals.has(uid) and w.animals[uid].get("forage_search",{}).get("memory",[]).has(memory.memory[0]),"remembered site retained through native hour")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"formal snapshot restore")
	print("MEMORY_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"archived_records":w.live_archive_records,"group_ticks":w.cohort_clock_group_ticks,"skips":w.cohort_clock_skipped}))
	quit(0 if fails.is_empty() else 1)
