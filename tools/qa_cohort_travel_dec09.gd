extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("TRAVEL ","PASS " if ok else "FAIL ",label)
func config(w):
	w.set_meta("local_cohort_policy",true);w.set_meta("cohort_travel_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("remote_arrival_events",false)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	config(w);var uid:=""
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a):continue
		for d in w.DIRS:
			if w.Motor.queue_ground(w,a,w.pos(a.cell)+d,"crawl") and a.rt_walk.has("cohort_departure"):uid=a.uid;break
		if uid!="":break
	ck(uid!="","native route admitted as habitat activity")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];var p:Vector2=w.Motor.point(a);var goal:Vector2i=w.pos(a.rt_walk.goal);var energy:float=a.energy
	ck(not w.motor_active(a),"no active fixed-step motor for deferred route")
	ck(w.task_calendar.lane("cohort_travel").members.get(uid,-1)==a.rt_walk.cohort_departure,"admission owns one calendar member")
	w.advance_realtime(1.0)
	ck(w.Motor.point(a)==p and a.energy==energy,"no per-frame travel execution")
	var snapshot:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var near:=S.restore_native(id,snapshot)
	ck(near!=null,"pending group travel native save restore")
	if near==null:quit(1);return
	ck(near.task_calendar.lane("cohort_travel").members.has(uid),"restore reconstructs calendar from canonical job")
	config(near);near.set_meta("lod_motion_focus",near.pos(a.cell));near.advance_realtime(near.Motor.DT)
	ck(near.motor_active(near.animals[uid]) and not near.animals[uid].rt_walk.has("cohort_departure"),"visible route restores original motor")
	ck(not near.task_calendar.lane("cohort_travel").members.has(uid),"focus wake releases calendar member")
	var through:int=int(w.minute/5+1)*w.realtime_clock_steps()
	var before:int=w.totals.get("continuous_ground_arrivals",0)
	ck(w.Motor.cohort_travel(w,a,through)==1 and w.pos(a.cell)==goal and a.energy<energy,"elapsed event pays actual travel and lands")
	ck(w.totals.continuous_ground_arrivals==before+1 and not a.has("rt_walk"),"native arrival committed once")
	ck(not w.task_calendar.lane("cohort_travel").members.has(uid),"arrival retires calendar member")
	var b:=S.restore_native(id,snapshot)
	if b==null:quit(2);return
	config(b);b.tick()
	ck(b.cohort_travel_arrivals>0,"formal biology stage owns pending activity")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))!=null,"post-settlement canonical restore")
	print("TRAVEL_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"arrivals":b.cohort_travel_arrivals,"cost":energy-a.energy}));quit(0 if failures.is_empty() else 1)
