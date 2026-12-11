extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("DEADLINE ","PASS " if ok else "FAIL ",label)
func config(w,persistent:bool):
	w.set_meta("local_cohort_policy",true);w.set_meta("lod_motion_stride",6);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("lod_motion_radius",1);w.set_meta("remote_macro_enabled",false);w.set_meta("mixed_motion_deadlines",true);w.set_meta("local_rare_motion",true);w.set_meta("persistent_motion_deadlines",persistent)
func norm(w)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)
func advance(w,n:int):w.advance_realtime(maxf(0.000000001,float(n)*w.Motor.DT-w.rt_fraction),0,n)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	config(w,false);var ids:Array=[]
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a) or w.Profiles.air_support(a):continue
		for d in w.DIRS:
			if w.Motor.queue_ground(w,a,w.pos(a.cell)+d,"crawl") and w.Motor.lod_eligible(w,a,a.rt_walk,false):ids.append(a.uid);break
		if ids.size()>=12:break
	ck(ids.size()>=4,"real native ground jobs admitted")
	if ids.size()<4:quit(1);return
	var start:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var a:=S.restore_native(id,start);var b:=S.restore_native(id,start)
	if a==null or b==null:quit(2);return
	config(a,false);config(b,true)
	var old_us:=0;var new_us:=0
	for n in [1,2,5,7,13,31]:
		var t:=Time.get_ticks_usec();advance(a,n);old_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();advance(b,n);new_us+=Time.get_ticks_usec()-t
		ck(norm(a)==norm(b),"exact snapshot after split interval %d"%n)
	ck(not b.persistent_parked.is_empty() and b.persistent_deadline_ticks>0,"persistent queue retained and empty fixed ticks skipped")
	var uid:String=ids[0];var raw:Dictionary=b.animals[uid].rt_walk;var snap:Dictionary=b.snapshot()
	ck(int(snap.animals[uid].rt_walk.lod_wait)==59 and int(raw.get("lod_wait",0))<59,"snapshot projects accrued waits without mutating checkpoint")
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))
	ck(restored!=null,"save at event boundary restores")
	if restored==null:quit(1);return
	config(restored,true);advance(a,1);advance(b,1);advance(restored,1)
	ck(norm(a)==norm(b) and norm(b)==norm(restored),"actual due movement matches old path and restore")
	for n in [1,17,61,120,240]:
		advance(a,n);advance(b,n)
		ck(norm(a)==norm(b),"exact mixed biology and movement %d"%n)
	# Explicit focus and cancellation between separate calls.
	a=S.restore_native(id,start);b=S.restore_native(id,start);config(a,false);config(b,true)
	advance(a,30);advance(b,30)
	for v in [a,b]:v.set_meta("lod_motion_focus",v.pos(v.animals[uid].cell));v.set_meta("lod_motion_radius",32);v.Motor.cancel_walk(v.animals[ids[1]])
	advance(a,1);advance(b,1)
	ck(norm(a)==norm(b),"focus wake and externally cancelled job match native")
	print("DEADLINE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"jobs":ids.size(),"old_ms":old_us/1000.0,"persistent_ms":new_us/1000.0,"spans":b.persistent_deadline_spans,"ticks":b.persistent_deadline_ticks}))
	quit(0 if failures.is_empty() else 1)
