extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=preload("res://runtime/ecology/ecology_live_archive.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var fails:Array=[];var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("ARCHIVE ","PASS " if ok else "FAIL ",label)
func configure(w,enabled:bool):
	w.set_meta("local_cohort_policy",true);w.set_meta("remote_cohort_enabled",true);w.set_meta("local_cohort_allocation",true);w.set_meta("live_archive_enabled",enabled);w.set_meta("lod_motion_focus",Vector2i(-1,-1));w.set_meta("cohort_scoped_admission",true);w.set_meta("cohort_supply_routes",true);w.set_meta("sparse_local_route_mask",true)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	configure(w,true)
	var plan:=A.prepare(w,C.prepare(w));var ids:Array=plan.members.keys()
	ck(not ids.is_empty(),"real native founders admitted into archive ownership")
	if ids.is_empty():quit(1);return
	var uid:String=ids[0];var a:Dictionary=w.animals[uid];var age:int=a.age
	w.set_meta("lod_motion_focus",w.pos(a.cell));var near:=A.prepare(w,C.prepare(w))
	ck(not near.members.has(uid),"camera admission restores detail")
	w.set_meta("lod_motion_focus",Vector2i(-1,-1));var old_h:float=a.hunger;a.hunger=95
	ck(not A.can_archive(w,a),"urgent biological event retained by native owner")
	a.hunger=old_h
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()));var base:=S.restore_native(id,state)
	if base==null:quit(2);return
	configure(base,false)
	w.tick();base.tick()
	ck(int(w.animals[uid].age)==age+5 and int(base.animals[uid].age)==age+5,"exactly one age update under exclusive group ownership")
	ck(w.live_archive_records>0 and w.live_archive_groups>0,"native biology actually dispatches group queue")
	ck(w.live_archive_state.is_empty(),"transient partition not persisted")
	var t0:=0;var t1:=0;var severe0:=0;var severe1:=0
	for i in range(71):
		var t:=Time.get_ticks_usec();base.tick();t0+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();w.tick();t1+=Time.get_ticks_usec()-t
		for x in base.animals.values():
			if x.alive and not x.is_egg and (x.hunger>=95 or x.thirst>=95):severe0+=1
		for x in w.animals.values():
			if x.alive and not x.is_egg and (x.hunger>=95 or x.thirst>=95):severe1+=1
	ck(base.minute==w.minute and w.minute==720,"six hours of real ecological time")
	ck(w.Waste.valid(w.animals,w.soil,w.totals,true),"residue conservation")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water conservation")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native complete snapshot restore")
	ck(state.animals.keys().all(func(x):return w.animals.has(x) or w.population_retired.has(x)),"no identity loss")
	ck(severe1<=severe0+2,"no material increase of critical needs")
	print("ARCHIVE_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"initial_archive":ids.size(),"initial_groups":plan.groups.size(),"initial_population":state.animals.size(),"records":w.live_archive_records,"groups":w.live_archive_groups,"wakes":w.live_archive_wakes,"old_ms":t0/1000.0,"new_ms":t1/1000.0,"old_severe":severe0,"new_severe":severe1,"old_live":base.animals.values().filter(func(x):return x.alive).size(),"new_live":w.animals.values().filter(func(x):return x.alive).size()}))
	quit(0 if fails.is_empty() else 1)
