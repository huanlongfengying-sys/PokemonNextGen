extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty() or not game.apply_snapshot(rows[0].state):quit(2);return
	var w=game.ecology
	for a in w.animals.values():
		if not a.alive or a.is_egg or a.hunger<65 and a.thirst<70:continue
		var p:Dictionary=w.Profiles.get_profile(a);var wet:bool=w.Profiles.aquatic_resident(a)
		var info:Dictionary={"id":a.species_id,"cell":a.cell,"hunger":a.hunger,"thirst":a.thirst,"hp":w.Vitals.percent(a),"energy":a.energy,"activity":a.activity,"diet":p.diet,"meat":p.get("meat_diet",""),"mobile":w.Profiles.mobile(a),"target":a.target,"job":a.get("rt_walk",a.get("rt_space",{})),"retry":a.get("bird_hunt_retry",0),"guard":w.Defense.active(a),"hunt_ready":w.Birds.hunt_ready(w,a)}
		if w.Profiles.hunts(a):
			var visible:=0;var viable:=0;var best:Dictionary={};var paths:Dictionary=w.Birds.hunt_reach(w,a)
			for b in w.animals.values():
				if not b.alive or b.is_egg or not w.Profiles.prey_for(a,b) or not w.Birds.Life.seen(w,a,b,320.0):continue
				visible+=1;var value:Dictionary=w.Birds.hunt_value(w,a,b,w.Birds.hunt_steps(w,a,b,paths))
				if not value.is_empty():
					if value.viable:viable+=1
					if best.is_empty() or value.score>best.score:best=value;best.species=b.species_id
			info.merge({"visible_prey":visible,"viable_prey":viable,"best":best,"prey_count":w.Birds.prey_count(w,a)},true)
		if wet:
			var paths:=Reach.water_routes(w,w.pos(a.cell),w.ground_blockers(a.uid),40,a)
			var food:Array=w.Entities.More.water_food_choice(w,a,paths)
			info.merge({"wet_cells":paths.size(),"food_choices":food.size(),"best_food":food[0] if not food.is_empty() else {},"water_diet":w.Entities.More.water_diet(w,a)},true)
		print("SURVIVAL_DIAG ",JSON.stringify(info))
	root.remove_child(game);game.free();quit(0)
