extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("HABITAT_MEMORY ","PASS " if ok else "FAIL ",label)
func run()->void:
	var w=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3");w.minute=480
	var M=w.Entities.More;var F=w.FoodSearch;var fish:Dictionary={}
	for r in w.resources.values():
		if r.kind!="aquatic" or r.stock<=0 or not M.water_food_compatible(w,{"species_id":"MAGIKARP"},r):continue
		var id:String=w.spawn("MAGIKARP",w.pos(r.cell),"MALE",false,[],false)
		if id!="":fish=w.animals[id];break
	ck(not fish.is_empty(),"native fish at compatible finite food patch")
	if fish.is_empty():quit(1);return
	fish.hunger=41.0;fish.thirst=80.0;fish.energy=95.0
	var food:Dictionary=w.resources[w.resource_at(w.pos(fish.cell))];var old:int=food.stock
	ck(M.forage_water(w,fish) and fish.hunger<41 and food.stock<old,"actual food receipt and stock debit")
	ck(F.recall(w,fish,"food").size()==1 and w.pos(F.recall(w,fish,"food")[0].cell)==w.pos(fish.cell),"real meal records physical food location")
	var drunk:int=w.totals.water_drunk;w.drink(fish)
	ck(w.totals.water_drunk>drunk and F.recall(w,fish,"water").size()==1,"actual water debit creates water memory")
	var copy=S.model("4,3")
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native snapshot with learned food and water memory restores")
	if copy.animals.has(fish.uid):ck(copy.FoodSearch.recall(copy,copy.animals[fish.uid],"food").size()==1,"remembered physical location survives reload")
	var bad:Dictionary=fish.duplicate(true);bad.forage_search.memory[0].last=w.minute+5
	ck(not F.valid(w,bad,w.minute),"reject future observation timestamps")
	# Controlled observation history to verify settlement policy, not a
	# claim of natural multi-day habitat migration in this short fixture.
	var p:Vector2i=w.pos(fish.cell)
	ck(not F.habitat_evidence(w,fish,p),"one meal is not enough to establish reliable habitat")
	w.minute+=60;F.remember(w,fish,"food",p)
	ck(F.habitat_evidence(w,fish,p),"repeated separated observations plus drinking qualify habitat")
	var family:String=w.HomeRanges.family(w,fish)
	var distant:=Vector2i(4,4) if w.distance(p,Vector2i(4,4))>20 else Vector2i(w.map_width-5,w.map_height-5)
	w.home_ranges[family]={"center":w.xy(distant),"radius":12,"occupied_hours":0,"last":w.minute,"claimed":false}
	w.HomeRanges.hourly(w)
	ck(w.pos(w.home_ranges[family].center)==p and w.pos(fish.cell)==p,"lone family settles actual successful habitat without teleport")
	var site:=Vector2i(-1,-1);var probe:Dictionary={"uid":"qa_patrol","species_id":"GROWLITHE","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(4,70):
		for x in range(4,120):
			var q:=Vector2i(x,y)
			if range(8).all(func(i):return w.walkable(q+Vector2i(i,0)) and w.SpatialMotion.landing_clear(w,probe,q+Vector2i(i,0))):site=q;break
		if site.x>=0:break
	var uid:String=w.spawn("GROWLITHE",site,"MALE",false,[],false) if site.x>=0 else ""
	ck(uid!="","native patrol body on legal terrain")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid]
	w.minute=ceili(float(w.minute)/60.0)*60+5*posmod(int(a.personal_id),12) if w.staggered_ticklist_enabled else ceili(float(w.minute)/60.0)*60
	a.hunger=15.0;a.thirst=5.0;a.energy=95.0;a.sleep_pressure=0.0;a.activity="rest"
	var begin:float=a.energy;var h:float=a.hunger;var mass:int=w.totals.get("meat_eaten_g",0)
	ck(F.patrol(w,a) and a.get("forage_search",{}).get("patrol",false),"healthy predator schedules physical patrol before hunger threshold")
	var goal:Vector2i=w.pos(a.get("forage_search",{}).get("goal",a.cell));var reached:=false
	for i in range(960):
		w.advance_realtime(w.Motor.DT)
		if w.pos(a.cell)==goal and not F.pending(a):reached=true;break
	ck(reached and w.pos(a.cell)!=site and a.energy<begin,"patrol arrives through paid native movement")
	ck(a.hunger>=h and int(w.totals.get("meat_eaten_g",0))==mass,"patrol cannot invent nutrition")
	ck(F.recall(w,a,"scout").size()>0,"completed patrol remembers actually visited point")
	ck(a.get("forage_search",{}).get("history",[]).is_empty(),"proactive exploration is not counted as starvation migration failure")
	print("HABITAT_MEMORY_RESULT ",checks," failed=",failed," patrol_from=",site," goal=",goal," actual=",a.cell," energy=",a.energy)
	quit(0 if failed.is_empty() else 1)
