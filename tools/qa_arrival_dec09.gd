extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("ARRIVAL ","PASS " if ok else "FAIL ",label)
func config(w):
	for k in ["local_cohort_policy","local_rare_motion","mixed_motion_deadlines","persistent_motion_deadlines","remote_arrival_events"]:w.set_meta(k,true)
	w.set_meta("lod_motion_stride",6);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("remote_macro_enabled",false)
func step(w,n:int):w.advance_realtime(maxf(0.000000001,float(n)*w.Motor.DT-w.rt_fraction),0,n)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	config(w);var uid:=""
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a):continue
		for d in w.DIRS:
			if w.Motor.queue_ground(w,a,w.pos(a.cell)+d,"crawl") and w.Motor.arrival_eligible(w,a,a.rt_walk):uid=a.uid;break
		if uid!="":break
	ck(uid!="","real native adjacent route admitted")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];var from:Vector2=w.Motor.point(a);var goal:Vector2i=w.pos(a.rt_walk.goal);var energy:float=a.energy
	var due:int=w.Motor.job_cadence(w,a,a.rt_walk,false)
	ck(due>1 and due<=240,"finite movement deadline derived from speed")
	step(w,due-1)
	ck(w.Motor.point(a)==from and a.energy==energy,"no early displacement or debit")
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var restored:=S.restore_native(id,snap)
	ck(restored!=null and int(snap.animals[uid].rt_walk.lod_wait)==due-1,"pending event projects elapsed time into native save")
	if restored==null:quit(1);return
	config(restored);step(w,1);step(restored,1)
	ck(w.pos(a.cell)==goal and not a.has("rt_walk") and a.energy<energy,"one paid arrival reaches legal destination")
	ck(w.Motor.point(a)==restored.Motor.point(restored.animals[uid]) and a.energy==restored.animals[uid].energy,"save continuation matches live arrival")
	ck(int(w.get_meta("remote_arrival_commits",0))==1,"actual event owner invoked once")
	var near:=S.restore_native(id,snap)
	if near==null:quit(2);return
	config(near);near.set_meta("lod_motion_focus",near.pos(near.animals[uid].cell));step(near,1)
	ck(near.Motor.point(near.animals[uid]).distance_to(from)<=near.Motor.TEST_MAX_PX*near.Motor.DT+0.001 and not near.animals[uid].get("rt_walk",{}).has("arrival_clock"),"camera restores detailed movement without deferred jump")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"post-arrival native restore")
	print("ARRIVAL_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"deadline":due,"energy_before":energy,"energy_after":a.energy,"skipped_ticks":w.persistent_deadline_ticks}))
	quit(0 if failures.is_empty() else 1)
