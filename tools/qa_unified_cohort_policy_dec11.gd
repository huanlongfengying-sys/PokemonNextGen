extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures.append(label)
func run():
	var local:=W.new();var remote:=W.new()
	local.configure_cohort_policy(Vector2i(12,15),44,"burrow:1",true,false)
	S.configure_remote_habitat(remote)
	var shared:=["lod_motion_stride","local_cohort_policy","remote_cohort_enabled","lod_event_queue","mixed_motion_deadlines","persistent_motion_deadlines","local_rare_motion","cohort_scoped_admission","cohort_supply_routes","local_cohort_allocation","cohort_group_supply_enabled","cohort_conflicts_enabled","sparse_local_route_mask","habitat_owner_enabled","live_archive_enabled","cohort_clock_enabled"]
	for k in shared:ck(local.get_meta(k)==remote.get_meta(k),"shared setting "+k)
	ck(local.get_meta("lod_motion_focus")==Vector2i(12,15) and local.get_meta("lod_motion_radius")==44 and local.get_meta("lod_cave_focus")=="burrow:1" and not local.get_meta("cohort_travel_enabled"),"active camera and travel policy preserved")
	ck(remote.get_meta("lod_motion_focus")==Vector2i(-1,-1) and remote.get_meta("lod_motion_radius")==32 and remote.get_meta("lod_cave_focus")=="" and remote.get_meta("cohort_travel_enabled"),"detached regional scope preserved")
	local.configure_cohort_policy(Vector2i.ZERO,32,"",false,true)
	ck(not local.get_meta("habitat_owner_enabled") and local.get_meta("live_archive_enabled") and local.get_meta("cohort_clock_enabled"),"legacy reference owner mutually exclusive")
	local.configure_cohort_policy(Vector2i.ZERO,32,"",true,false)
	ck(local.get_meta("habitat_owner_enabled") and not local.get_meta("live_archive_enabled") and not local.get_meta("cohort_clock_enabled"),"production owner restored")
	for i in range(96):
		var a:Dictionary={"uid":str(i),"alive":i%7!=0,"is_egg":i%11==0,"skill_clock":{"delay":i%20,"cooldowns":{"TACKLE":i+1,"WATERGUN":i%13+1}}}
		if i%5==0:a.containment={}
		local.animals[a.uid]=a
	var old:Dictionary=local.animals.duplicate(true);var q:Array=local.animals.keys();q.append("missing")
	var expected:=q.duplicate()
	for n in [1,2,7,13,40,80,240]:
		for uid in expected:
			if old.has(uid) and not local.Trainer.contained(old[uid]):local.Realtime.Stamina.advance_clock(old[uid],n)
		expected=expected.filter(func(uid):return old.has(uid) and local.skill_clock_active(old[uid]))
		q=local.advance_skill_clock_span(q,n)
		ck(q==expected and local.animals==old,"exact original cooldown debit and active queue after "+str(n)+" ticks")
	print("UNIFIED_POLICY_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actors":96,"spans":7}))
	quit(0 if failures.is_empty() else 1)

