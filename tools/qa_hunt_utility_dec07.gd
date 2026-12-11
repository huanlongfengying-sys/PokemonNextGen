extends SceneTree
var failed:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
func find_actor(w,id:String)->Dictionary:
	for a in w.animals.values():
		if a.species_id==id and a.alive:return a
	return {}
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var hunter:=find_actor(w,"AERODACTYL");var prey:=find_actor(w,"CATERPIE");var larger:=find_actor(w,"RATTATA")
	check(not hunter.is_empty() and not prey.is_empty() and not larger.is_empty(),"formal native founders")
	if hunter.is_empty() or prey.is_empty() or larger.is_empty():quit(2);return
	# Controlled evaluation only: no kill, no created resources, no production save.
	for a in [hunter,prey,larger]:
		w.individual.update_level(a,20 if a.uid==hunter.uid else 5);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0;a.energy=95.0;a.hunger=80.0 if a.uid==hunter.uid else 10.0
	var before:Dictionary=hunter.duplicate(true)
	var near:Dictionary=w.Birds.hunt_value(w,hunter,larger,2.0)
	var far:Dictionary=w.Birds.hunt_value(w,hunter,larger,14.0)
	var failed_before:Dictionary=w.Birds.hunt_value(w,hunter,larger,2.0,true)
	var small:Dictionary=w.Birds.hunt_value(w,hunter,prey,2.0)
	check(not near.is_empty() and near.viable,"reachable manageable profitable prey")
	check(near.score>far.score and near.energy<far.energy,"distance pays expected travel cost")
	check(near.success>failed_before.success and near.score>failed_before.score,"recent failure lowers confidence")
	check(near.gain>=small.gain,"real edible mass and density estimate")
	check(hunter==before,"evaluation grants no food HP energy or damage")
	check(w.Birds.hunt_value(w,hunter,larger,-1.0).is_empty(),"unreachable prey rejected")
	w.individual.update_level(larger,90);larger.hp=w.Vitals.maximum(larger)
	var dangerous:Dictionary=w.Birds.hunt_value(w,hunter,larger,2.0)
	check(dangerous.success<near.success and dangerous.injury>near.injury and not dangerous.viable,"strong opponent rejected")
	hunter.energy=10.0
	check(not w.Birds.hunt_value(w,hunter,prey,2.0).viable,"exhausted hunter cannot justify chase")
	hunter.energy=95.0;hunter.hp=1
	check(not w.Birds.hunt_value(w,hunter,larger,2.0).viable,"injured hunter re-evaluates and abandons stronger prey")
	hunter.hp=w.Vitals.maximum(hunter)
	hunter.energy=95.0;hunter.hunger=10.0
	check(w.Birds.hunt_value(w,hunter,prey,2.0).gain<=10.0,"intake bounded by appetite")
	var aquatic:=find_actor(w,"TENTACOOL")
	check(not aquatic.is_empty() and w.Birds.hunt_steps(w,aquatic,prey,{})<0.0,"water resident cannot pursue land prey")
	var strict:Dictionary=w.Profiles.get_profile(hunter)
	check(strict.get("meat_diet","")=="carnivore" and not w.FoodSearch.cheap_food(w,hunter,strict),"strict carnivore cannot substitute plants")
	print("HUNT_UTILITY_RESULT ",checks-failed,"/",checks," near=",JSON.stringify(near)," small=",JSON.stringify(small)," far=",JSON.stringify(far)," dangerous=",JSON.stringify(dangerous))
	root.remove_child(game);game.free();quit(0 if failed==0 else 1)
