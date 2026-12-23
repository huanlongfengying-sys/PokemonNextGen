extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("CLOCK ","PASS " if ok else "FAIL ",label)
func config(w,enabled:bool):
	w.set_meta("local_cohort_policy",true);w.set_meta("remote_cohort_enabled",true);w.set_meta("local_cohort_allocation",true);w.set_meta("live_archive_enabled",true);w.set_meta("cohort_clock_enabled",enabled);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("cohort_scoped_admission",true)
	if OS.get_environment("COHORT_INTEGRATED_QA")=="1":
		w.set_meta("cohort_group_supply_enabled",enabled);w.set_meta("cohort_conflicts_enabled",enabled)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	config(w,true);w.tick()
	# Founders have real initial needs and need not start a quiet interval
	# at spawn. Observe the unmodified natural population for one hour.
	for i in range(11):
		if not w.cohort_clock_members.is_empty():break
		w.tick()
		if w.cohort_clock_members.is_empty():
			var plan:Dictionary=w.LiveArchive.prepare(w,w.RemoteCohorts.prepare(w));var rows:Array=[]
			for key in plan.order:
				var row:Dictionary=plan.groups[key]
				for member in row.ids:
					var x:Dictionary=w.animals[member];var p:Dictionary=w.Profiles.get_profile(x);rows.append({"species":x.species_id,"activity":x.activity,"target":x.target,"hunger":x.hunger,"thirst":x.thirst,"energy":x.energy,"joy":x.entertainment,"home":x.get("ecology_home",[]),"residue":x.get("digestive_residue",0),"threshold":p.metabolism.deposit_threshold,"guardian":x.get("family_guardian",""),"event":w.LiveArchive.requires_event(w,x,row),"eligible":w.CohortClock.eligible(w,x,row)})
			print("CLOCK_DIAG ",w.minute," ",JSON.stringify(rows.slice(0,8)))
	var ids:Array=w.cohort_clock_members.keys()
	ck(not ids.is_empty(),"native founders enrolled in persistent independent group clock")
	if ids.is_empty():quit(1);return
	var uid:="";var old:Dictionary={};var group:Dictionary={};var base:=0
	# An actual interaction may wake the first enrolled resident. Require
	# an observed deferred record, and verify that record against its own
	# checkpoint, rather than assuming no ecological event can occur.
	for i in range(12):
		var previous:Dictionary=w.animals.duplicate(true);var owners:Dictionary=w.cohort_clock_members.duplicate();var time:int=w.minute
		w.tick()
		for member in owners:
			if w.cohort_clock_members.get(member,"")!=owners[member]:continue
			var g:Dictionary=w.cohort_clock_groups[owners[member]]
			if w.CohortClock.through(w,g)!=time+5 or int(g.base)>=w.CohortClock.through(w,g):continue
			uid=member;old=previous[member];group=g;base=int(g.base);break
		if uid!="":break
	ck(uid!="","group clock persists across native biology transactions")
	if uid=="":print("WAKE_REASONS ",w.get_meta("cohort_clock_wake_reasons",{}));quit(1);return
	ck(w.animals[uid].age==old.age and w.animals[uid].hunger==old.hunger,"checkpoint record not individually ticked")
	var expected:=0.0;var elapsed:=int((w.CohortClock.through(w,group)-base)/5)
	for member in group.ids:expected+=float(w.animals[member].hunger)+float(group.rate.hunger)*elapsed
	ck(is_equal_approx(w.CohortClock.aggregate_hunger(w,group),expected),"aggregate hunger grows by actual group count")
	var snap:Dictionary=w.snapshot();var projected:Dictionary=snap.animals[uid]
	ck(projected.age==old.age+elapsed*5 and projected.hunger>old.hunger and w.animals[uid].age==old.age,"save materializes copied record without waking resident")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))!=null,"projected canonical save restores")
	w.set_meta("lod_motion_focus",w.pos(w.animals[uid].cell));w.cohort_focus_changed()
	ck(not w.cohort_clock_members.has(uid) and w.animals[uid].age==projected.age and w.animals[uid].hunger==projected.hunger,"camera wake materializes only elapsed time once")
	ck(not w.wake_cohort_actor(uid),"no double materialization")
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.cohort_focus_changed()
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var a:=S.restore_native(id,state);var b:=S.restore_native(id,state)
	if a==null or b==null:quit(2);return
	config(a,false);config(b,true)
	var old_us:=0;var new_us:=0;var sa:=0;var sb:=0
	for i in range(72):
		var t:=Time.get_ticks_usec();a.tick();old_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();b.tick();new_us+=Time.get_ticks_usec()-t
		for v in a.snapshot().animals.values():
			if v.alive and not v.is_egg and (v.hunger>=95 or v.thirst>=95):sa+=1
		for v in b.snapshot().animals.values():
			if v.alive and not v.is_egg and (v.hunger>=95 or v.thirst>=95):sb+=1
	ck(b.cohort_clock_skipped>0 and b.cohort_clock_group_ticks>0,"actual natural group clock skips per-record decision cycles")
	ck(b.minute==a.minute and b.minute==int(state.minute)+360,"six actual elapsed hours")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))!=null,"six-hour projected snapshot restore")
	ck(sb<=sa+2,"no increased severe needs")
	print("CLOCK_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"initial_members":ids.size(),"group_ticks":b.cohort_clock_group_ticks,"record_skips":b.cohort_clock_skipped,"materializations":b.cohort_clock_materialized,"wake_reasons":b.get_meta("cohort_clock_wake_reasons",{}),"old_ms":old_us/1000.0,"new_ms":new_us/1000.0,"old_severe":sa,"new_severe":sb}))
	quit(0 if fails.is_empty() else 1)
