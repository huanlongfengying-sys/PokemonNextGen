extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
func _initialize():call_deferred("run")
func run():
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty():quit(1);return
	var s:Dictionary=rows[0].state;var w:=S.restore_native(s.regional_world.active,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
	if w==null:quit(2);return
	var insects:Array=[]
	for b in w.animals.values():
		if b.alive and b.species_id=="CATERPIE":insects.append(b)
	print("PREY_BASE ",JSON.stringify({"revision":rows[0].get("revision"),"region":s.regional_world.active,"minute":w.minute,"insects":insects.size(),"cells":insects.map(func(b):return b.cell)}))
	for a in w.animals.values():
		if not a.alive or a.is_egg or not w.Profiles.hunts(a):continue
		if a.hunger<70 and a.species_id not in ["PIDGEY","SPEAROW","EKANS","GROWLITHE","SCYTHER","SEEL","HORSEA","TENTACOOL"]:continue
		var radius:float=w.Birds.Life.hunt_radius(w,a);var p:Vector3=w.Motor.point3(w,a);var nearest:=INF;var tags:=0;var nearby:=0;var visible:=0;var legal:=0;var viable:=0;var all_near:=0;var all_visible:=0;var all_viable:=0;var best:Dictionary={};var paths:Dictionary=w.Birds.hunt_reach(w,a)
		for b in w.animals.values():
			if not b.alive or b.is_egg or b.hp<=0 or not w.Profiles.prey_for(a,b):continue
			var insect:bool=b.species_id=="CATERPIE";var d:float=p.distance_to(w.Motor.point3(w,b))
			if insect:tags+=1;nearest=minf(nearest,d)
			if d>radius:continue
			all_near+=1
			if insect:nearby+=1
			if b.attached!="" or w.duel_of(b.uid)!="" or w.Defense.concealed(w,b) or not w.Birds.Life.seen(w,a,b,radius):continue
			all_visible+=1
			if insect:visible+=1
			var steps:float=w.Birds.hunt_steps(w,a,b,paths)
			if steps<0:continue
			if insect:legal+=1
			var v:Dictionary=w.Birds.hunt_value(w,a,b,steps)
			if best.is_empty() or v.get("score",-INF)>best.get("score",-INF):best=v.duplicate();best.prey=b.species_id
			if v.get("viable",false):
				all_viable+=1
				if insect:viable+=1
		print("PREY_HUNTER ",JSON.stringify({"species":a.species_id,"uid":a.uid,"cell":a.cell,"hunger":a.hunger,"hp":a.hp,"energy":a.energy,"thirst":a.thirst,"ready":w.Birds.hunt_ready(w,a),"radius_tiles":radius/32.0,"caterpie_eligible":tags,"caterpie_nearest_tiles":nearest/32.0 if not is_inf(nearest) else null,"caterpie_in_radius":nearby,"caterpie_visible":visible,"caterpie_legal":legal,"caterpie_viable":viable,"all_in_radius":all_near,"all_visible":all_visible,"all_viable":all_viable,"best":best}))
	quit(0)
