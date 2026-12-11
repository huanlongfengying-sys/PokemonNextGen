extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=preload("res://runtime/ecology/ecology_live_archive.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
const L=preload("res://runtime/ecology/ecology_local_supply.gd")
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	print("SUPPLY ","PASS " if ok else "FAIL ",label)
	if not ok:fails.append(label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,360*96)
	if w==null:quit(2);return
	w.set_meta("local_cohort_policy",true);w.set_meta("cohort_group_supply_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var members:Array=[]
	for a in w.animals.values():
		if A.can_archive(w,a):a.hunger=50.0;a.thirst=57.0;a.energy=98.0;members.append(a.uid)
	var groups:=A.prepare(w,C.prepare(w));w.live_archive_state=groups
	var plans:=0;var drinks:=0;var meals:=0;var conserved:=true
	for key in groups.order:
		var row:Dictionary=groups.groups[key];row.due=true;A.plan_supply(w,row)
		var plan:Dictionary=row.supply_plan
		if not plan.food.is_empty() or not plan.water.is_empty():plans+=1
		for uid in row.ids:
			var a:Dictionary=w.animals[uid];var old:float=a.thirst;var total:int=w.totals.water_drunk
			if L.drink_group(w,a,row.habitat,plan):
				drinks+=1;conserved=conserved and a.thirst<old and w.totals.water_drunk>total and not plan.water.has(uid)
			var diet:String=row.diet
			if diet in ["grass","tree","seed","flower","fruit"] and L.feed(w,a,row.habitat,diet,C.pool(w,row.habitat,diet),plan):meals+=1;conserved=conserved and not plan.food.has(uid)
			elif L.feed(w,a,row.habitat,"fruit",C.pool(w,row.habitat,"fruit"),plan):meals+=1;conserved=conserved and not plan.food.has(uid)
	ck(plans>0,"shared habitat demand planned")
	ck(drinks>0,"actual water stock consumed")
	ck(meals>0,"actual food allocation")
	ck(conserved,"individual attribution and demand removal")
	w.live_archive_state={}
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native restore and conservation")
	print("SUPPLY_RESULT ",JSON.stringify({"plans":plans,"meals":meals,"drinks":drinks,"failures":fails}))
	quit(0 if fails.is_empty() else 1)
