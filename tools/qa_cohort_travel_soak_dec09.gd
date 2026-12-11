extends "res://tools/qa_local_habitat_soak_dec08.gd"
func configure(w,fast:bool):
	super.configure(w,true)
	for k in ["live_archive_enabled","cohort_clock_enabled","cohort_group_supply_enabled","cohort_conflicts_enabled","persistent_motion_deadlines"]:w.set_meta(k,true)
	w.set_meta("cohort_travel_enabled",fast)
func measure(w,id:String,fast:bool)->Dictionary:
	var result:Dictionary=super.measure(w,id,fast)
	result.arrivals=w.cohort_travel_arrivals
	return result
func run():
	var id:="7,5";var a:=S.create_at_epoch(id,360*96)
	if a==null:quit(2);return
	var b:=S.restore_native(id,JSON.parse_string(JSON.stringify(a.snapshot())))
	if b==null:quit(2);return
	var old:=measure(a,id,false);var new:=measure(b,id,true)
	var ok:bool=old.clock and new.clock and old.identities and new.identities and old.restore and new.restore and new.arrivals>0 and new.severe<=maxi(old.severe,ceili(new.observed*0.01))
	print("TRAVEL_SOAK_RESULT ",JSON.stringify({"ok":ok,"baseline":old,"cohort":new}));quit(0 if ok else 1)
