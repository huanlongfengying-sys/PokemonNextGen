extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failed:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("SURVIVAL_REPAIR ","PASS " if ok else "FAIL ",label)
func run()->void:
	var w:=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3")
	var fish:Dictionary={};var source:Dictionary={};var dest:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_repair_probe","species_id":"MAGIKARP","is_egg":false,"size_value":0.0,"attached":"","alive":true}
	for r in w.resources.values():
		if r.kind!="aquatic" or r.stock<1 or not w.Entities.More.water_food_compatible(w,probe,r):continue
		var p:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var q:Vector2i=p+d
			if not w.Entities.liquid_at(w,q) or not w.Entities.Basins.supports(w,probe,q):continue
			if not w.SpatialMotion.landing_clear(w,probe,p) or not w.SpatialMotion.landing_clear(w,probe,q):continue
			var id:String=w.spawn("MAGIKARP",p,"MALE",false,[],true)
			if id!="":fish=w.animals[id];source=r;dest=q;break
		if not fish.is_empty():break
	ck(not fish.is_empty(),"real fish and connected aquatic patch")
	if fish.is_empty():quit(1);return
	fish.size_value=0.0;fish.hunger=90.0;fish.thirst=5.0;fish.energy=95.0
	w.motion_grid.clear();w.motion_index_cache={};w.geometry_shape_cache.erase(probe.uid)
	ck(w.FoodSearch.follow(w,fish,dest),"direct low-level aquatic follow accepts a real edge")
	var j:Dictionary=fish.get("rt_walk",fish.get("rt_space",{}))
	ck(j.get("forage_goal",[])==w.xy(dest) and fish.get("forage_search",{}).get("goal",[])==w.xy(dest) and w.valid_journey(fish,w.resources),"every queued edge has matching durable goal")
	var copy:=S.model("4,3")
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"in-flight direct swim survives native save/reload")
	copy=null
	var bad:Dictionary=w.snapshot()
	bad.animals[fish.uid].forage_search.erase("goal");bad.animals[fish.uid].forage_search.erase("until")
	copy=S.model("4,3")
	ck(not copy.restore(bad),"dangling search marker still rejected")
	copy=null
	var stock:int=source.stock;var before:float=fish.hunger
	ck(w.Entities.More.water_contact(w,fish,w.Motor.point3(w,fish)) and source.stock<stock and fish.hunger<before,"actual intake during ongoing edge consumes finite stock")
	ck(not j.has("forage_goal") and not fish.get("forage_search",{}).has("goal") and w.FoodSearch.pending(fish) and w.valid_journey(fish,w.resources),"intake clears continuation but preserves already paid motion")
	copy=S.model("4,3")
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"mid-edge meal state survives native save/reload")
	copy=null
	for i in range(480):
		if not w.FoodSearch.pending(fish):break
		w.advance_realtime(w.Motor.DT)
	ck(w.pos(fish.cell)==dest and not w.FoodSearch.pending(fish),"swim edge completes physically")
	ck(w.FoodSearch.navigate_to(w,fish,w.pos(source.cell)),"new paid swim goal")
	w.FoodSearch.abandon(fish)
	ck(w.valid_journey(fish,w.resources) and w.FoodSearch.pending(fish),"abandoned goal cannot invalidate live edge")
	for i in range(480):
		if not w.FoodSearch.pending(fish):break
		w.advance_realtime(w.Motor.DT)
	fish.hunger=100.0;fish.energy=17.0;fish.activity="search_failed"
	ck(w.FoodSearch.recover_budget(w,fish) and fish.energy>17.0 and fish.hunger==100.0,"starving aquatic forager can recover movement reserve after a failed search")
	# Select real ordinary (non-catalog) fruit from an established world.
	# Fresh test regions have no mature ordinary fruit; don't fabricate it.
	w=null
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty():ck(false,"read-only fruit fixture");quit(1);return
	var saved:Dictionary=rows[0].state
	w=S.restore_native(saved.regional_world.active,saved.ecology,S.known_ids(saved.ecology,saved.regional_world.dormant))
	rows.clear();saved={}
	ck(w!=null,"established ecosystem read-only fixture")
	if w==null:quit(1);return
	var actor:Dictionary={};var fruit:Dictionary={}
	for r in w.resources.values():
		if r.kind not in ["tree","shrub"] or w.Entities.Berries.is_plant(r) or int(r.get("environment",{}).get("products",{}).get("fruit",0))<=0:continue
		for d in w.DIRS:
			var p:Vector2i=w.pos(r.cell)+d
			if not w.walkable(p) or not w.SpatialMotion.landing_clear(w,{"uid":"qa_fruit","species_id":"GROWLITHE","is_egg":false,"size_value":0.0,"attached":"","alive":true},p):continue
			var uid:String=w.spawn("GROWLITHE",p,"MALE",false,[],true)
			if uid!="":actor=w.animals[uid];fruit=r;break
		if not actor.is_empty():break
	ck(not actor.is_empty(),"real ordinary fruit and carnivore")
	if not actor.is_empty():
		actor.size_value=0.0;actor.hunger=100.0;actor.thirst=5.0;actor.energy=30.0
		w.motion_grid.clear();w.motion_index_cache={}
		var total:=0
		for r in w.resources.values():total+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
		ck(w.SpecialFood.ordinary_fruit(w,actor,{},3) and actor.hunger<100.0,"urgent carnivore can consume actual ordinary fruit")
		var after:=0
		for r in w.resources.values():after+=int(r.get("environment",{}).get("products",{}).get("fruit",0))
		ck(after<total,"ordinary fruit consumption conserves inventory")
	print("SURVIVAL_REPAIR_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
