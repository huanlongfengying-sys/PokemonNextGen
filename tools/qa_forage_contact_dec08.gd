extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failed:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("FORAGE_CONTACT ","PASS " if ok else "FAIL ",label)
func finish()->void:
	print("FORAGE_CONTACT_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
func fruit_near(w,p:Vector2i)->bool:
	for kind in ["berry","shrub","tree"]:
		for id in w.indexed_resource_ids(kind,p,1):
			var r:Dictionary=w.resources[id]
			if w.distance(p,w.pos(r.cell))>1:continue
			if (kind=="berry" and r.stock>0) or int(r.get("environment",{}).get("products",{}).get("fruit",0))>0:return true
	return false
func run()->void:
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty():ck(false,"read-only formal fixture");finish();return
	var saved:Dictionary=rows[0].state
	var w:=S.restore_native(saved.regional_world.active,saved.ecology,S.known_ids(saved.ecology,saved.regional_world.dormant))
	rows.clear();saved={}
	if w==null:ck(false,"native restore");finish();return
	var probe:Dictionary={"uid":"qa_contact","species_id":"GROWLITHE","is_egg":false,"size_value":0.0,"attached":"","alive":true}
	var a:Dictionary={};var goal:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind not in ["tree","shrub"] or w.Entities.Berries.is_plant(r) or int(r.get("environment",{}).get("products",{}).get("fruit",0))<=0:continue
		var source:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var p:Vector2i=source+d*2;var q:Vector2i=source+d
			if not w.walkable(p) or not w.walkable(q) or fruit_near(w,p):continue
			if not w.SpatialMotion.landing_clear(w,probe,p) or not w.SpatialMotion.landing_clear(w,probe,q):continue
			var uid:String=w.spawn("GROWLITHE",p,"MALE",false,[],true)
			if uid!="":a=w.animals[uid];goal=q;break
		if not a.is_empty():break
	ck(not a.is_empty(),"actual mature fruit and legal paid approach")
	if a.is_empty():finish();return
	a.size_value=0.0;a.hunger=100.0;a.thirst=5.0;a.energy=95.0
	w.motion_grid.clear();w.motion_index_cache={};w.geometry_shape_cache.erase(a.uid)
	var initial:Vector2i=w.pos(a.cell);var minute:int=w.minute
	ck(not w.FoodSearch.emergency_contact(w,a) and a.hunger==100.0 and not w.FoodSearch.pending(a),"contact-only search neither feeds nor moves from outside contact")
	var total:=0
	for r in w.resources.values():total+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
	# Model a prior failed ordinary intake probe in this biology tick.
	w.set_meta("forage_intake_probe",{a.uid:minute})
	ck(w.FoodSearch.follow(w,a,goal),"native queued edge to fruit contact")
	for i in range(480):
		if not w.FoodSearch.pending(a):break
		w.advance_realtime(w.Motor.DT)
	ck(w.minute==minute and w.pos(a.cell)==goal and w.pos(a.cell)!=initial,"physical arrival within same biological tick")
	ck(a.hunger<100.0 and not w.FoodSearch.pending(a),"edge completion eats before the next biology tick")
	var after:=0
	for r in w.resources.values():after+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
	ck(after<total,"finite mature fruit debited")
	var hunger:float=a.hunger
	ck(not w.FoodSearch.emergency_contact(w,a) and a.hunger==hunger,"same-minute repeated intake rejected")
	var copy:=S.model(saved.get("regional_world",{}).get("active",w.get_meta("region_id")))
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"actual completed meal state reloads")
	finish()
