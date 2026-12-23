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
	var complete:=false
	for i in range(48):
		if S.advance_remote_toward(model,3840,0,2):complete=true;break
	var cohort_ms:=float(Time.get_ticks_usec()-start)/1000.0
	start=Time.get_ticks_usec()
	var native_complete:=false
	for i in range(48):
		if S.advance_native_toward(old,3840,0):native_complete=true;break
	var native_ms:=float(Time.get_ticks_usec()-start)/1000.0
	var after:Dictionary=model.snapshot()
	check(complete and native_complete and S.clock(model)==3840 and S.clock(old)==3840,"both owners advance exactly forty minutes")
	check(JSON.stringify(before).sha256_text()==prior_hash,"source snapshot stays unchanged")
	# Founders must remain with their original identity. Natural births
	# cannot be rejected merely because the canonical population grew.
	var missing:Array=[];var changed:Array=[];var added:Array=[];var unproved:Array=[]
	for uid in before.animals:
		if not after.animals.has(uid):missing.append(uid)
		elif before.animals[uid].personal_id!=after.animals[uid].personal_id:changed.append(uid)
	for uid in after.animals:
		if before.animals.has(uid):continue
		added.append(uid)
		var a:Dictionary=after.animals[uid]
		var receipt:bool=after.events.any(func(ev):return ev.kind=="egg_laid" and ev.uid==uid and ev.data.get("parents",[])==a.parents and ev.data.get("species","")==a.species_id)
		if not receipt:unproved.append(uid)
	var births:int=int(after.totals.get("births",0))-int(before.totals.get("births",0))
	print("REMOTE_SESSION_IDENTITY ",JSON.stringify({"missing":missing,"changed":changed,"added":added,"unproved":unproved,"births":births}))
	check(missing.is_empty() and changed.is_empty() and unproved.is_empty() and added.size()==births,"resident identities survive cohort interval and every new identity has a real birth receipt")
	check(S.restore_native(id,JSON.parse_string(JSON.stringify(after)))!=null,"cohort result survives JSON and native validation")
	check(model.Entities.Basins.conserved(model,model.resources,model.animals,model.caves,model.totals,model.water_cells),"water ledger conserves")
	check(not model.biology_pending(),"successful interval finishes its canonical biological transaction")
	var second_start:=Time.get_ticks_usec()
	var second:=false
	for i in range(48):
		if S.advance_remote_toward(model,7680,0,2):second=true;break
	var second_ms:=float(Time.get_ticks_usec()-second_start)/1000.0
	check(second and S.clock(model)==7680 and not model.biology_pending(),"second independent dormant interval keeps clock and commits biology")
	check(S.restore_native(id,JSON.parse_string(JSON.stringify(model.snapshot())))!=null,"second interval survives native reload")
	print("REMOTE_SESSION_RESULT ",JSON.stringify({"cohort_ms":cohort_ms,"native_ms":native_ms,"second_ms":second_ms,"population":after.animals.size(),"clock":S.clock(model),"calendar_skipped_ticks":model.lod_event_ticks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
