extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	print("CAVE_OWNER ","PASS " if ok else "FAIL ",label)
	if not ok:failures.append(label)
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
	var uid:="";var cave:Dictionary={}
	for c in w.caves.values():
		if c.kind!="mountain" or not c.get("mountain_expansion_v2",false):continue
		w.Caves.seep(w,c)
		if int(c.get("seep_stock",0))<=0:continue
		uid=w.spawn("GEODUDE",w.pos(c.portals[0].surface),"MALE",false,[],true)
		if uid!="" and w.Caves.enter(w,w.animals[uid],c.id,0):cave=c;break
		uid=""
	ck(uid!="","native mountain cave and mineral resident")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];a.hunger=45.0;a.thirst=40.0;a.energy=95.0
	var old:int=cave.seep_stock;var old_drink:int=w.totals.get("cave_water_eaten",0)
	O.admit(w)
	ck(w.habitat_records.has(uid) and not w.animals.has(uid),"cave resident removed from native AI registry")
	if not w.habitat_records.has(uid):quit(1);return
	ck(str(w.habitat_member_keys[uid]).begins_with("cave:"+cave.id+":"),"cave and species own clock")
	ck(w.Caves.occupied(w,cave.id,w.pos(a.underground.cell)),"archived cave body remains a placement constraint")
	for i in range(4):w.tick()
	ck(int(w.totals.get("cave_water_eaten",0))>old_drink and int(cave.seep_stock)<old,"finite shared cave water debit")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"canonical merged native restore")
	w.set_meta("lod_motion_focus",w.pos(cave.portals[0].surface));w.cohort_focus_changed()
	ck(w.animals.has(uid) and not w.habitat_records.has(uid) and w.animals[uid].personal_id==a.personal_id,"camera materializes original cave identity")
	print("CAVE_OWNER_RESULT ",JSON.stringify({"fails":failures,"minute":w.minute,"old_stock":old,"stock":cave.seep_stock,"drinks":w.habitat_drinks}))
	quit(0 if failures.is_empty() else 1)
