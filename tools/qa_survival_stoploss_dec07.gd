extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("STOPLOSS ","PASS " if ok else "FAIL ",label)
func run()->void:
	var w=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3");w.minute=480
	var site:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_stoploss","species_id":"GROWLITHE","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(4,70):
		for x in range(4,120):
			var q:=Vector2i(x,y)
			if range(8).all(func(i):return w.walkable(q+Vector2i(i,0)) and w.SpatialMotion.landing_clear(w,probe,q+Vector2i(i,0))):site=q;break
		if site.x>=0:break
	var uid:String=w.spawn("GROWLITHE",site,"MALE",false,[],false)
	var vid:String=w.spawn("RATTATA",site+Vector2i(4,0),"FEMALE",false,[],false)
	ck(uid!="" and vid!="","native controlled fixture")
	if uid=="" or vid=="":quit(1);return
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[vid]
	a.hunger=80.0;a.thirst=10.0;a.energy=80.0
	# A real accepted movement job is held at its unchanged physical point
	# across the watchdog interval: controlled no-progress counterexample.
	ck(w.Motor.queue_ground(w,a,site+Vector2i.RIGHT,"crawl"),"accepted ordinary motor job")
	a.forage_search={"history":[],"goal":w.xy(site+Vector2i(4,0)),"until":w.minute+90}
	var p:Vector3=w.Motor.point3(w,a);var energy:float=a.energy;var hunger:float=a.hunger
	ck(not w.FoodSearch.watch_progress(w,a),"first observation does not abort")
	w.minute+=10
	ck(not w.FoodSearch.watch_progress(w,a),"short transient delay allowed")
	w.minute+=5
	ck(w.FoodSearch.watch_progress(w,a) and not w.FoodSearch.pending(a) and not a.forage_search.has("goal"),"stationary job released after bounded interval")
	ck(w.Motor.point3(w,a)==p and a.energy==energy and a.hunger==hunger,"cancellation preserves exact position and physiology")
	ck(a.has("space_ground_reject") and a.space_ground_retry>w.minute,"failed stand receives temporary rejection")
	a.bird_hunt={"prey":vid,"started":w.minute,"caught":false,"last_seen":b.cell.duplicate()};a.hunger=60.0;a.hp=1;a.energy=80.0
	ck(w.Birds.unsafe_contact(w,a,b),"live overwhelming opponent triggers retreat")
	w.Birds.end_hunt(w,a,"unsafe_contact")
	ck(a.bird_hunt_retry==w.minute+30 and not a.has("bird_hunt"),"injured hungry hunter no longer waits three hours")
	a.hunger=100.0;a.energy=10.0;a.activity="rest";var before:float=a.energy
	ck(w.FoodSearch.recover_budget(w,a) and a.activity=="sleep" and a.energy>before,"low energy selects real rest rather than another expedition")
	ck(a.hunger==100.0 and a.hp==1,"rest cannot create nutrition or HP")
	var fish:Dictionary={}
	for r in w.resources.values():
		if r.kind!="aquatic" or r.stock<=0 or not w.Entities.More.water_food_compatible(w,{"species_id":"MAGIKARP"},r):continue
		var id:String=w.spawn("MAGIKARP",w.pos(r.cell),"FEMALE",false,[],false)
		if id!="":fish=w.animals[id];break
	ck(not fish.is_empty(),"native water feeder")
	if not fish.is_empty():
		fish.hunger=85.0;fish.thirst=20.0;fish.energy=12.0
		var r:Dictionary=w.resources[w.resource_at(w.pos(fish.cell))];var stock:int=r.stock
		ck(w.FoodSearch.nutrition_job(w,fish,true) and fish.hunger<85.0 and r.stock<stock,"common survival owner accepts actual nearby aquatic food before rest")
	var copy=S.model("4,3")
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native state validates after cancelled jobs and actual intake")
	print("STOPLOSS_RESULT ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
