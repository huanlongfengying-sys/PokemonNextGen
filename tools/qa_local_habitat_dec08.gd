extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var failures:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("HABITAT ","PASS " if ok else "FAIL ",label)
func configure(w,enabled:bool):
	w.set_meta("local_cohort_policy",true);w.set_meta("remote_cohort_enabled",true);w.set_meta("local_cohort_allocation",enabled);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("cohort_scoped_admission",true);w.set_meta("cohort_supply_routes",true);w.set_meta("sparse_local_route_mask",true)
func run():
	var id:="7,5";var a:=S.create_at_epoch(id,360*96)
	if a==null:quit(2);return
	configure(a,false);var start_minute:int=a.minute
	for v in a.animals.values():
		if C.eligible(a,v):v.hunger=65.0;v.thirst=15.0
	var state:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()));var b:=S.restore_native(id,state)
	if b==null:quit(2);return
	configure(b,true);var t0:=0;var t1:=0;var severe_a:=0;var severe_b:=0
	for i in range(12):
		var t:=Time.get_ticks_usec();a.tick();t0+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();b.tick();t1+=Time.get_ticks_usec()-t
		for v in a.animals.values():
			if v.alive and not v.is_egg and (v.hunger>=95 or v.thirst>=95):severe_a+=1
		for v in b.animals.values():
			if v.alive and not v.is_egg and (v.hunger>=95 or v.thirst>=95):severe_b+=1
	ck(a.minute==b.minute and b.minute==start_minute+60,"actual 60-minute ecology")
	ck(int(b.get_meta("local_cohort_allocations",0))>0,"real source allocation in natural decision loop")
	ck(b.Waste.valid(b.animals,b.soil,b.totals,true),"residue conservation")
	ck(b.Entities.Basins.conserved(b,b.resources,b.animals,b.caves,b.totals,b.water_cells),"water conservation")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))!=null,"native snapshot restores")
	var receipts:=0;var valid:=true
	for e in b.events:
		if e.kind!="local_cohort_meal":continue
		receipts+=1;valid=valid and e.data.amount>0 and e.data.hunger_after<e.data.hunger_before and e.data.energy>=0 and b.resources.has(e.data.resource)
	ck(receipts>0 and valid,"actual retained receipts with finite source and net nutrition")
	ck(severe_b<=severe_a+2,"no significant increase in severe needs")
	ck(int(b.get_meta("local_cohort_deferred",0))>0,"rare decision buckets genuinely skip full ordinary searches")
	print("HABITAT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"old_ms":t0/1000.0,"new_ms":t1/1000.0,"allocations":b.get_meta("local_cohort_allocations",0),"deferred":b.get_meta("local_cohort_deferred",0),"receipts":receipts,"old_severe":severe_a,"new_severe":severe_b}))
	quit(0 if failures.is_empty() else 1)
