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
	if "--active-owner-proof" in OS.get_cmdline_user_args():active_owner_proof();return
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

# An actual multi-medium native world: compare retained active dispatch
# against the existing every-step admission reference, including a cave
# crossing, ordinary ground and a paid flight. No test save on disk.
func active_owner_proof()->void:
	var id:String=S.Atlas.ANCHOR
	var w:=S.model(id);w.setup();w.minute=720
	var jobs:Array=[]
	var cave_uid:=""
	for c in w.caves.values():
		if c.kind!="mountain":continue
		for i in range(c.portals.size()):
			var uid:String=w.spawn("RATTATA",w.Caves.pos(c.portals[i].surface),"MALE",false,[],true)
			if uid=="":continue
			var a:Dictionary=w.animals[uid]
			if not w.Caves.enter(w,a,c.id,i):continue
			for d in w.DIRS:
				var q:Vector2i=w.pos(a.underground.cell)+d
				if not w.Caves.fits(c,q,w.Caves.required_width(a)):continue
				w.Caves.request_move(w,a,q)
				if a.underground.has("motion"):
					cave_uid=uid;jobs.append(uid);break
			if cave_uid!="":break
		if cave_uid!="":break
	var air_uid:=""
	var ground_uid:=""
	for p in [Vector2i(10,20),Vector2i(14,20),Vector2i(20,20),Vector2i(30,20),Vector2i(40,20),Vector2i(50,20)]:
		if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
		if air_uid=="":
			var uid:String=w.spawn("PIDGEY",p,"MALE",false,[],true)
			if uid!="":
				var a:Dictionary=w.animals[uid]
				a.energy=95.0
				if w.Motor.queue_space(w,a,Vector3(p.x*32,p.y*32,36),p,0,true,"fly"):
					air_uid=uid;jobs.append(uid);continue
		if ground_uid=="":
			var uid:String=w.spawn("RATTATA",p,"FEMALE",false,[],true)
			if uid!="":
				var a:Dictionary=w.animals[uid]
				for d in w.DIRS:
					if w.Motor.queue_ground(w,a,p+d,"crawl"):
						ground_uid=uid;jobs.append(uid);break
		if air_uid!="" and ground_uid!="":break
	ck(jobs.size()==3,"actual ground, air and cave jobs admitted")
	if jobs.size()!=3:quit(1);return
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=S.model(id);var b:=S.model(id)
	var restored:bool=a.restore(snap) and b.restore(snap)
	ck(restored,"native multi-medium snapshot restoration")
	if not restored:quit(1);return
	for v in [a,b]:
		v.set_meta("lod_motion_stride",1);v.set_meta("local_cohort_policy",false)
		v.set_meta("mixed_motion_deadlines",false);v.set_meta("remote_macro_enabled",false)
		v.set_meta("lod_event_queue",false)
	a.event_motor_queue_enabled=false
	var old_scans:int=a.activity_queue_scans;var new_scans:int=b.activity_queue_scans
	for n in [12,48,120,120,120]:
		advance(a,n);advance(b,n)
		ck(norm(a)==norm(b),"shared multi-medium execution exact after %d steps"%n)
		if not failures.is_empty():break
	var old_count:int=a.activity_queue_scans-old_scans
	var new_count:int=b.activity_queue_scans-new_scans
	ck(new_count<old_count,"active owner removes repeated full admission scans")
	print("ACTIVE_OWNER_PROOF ",JSON.stringify({"checks":checks,"failures":failures,"jobs":jobs,"full_scans":[old_count,new_count],"retained_dispatches":b.motor_queue_reuses}))
	quit(0 if failures.is_empty() else 1)
