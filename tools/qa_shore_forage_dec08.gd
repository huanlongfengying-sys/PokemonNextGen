extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failed:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("SHORE_FORAGE ","PASS " if ok else "FAIL ",label)
func finish()->void:
	print("SHORE_FORAGE_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
func run()->void:
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty():ck(false,"read-only formal fixture");finish();return
	var saved:Dictionary=rows[0].state
	var w:=S.restore_native(saved.regional_world.active,saved.ecology,S.known_ids(saved.ecology,saved.regional_world.dormant))
	rows.clear();saved={}
	if w==null:ck(false,"native restore");finish();return
	var probe:Dictionary={"uid":"qa_shore","species_id":"HORSEA","is_egg":false,"size_value":0.0,"attached":"","alive":true}
	var a:Dictionary={};var fruit:Dictionary={};var shore:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind not in ["tree","shrub"] or w.Entities.Berries.is_plant(r) or int(r.get("environment",{}).get("products",{}).get("fruit",0))<=0:continue
		var source:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var q:Vector2i=source+d;var p:Vector2i=q+d
			if not w.Entities.liquid_at(w,q) or not w.Entities.liquid_at(w,p):continue
			if not w.Entities.Basins.supports(w,probe,q) or not w.Entities.Basins.supports(w,probe,p):continue
			if not w.SpatialMotion.landing_clear(w,probe,p) or not w.SpatialMotion.landing_clear(w,probe,q):continue
			var uid:String=w.spawn("HORSEA",p,"MALE",false,[],true)
			if uid!="" and w.pos(w.animals[uid].cell)==p:a=w.animals[uid];fruit=r;shore=q;break
		if not a.is_empty():break
	ck(not a.is_empty(),"actual ripe fruit with two connected wet cells")
	if a.is_empty():finish();return
	a.size_value=0.0;a.hunger=100.0;a.thirst=5.0;a.energy=95.0
	w.motion_grid.clear();w.motion_index_cache={};w.geometry_shape_cache.erase(a.uid)
	var here:Vector2i=w.pos(a.cell);var options:Array=[{"id":fruit.id,"distance":2,"score":1.0}]
	for r in w.resources.values():
		if r.kind not in ["tree","shrub"] or int(r.get("environment",{}).get("products",{}).get("fruit",0))<=0:continue
		var p:Vector2i=w.pos(r.cell)
		if w.distance(here,p)>24 or w.Entities.liquid_at(w,p) or w.DIRS.any(func(d):return w.Entities.liquid_at(w,p+d)):continue
		options.append({"id":r.id,"distance":w.distance(here,p),"score":100.0})
		if options.size()>=8:break
	ck(options.size()>=7,"actual dry fruit decoys exceed six-candidate budget")
	var ranked:Array=w.FoodSearch.rank_shore_fruit(w,a,options)
	ck(ranked.size()==1 and ranked[0].id==fruit.id and shore in ranked[0].shore_goals,"reject unreachable higher-scoring fruit before truncation")
	var old:float=a.hunger;var stock:int=fruit.environment.products.fruit
	ck(w.FoodSearch.navigate_to(w,a,shore),"native physical swim to shoreline")
	for i in range(480):
		if not w.FoodSearch.pending(a):break
		w.advance_realtime(w.Motor.DT)
	ck(w.pos(a.cell)==shore and w.Entities.liquid_at(w,shore),"actor arrives at wet contact without dry-land traversal")
	ck(a.hunger<old and fruit.environment.products.fruit<stock,"actual finite shore fruit consumed")
	var copy:=S.model(w.get_meta("region_id"))
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"shore meal native snapshot reload")
	finish()
