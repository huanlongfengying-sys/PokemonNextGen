extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("MIXED ","PASS " if ok else "FAIL ",label)
func norm(w)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)
func config(w,mixed:bool,rare:bool):
	w.set_meta("local_cohort_policy",true);w.set_meta("lod_motion_stride",6);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("remote_macro_enabled",false);w.set_meta("lod_event_queue",false)
	w.set_meta("mixed_motion_deadlines",mixed);w.set_meta("local_rare_motion",rare)
func advance(w,n:int):w.advance_realtime(maxf(0.000000001,float(n)*w.Motor.DT-w.rt_fraction),0,n)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	config(w,false,false);var ids:Array=[]
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a) or w.Profiles.air_support(a):continue
		for d in w.DIRS:
			if w.Motor.queue_ground(w,a,w.pos(a.cell)+d,"crawl") and w.Motor.lod_eligible(w,a,a.rt_walk,false):ids.append(a.uid);break
		if ids.size()>=12:break
	ck(ids.size()>=4,"native moving population admitted")
	if ids.size()<4:quit(1);return
	var s:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var a:=S.restore_native(id,s);var b:=S.restore_native(id,s)
	if a==null or b==null:quit(2);return
	config(a,false,false);config(b,true,false)
	# One actor must remain native while distant jobs wait in separate buckets.
	var focus:=a.pos(a.animals[ids[0]].cell)
	for v in [a,b]:v.set_meta("lod_motion_focus",focus);v.set_meta("lod_motion_radius",1)
	var t0:=0;var t1:=0
	for n in [5,12,1,17,1,61,120,240]:
		var t:=Time.get_ticks_usec();advance(a,n);t0+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();advance(b,n);t1+=Time.get_ticks_usec()-t
		ck(S.clock(a)==S.clock(b) and norm(a)==norm(b),"mixed native/far state equality after %d steps"%n)
		if not failures.is_empty():break
	ck(b.mixed_motion_skipped>0,"mixed queue actually omits ordinary fixed-step visits")
	a=S.restore_native(id,s);b=S.restore_native(id,s)
	if a==null or b==null:quit(2);return
	config(a,false,true);config(b,true,true)
	var uid:String=ids[1];var old:Vector2=b.Motor.point(b.animals[uid]);var energy:float=b.animals[uid].energy
	advance(a,59);advance(b,59)
	ck(norm(a)==norm(b) and b.Motor.point(b.animals[uid])==old and b.animals[uid].rt_walk.lod_wait==59,"59 elapsed ticks recorded without speculative displacement")
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))
	ck(restored!=null,"59-step delayed job roundtrips native validation")
	if restored==null:quit(1);return
	config(restored,true,true)
	advance(a,1);advance(b,1);advance(restored,1)
	ck(norm(a)==norm(b) and norm(b)==norm(restored) and b.Motor.point(b.animals[uid])!=old and b.animals[uid].energy<energy,"due movement is swept, paid and deterministic after reload")
	# Camera entry uses the native one-step owner, never the old long wait.
	b=S.restore_native(id,s);config(b,true,true);advance(b,30)
	var p:Vector2=b.Motor.point(b.animals[uid]);b.set_meta("lod_motion_focus",b.pos(b.animals[uid].cell));b.set_meta("lod_motion_radius",32)
	advance(b,1)
	ck(not b.animals[uid].get("rt_walk",{}).has("lod_wait") and b.Motor.point(b.animals[uid]).distance_to(p)<=b.Motor.TEST_MAX_PX*b.Motor.DT+0.001,"camera wake immediately resumes native movement without large jump")
	print("MIXED_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"jobs":ids.size(),"old_ms":t0/1000.0,"mixed_ms":t1/1000.0,"skipped":b.mixed_motion_skipped}))
	quit(0 if failures.is_empty() else 1)
