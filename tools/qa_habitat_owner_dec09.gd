extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Owner=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("HABITAT_OWNER ","PASS " if ok else "FAIL ",label)
func config(w,enabled:bool):
	w.set_meta("habitat_owner_enabled",enabled);w.set_meta("local_cohort_policy",true);w.set_meta("remote_cohort_enabled",true);w.set_meta("local_cohort_allocation",true);w.set_meta("live_archive_enabled",not enabled);w.set_meta("cohort_clock_enabled",not enabled);w.set_meta("cohort_group_supply_enabled",true);w.set_meta("cohort_conflicts_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	config(w,true);var initial:Array=w.animals.keys();var n:=w.animals.size()
	Owner.admit(w);var moved:int=w.habitat_records.size();var groups:int=w.habitat_groups.size()
	ck(moved>n/2 and w.animals.size()+moved==n,"majority of real founders transferred out of live registry")
	ck(w.habitat_records.keys().all(func(uid):return not w.animals.has(uid)),"exclusive ownership, no active body or AI for archived UID")
	if moved==0:quit(1);return
	var uid:String=w.habitat_records.keys()[0];var original:Dictionary=w.habitat_records[uid].duplicate(true)
	w.tick()
	ck(w.habitat_records.has(uid) and w.habitat_records[uid].age==original.age,"independent group deadline: archived record not ticked")
	var snap:Dictionary=w.snapshot()
	ck(snap.animals.size()==n and int(snap.animals[uid].age)==int(original.age)+5,"canonical save includes and projects archived UID")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))!=null,"native merged save restores")
	for i in range(3):w.tick()
	ck(w.habitat_group_events>0 and w.habitat_record_updates>=moved,"actual habitat deadline updates records")
	# Explicit finite-water demand fixture, distinct from the unforced
	# natural six-hour observations below. The clock still owns allocation.
	var water_before:int=w.totals.get("water_drunk",0)
	var thirsty_uid:=""
	for member in w.habitat_records:
		var a:Dictionary=w.habitat_records[member]
		if not a.alive or a.is_egg:continue
		var g:Dictionary=w.habitat_groups[w.habitat_member_keys[member]]
		var s:=Owner.ledger_state(w);var idx:=Owner.Macro.index(s);var row:Dictionary=idx.groups.get(w.habitat_member_keys[member],{})
		var source:=Owner.water_catchment(w,row,g,idx,{})
		if source.get("basin","")=="" or not w.resources.has(source.basin) or int(w.resources[source.basin].stock)<=0:continue
		Owner.touch(w,member,w.minute);a.thirst=50.0;thirsty_uid=member;break
	ck(thirsty_uid!="","real water source for a habitat demand")
	if thirsty_uid!="":
		var key:String=w.habitat_member_keys[thirsty_uid]
		for i in range(4):w.tick()
		ck(w.habitat_drinks>0 and int(w.totals.get("water_drunk",0))>water_before,"actual finite water debit at habitat deadline")
	if w.habitat_records.has(uid):
		var cell:Vector2i=w.pos(w.habitat_records[uid].cell);var before:Dictionary=w.snapshot().animals[uid]
		w.set_meta("lod_motion_focus",cell);w.cohort_focus_changed()
		ck(w.animals.has(uid) and not w.habitat_records.has(uid) and w.animals[uid].personal_id==before.personal_id and w.animals[uid].age==before.age,"focus materializes same individual")
	else:ck(false,"focus target retained until materialization")
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.cohort_focus_changed()
	var severe:=0;var observations:=0;var t:=Time.get_ticks_usec()
	for i in range(64 if thirsty_uid!="" else 68):
		w.tick()
		for a in w.snapshot().animals.values():
			if a.alive and not a.is_egg:observations+=1;severe+=int(a.hunger>=95 or a.thirst>=95)
	var final:Dictionary=w.snapshot();var elapsed:=float(Time.get_ticks_usec()-t)/1000.0
	ck(w.minute==720,"six elapsed ecological hours")
	ck(initial.all(func(x):return final.animals.has(x) or final.get("population_retired",{}).has(x)),"all initial identities retained")
	ck(w.habitat_meals>0 and w.habitat_drinks>0,"actual finite food and water supply")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(final)))!=null,"six-hour canonical save restores")
	ck(severe<=ceili(observations*0.01),"critical needs under one percent")
	print("HABITAT_OWNER_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"initial":n,"initial_archived":moved,"initial_groups":groups,"active":w.animals.size(),"archived":w.habitat_records.size(),"groups":w.habitat_groups.size(),"events":w.habitat_group_events,"record_updates":w.habitat_record_updates,"meals":w.habitat_meals,"drinks":w.habitat_drinks,"births":w.habitat_births,"severe":severe,"observations":observations,"elapsed_ms":elapsed}));quit(0 if fails.is_empty() else 1)
