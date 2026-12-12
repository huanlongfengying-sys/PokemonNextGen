extends SceneTree
const P=preload("res://runtime/ecology/ecology_profiles.gd")
const D=preload("res://runtime/ecology/ecology_defense.gd")
func _initialize():call_deferred("run")
func old_egg_food(predator:Dictionary,prey:Dictionary)->bool:
	return prey.get("is_egg",false) and not predator.get("is_egg",false) and predator.get("uid","")!=prey.get("uid","") and not predator.has("containment") and not prey.has("containment") and P.body_material(prey)=="organic" and (P.get_profile(predator).get("meat_diet","") in ["carnivore","omnivore"] or not P.get_profile(predator).get("hunt_tags",[]).is_empty())
func old_prey_for(predator:Dictionary,prey:Dictionary,threat:bool=false)->bool:
	if predator.has("containment") or prey.has("containment") or (not threat and P.body_material(prey)!="organic"): return false
	if predator.get("uid","")!="" and predator.get("uid")==prey.get("uid",""):return false
	if not threat and prey.get("is_egg",false):return old_egg_food(predator,prey)
	var tag:String=P.get_profile(prey).get("prey_tag","")
	var profile:Dictionary=P.get_profile(predator)
	if threat and (P.same_family(predator,prey) or predator.get("species_id","")==prey.get("species_id","")): return false
	if tag!="" and tag in profile.get("threat_tags" if threat else "hunt_tags",[]): return true
	if threat or profile.get("meat_diet","")!="carnivore": return false
	var food:Dictionary=P.get_profile(prey)
	if P.aquatic_resident(predator)!=P.aquatic_resident(prey): return false
	var prey_mass:=float(food.get("native_weight_hg",0))*P.Size.mass_ratio(prey,food)
	var hunter_mass:=float(profile.get("native_weight_hg",0))*P.Size.mass_ratio(predator,profile)
	# Physical size and combat utility decide, not species identity or mobility.
	return prey_mass>0 and prey_mass<=hunter_mass*0.5

func run():
	var actors:Array=[]
	for id in P.FAMILY:
		actors.append({"species_id":id,"uid":id,"size_value":0.5,"is_egg":false})
		actors.append({"species_id":id,"uid":id+"_egg","size_value":0.1,"is_egg":true})
	for a in [{"species_id":"HUMAN","uid":"human:player","human_skill_actor":true},{"species_id":"HUMAN","uid":"human"},{"species_id":"PIDGEY","uid":"caught","containment":{}},{"species_id":"CATERPIE","uid":"shadow","projection":{}},{"species_id":"CATERPIE","uid":"morph","body_shape":{"parts":{"wing":[2,100]},"factor":100}},{"species_id":"PIDGEY","uid":"big","size_value":1.0},{"species_id":"PIDGEY","uid":"small","size_value":0.0},{"species_id":"CATERPIE","is_egg":true}]:actors.append(a)
	var mismatch:=0;var n:=0;var old_us:=0;var new_us:=0;var positive:=0
	for a in actors:
		for b in actors:
			var t:=Time.get_ticks_usec()
			var h:=old_prey_for(a,b);var threat:=old_prey_for(a,b,true)
			var expected:bool=(threat or h) and not a.get("is_egg",false)
			old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec()
			var actual:=P.prey_for(a,b);var actual_threat:=P.prey_for(a,b,true);var enemy:=D.natural_enemy(b,a)
			new_us+=Time.get_ticks_usec()-t
			if h!=actual or threat!=actual_threat or expected!=enemy or old_egg_food(a,b)!=P.egg_food(a,b):mismatch+=1
			positive+=int(expected);n+=1
	print("PREY_UNIFIED ",JSON.stringify({"pairs":n,"positive":positive,"mismatch":mismatch,"old_us":old_us,"new_us":new_us}))
	quit(0 if mismatch==0 and positive>0 else 1)
