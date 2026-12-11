extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("SENSE_QA ","PASS " if ok else "FAIL ",label)
func audit(w,label:String)->Dictionary:
	var predators:=0;var near:=0;var seen:=0;var pairs:=0;var critical:=0;var distances:Array=[];var groups:Dictionary={};var needs:=0.0;var prey_mass:=0.0;var prey_ids:Dictionary={}
	for a in w.animals.values():
		if not a.alive or a.is_egg or a.custody!="wild":continue
		var family:String=w.PopulationLimit.family(w,a)
		if not groups.has(family):groups[family]=[]
		groups[family].append(a.gender)
		if not w.Profiles.hunts(a) or not w.Entities.More.water_diet(w,a).is_empty() or w.Profiles.get_profile(a).get("meat_diet","")!="carnivore":continue
		predators+=1;critical+=int(a.hunger>=95);needs+=100.0*w.Profiles.Size.food_demand(a,w.Profiles.get_profile(a))
		var nearest:=9999;var visible:=false
		for b in w.animals.values():
			if not b.alive or b.is_egg or not w.Profiles.prey_for(a,b) or w.Profiles.aquatic_resident(a)!=w.Profiles.aquatic_resident(b):continue
			nearest=mini(nearest,w.distance(w.pos(a.cell),w.pos(b.cell)))
			if w.Birds.Life.seen(w,a,b,w.Birds.Life.hunt_radius(w,a)):visible=true
			prey_ids[b.uid]=true
		distances.append(nearest);near+=int(nearest<=24);seen+=int(visible)
	for id in prey_ids:
		var b:Dictionary=w.animals[id];prey_mass+=float(w.Meat.yield_g(w,b))*float(w.Meat.density(b))/1000.0
	for g in groups.values():
		if g.size()>=2:pairs+=1
	distances.sort()
	var r:Dictionary={"label":label,"live":w.animals.values().filter(func(a):return a.alive).size(),"families":groups.size(),"multi_member_families":pairs,"strict_predators":predators,"critical":critical,"within24":near,"visible":seen,"median_prey_distance":distances[distances.size()/2] if not distances.is_empty() else -1,"daily_hunter_nutrition":needs,"one_time_unique_prey_nutrition":prey_mass,"maximum_prey_days_if_all_killed":prey_mass/maxf(1.0,needs)}
	print("SENSE_AUDIT ",JSON.stringify(r));return r
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate();game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame;game.set_process(false)
	var w=game.ecology
	var fresh:=audit(w,"fresh unchanged founder count")
	ck(fresh.live==148 and fresh.families==74,"original two founder bodies per family, no added population")
	ck(fresh.within24>=fresh.strict_predators*0.65,"most strict hunters start within a real local prey habitat")
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	ck(not rows.is_empty() and game.apply_snapshot(rows[0].state),"existing official journal loads without relocation or reset")
	if rows.is_empty():quit(2);return
	w=game.ecology;var old:=audit(w,"official save")
	ck(old.live==75,"same old population preserved")
	var hunter:Dictionary={}
	for a in w.animals.values():
		if a.alive and a.species_id=="GROWLITHE":hunter=a;break
	if hunter.is_empty():quit(1);return
	var old_energy:float=hunter.energy;var old_hp:int=hunter.hp
	hunter.hp=w.Vitals.maximum(hunter);hunter.energy=95.0
	var radius:int=w.FoodSearch.travel_radius(w,hunter)
	hunter.energy=35.0
	ck(radius>8 and radius<=32 and w.FoodSearch.travel_radius(w,hunter)==0,"route radius derives from movement budget, exhausted hunter cannot fund a route")
	hunter.energy=old_energy;hunter.hp=old_hp
	var eye:Vector3=w.Birds.Life.eye(w,hunter)
	ck(eye.z>w.Motor.point3(w,hunter).z,"ground perception uses actual head height")
	var candidate:=hunter.duplicate(true);candidate.forage_search={"history":[[1,1],[2,2]],"goal":[3,3],"until":w.minute+90};candidate.hunger=100.0;candidate.thirst=20.0
	w.FoodSearch.fulfilled(candidate,true)
	ck(candidate.forage_search.history.size()==2 and not candidate.forage_search.has("goal"),"drinking does not erase unresolved food shortage evidence")
	w.FoodSearch.fulfilled(candidate,false)
	ck(candidate.forage_search.history.is_empty(),"paid food intake clears failed search history")
	var copy=S.restore_native(game.region_active,JSON.parse_string(JSON.stringify(w.snapshot())),w.get_meta("regional_known_ids",{}))
	ck(copy!=null,"official old state retains native restore compatibility")
	print("SENSE_QA_RESULT ",checks," failed=",failed," search_radius=",radius)
	root.remove_child(game);game.free();quit(0 if failed.is_empty() else 1)
