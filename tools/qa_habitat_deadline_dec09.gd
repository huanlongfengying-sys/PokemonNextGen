extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var failures:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("DEADLINE ","PASS " if ok else "FAIL ",label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var control:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	if control==null:quit(2);return
	control.set_meta("habitat_owner_enabled",true);control.set_meta("lod_motion_focus",Vector2i(-1,-1));control.set_meta("habitat_deadline_enabled",false)
	O.admit(w);O.admit(control)
	for i in range(4):w.tick();control.tick()
	var key:="";var uid:=""
	for k in w.habitat_groups:
		var g:Dictionary=w.habitat_groups[k]
		if g.get("quiet_until",0)>=w.minute+60:
			key=k;uid=g.ids.keys()[0];break
	ck(key!="","natural ordinary group has one need-derived deadline at least 60 minutes away")
	if key=="":quit(1);return
	var original:Dictionary=w.habitat_records[uid].duplicate(true);var g:Dictionary=w.habitat_groups[key];var due:int=g.due
	ck(g.population.count>0 and g.population.hunger_rate>0,"actual aggregate population and demand slopes")
	for i in range(4):w.tick();control.tick()
	var projected:Dictionary=w.snapshot().animals[uid];var exact:Dictionary=control.snapshot().animals[uid]
	ck(w.habitat_records[uid].age==original.age and w.habitat_groups[key].due==due,"no per-member update at obsolete fixed deadline")
	var fields:Array=["age","stage_age","hunger","thirst","energy","sleep_pressure","cleanliness","stress","social","entertainment","hp"]
	ck(fields.all(func(k):return absf(float(projected[k])-float(exact[k]))<0.002),"projected member state matches original 20-minute cadence")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"projected save restores")
	O.touch(w,uid,w.minute)
	ck(not w.habitat_groups[key].has("quiet_until") and w.habitat_records[uid].age==projected.age,"external write barrier materializes earlier elapsed time")
	var before:Dictionary=w.snapshot().animals[uid]
	w.set_meta("lod_motion_focus",w.pos(before.cell));w.cohort_focus_changed()
	ck(w.animals.has(uid) and w.animals[uid].personal_id==before.personal_id and w.animals[uid].age==before.age,"focus restores exact identity and age")
	print("DEADLINE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"uid":uid,"due":due,"minute":w.minute,"baseline_records":control.habitat_record_updates,"deadline_records":w.habitat_record_updates}))
	quit(0 if failures.is_empty() else 1)
