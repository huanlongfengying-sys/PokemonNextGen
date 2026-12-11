extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("LIVE_GRID ","PASS " if ok else "FAIL ",label)
func norm(w)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)
func configure(w):
	w.set_meta("local_cohort_policy",true);w.set_meta("lod_motion_stride",6);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("remote_macro_enabled",false)
func advance(w,steps:int):
	w.advance_realtime(maxf(0.000000001,float(steps)*w.Motor.DT-w.rt_fraction),0,steps)
func run():
	var id:="8,3";var a:=S.create_at_epoch(id,0)
	if a==null:quit(2);return
	configure(a);var movers:=0
	for v in a.animals.values():
		if not a.Profiles.mobile(v) or a.Profiles.aquatic_resident(v) or a.Profiles.air_support(v):continue
		for d in a.DIRS:
			if a.Motor.queue_ground(a,v,a.pos(v.cell)+d,"crawl") and a.Motor.lod_eligible(a,v,v.rt_walk,false):movers+=1;break
		if movers>=8:break
	var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
	if b==null:quit(2);return
	configure(b);b.set_meta("lod_event_queue",true)
	ck(movers>=4,"real legal jobs admitted")
	for n in [5,12,1,17,1,61,120,240]:
		advance(a,n);advance(b,n)
		ck(S.clock(a)==S.clock(b) and norm(a)==norm(b),"event deadline matches original 18-step policy: %d"%n)
		if not failures.is_empty():break
	ck(b.lod_event_ticks>0,"event scheduler batches actual delayed jobs")
	var seed:=S.create_at_epoch("7,5",0);var state:Dictionary=seed.snapshot();var adjusted:=0
	for v in state.animals.values():
		if v.alive and not v.is_egg and seed.Profiles.get_profile(v).get("diet","") in ["tree","grass","seed","flower"] and not seed.Profiles.air_support(v) and not seed.Profiles.hunts(v) and not seed.Profiles.aquatic_resident(v):v.hunger=65.0;adjusted+=1
	a=S.restore_native("7,5",JSON.parse_string(JSON.stringify(state)));b=S.restore_native("7,5",JSON.parse_string(JSON.stringify(state)))
	if a==null or b==null:quit(2);return
	for w in [a,b]:configure(w);w.set_meta("remote_cohort_enabled",true)
	b.set_meta("cohort_scoped_admission",true)
	var old_us:=0;var new_us:=0
	for i in range(4):
		var t:=Time.get_ticks_usec();a.tick();old_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();b.tick();new_us+=Time.get_ticks_usec()-t
		ck(norm(a)==norm(b),"same full ecological state at minute %d"%a.minute)
		if not failures.is_empty():break
	ck(int(b.get_meta("biology_packed_admission_uses",0))>0,"scoped packed collision view actually used")
	ck(S.restore_native("7,5",JSON.parse_string(JSON.stringify(b.snapshot())))!=null,"native restore")
	print("LIVE_GRID_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"movers":movers,"adjusted":adjusted,"packed":b.get_meta("biology_packed_admission_uses",0),"old_ms":old_us/1000.0,"new_ms":new_us/1000.0}))
	quit(0 if failures.is_empty() else 1)
