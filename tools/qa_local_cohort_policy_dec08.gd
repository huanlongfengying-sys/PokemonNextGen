extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("LOCAL_TIER ","PASS " if ok else "FAIL ",label)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	w.set_meta("local_cohort_policy",true);w.set_meta("lod_motion_stride",6);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var a:Dictionary={}
	for p in w.animals.values():
		if not C.eligible(w,p) or w.Profiles.aquatic_resident(p) or w.Profiles.air_support(p):continue
		for d in w.DIRS:
			if w.Motor.queue_ground(w,p,w.pos(p.cell)+d,"crawl") and w.Motor.lod_eligible(w,p,p.rt_walk,false):a=p;break
		if not a.is_empty():break
	ck(not a.is_empty(),"native remote ordinary job admitted")
	if a.is_empty():quit(1);return
	var point:Vector2=w.Motor.point(a);var energy:float=a.energy
	for i in range(17):
		var n:int=w.Motor.lod_steps(w,a,a.rt_walk,false)
		if n>0:w.Motor.advance_walk(w,a,n)
	ck(w.Motor.point(a)==point and int(a.rt_walk.get("lod_wait",0))==17,"17 real deferred steps, no invented displacement")
	var restored:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(restored!=null,"extended interval restores under native validation")
	var n:int=w.Motor.lod_steps(w,a,a.rt_walk,false)
	if n>0:w.Motor.advance_walk(w,a,n)
	ck(n==18 and w.Motor.point(a).distance_to(point)>0.0 and a.energy<energy,"18th tick pays actual swept motion")
	if a.has("rt_walk"):
		w.Motor.lod_steps(w,a,a.rt_walk,false)
		w.set_meta("lod_motion_focus",w.pos(a.cell))
		ck(w.Motor.lod_steps(w,a,a.rt_walk,false)==1 and not a.rt_walk.has("lod_wait"),"camera return resumes exact motor without delayed jump")
	else:w.set_meta("lod_motion_focus",w.pos(a.cell))
	ck(not C.local_far(w,a),"near body rejected by cohort policy")
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));ck(C.local_far(w,a),"far body admitted by view gate")
	print("LOCAL_TIER_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
