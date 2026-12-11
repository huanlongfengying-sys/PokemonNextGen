extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("LOCAL_SUPPLY ","PASS " if ok else "FAIL ",label)
func norm(w)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)
func configure(w,fast:bool):
	w.set_meta("remote_cohort_enabled",true);w.set_meta("local_cohort_policy",true);w.set_meta("lod_motion_stride",6);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("remote_macro_enabled",false);w.set_meta("cohort_scoped_admission",true);w.set_meta("lod_event_queue",true)
	w.set_meta("cohort_supply_routes",fast);w.set_meta("sparse_local_route_mask",fast)
func run():
	var id:="7,5";var a:=S.create_at_epoch(id,0)
	if a==null:quit(2);return
	var source:Dictionary=a.snapshot();var hungry:=0
	for v in source.animals.values():
		if v.alive and not v.is_egg:v.hunger=65.0;hungry+=1
	a=S.restore_native(id,JSON.parse_string(JSON.stringify(source)))
	var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(source)))
	if a==null or b==null:quit(2);return
	configure(a,false);configure(b,true)
	# Sparse masks are actual coordinates, including obstacles outside the
	# local window. Neither route lookup may leave a stale AStar obstacle.
	var blocked:Dictionary={};var origin:=Vector2i(-1,-1);var dest:=Vector2i(-1,-1)
	for y in range(8,mini(a.map_height-8,150),5):
		for x in range(8,mini(a.map_width-8,150),5):
			var q:=Vector2i(x,y)
			if a.walkable(q):blocked[a.key(q)]=true
	for v in a.animals.values():
		if not a.walkable(a.pos(v.cell)):continue
		origin=a.pos(v.cell);break
	for d in [Vector2i(24,16),Vector2i(-24,16),Vector2i(24,-16),Vector2i(-24,-16),Vector2i(32,0),Vector2i(0,32)]:
		if a.walkable(origin+d):dest=origin+d;break
	ck(origin.x>=0 and dest.x>=0 and blocked.size()>64,"real terrain and sparse path fixture")
	if dest.x>=0:
		blocked.erase(a.key(origin));blocked.erase(a.key(dest))
		ck(a.route(origin,dest,false,blocked)==b.route(origin,dest,false,blocked),"sparse mask yields identical AStar route")
		ck(a.route(origin,dest)==b.route(origin,dest),"no stale mask after route")
	var old:=0;var fast:=0
	for i in range(6):
		var t:=Time.get_ticks_usec();a.tick();old+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();b.tick();fast+=Time.get_ticks_usec()-t
		ck(norm(a)==norm(b),"identical actual ecosystem at minute %d"%a.minute)
		if not failures.is_empty():break
	ck(int(b.get_meta("cohort_supply_route_uses",0))>0,"shared route context actually used")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))!=null,"native restoration")
	print("LOCAL_SUPPLY_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"hungry":hungry,"routes":b.get_meta("cohort_supply_route_uses",0),"sparse":b.get_meta("sparse_local_route_hits",0),"old_ms":old/1000.0,"new_ms":fast/1000.0}))
	quit(0 if failures.is_empty() else 1)
