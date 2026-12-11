extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	print("REMOTE_SESSION ","PASS " if ok else "FAIL ",label)
	if not ok:failures.append(label)
func run()->void:
	var id:="7,5"
	var model:=S.create_at_epoch(id,0)
	if model==null:quit(2);return
	var before:Dictionary=model.snapshot()
	var prior_hash:=JSON.stringify(before).sha256_text()
	var old:=S.restore_native(id,before.duplicate(true))
	if old==null:quit(2);return
	var start:=Time.get_ticks_usec()
	var complete:=S.advance_remote_toward(model,3840,0,2)
	var cohort_ms:=float(Time.get_ticks_usec()-start)/1000.0
	start=Time.get_ticks_usec()
	var native_complete:=false
	for i in range(48):
		if S.advance_native_toward(old,3840,0):native_complete=true;break
	var native_ms:=float(Time.get_ticks_usec()-start)/1000.0
	var after:Dictionary=model.snapshot()
	check(complete and native_complete and S.clock(model)==3840 and S.clock(old)==3840,"both owners advance exactly forty minutes")
	check(JSON.stringify(before).sha256_text()==prior_hash,"source snapshot stays unchanged")
	check(before.animals.keys()==after.animals.keys() and before.animals.keys().all(func(uid):return before.animals[uid].personal_id==after.animals[uid].personal_id),"resident identities survive cohort interval")
	check(S.restore_native(id,JSON.parse_string(JSON.stringify(after)))!=null,"cohort result survives JSON and native validation")
	check(model.Entities.Basins.conserved(model,model.resources,model.animals,model.caves,model.totals,model.water_cells),"water ledger conserves")
	check(model.remote_event_steps==0,"successful interval uses no native remote fixed steps")
	var second_start:=Time.get_ticks_usec()
	var second:=S.advance_remote_toward(model,7680,0,2)
	var second_ms:=float(Time.get_ticks_usec()-second_start)/1000.0
	check(second and S.clock(model)==7680 and model.remote_event_steps==0,"second independent dormant interval keeps clock and avoids fixed steps")
	check(S.restore_native(id,JSON.parse_string(JSON.stringify(model.snapshot())))!=null,"second interval survives native reload")
	print("REMOTE_SESSION_RESULT ",JSON.stringify({"cohort_ms":cohort_ms,"native_ms":native_ms,"second_ms":second_ms,"population":after.animals.size(),"clock":S.clock(model),"native_event_steps":model.remote_event_steps,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
