extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const P=preload("res://runtime/ecology/ecology_perception.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("INDEPENDENT_SENSE ","PASS " if ok else "FAIL ",label)
func run():
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty():quit(2);return
	var s:Dictionary=rows[0].state;var w:=S.restore_native(s.regional_world.active,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
	if w==null:quit(2);return
	var before:=JSON.stringify(w.snapshot(),"",true)
	var hunters:=0;var extended:=0;var candidate_errors:=0;var smell_hunters:=0;var smell_clues:=0;var wet_errors:=0;var hidden_errors:=0;var ranges:Dictionary={}
	var grid:Dictionary=w.SpatialMotion.grid_build(w)
	for a in w.animals.values():
		if not a.alive or a.is_egg or a.hp<=0 or not w.Profiles.hunts(a) or a.has("underground"):continue
		hunters+=1
		var radius:=P.detection_range(w,a)
		var legacy:float=384.0 if w.Profiles.aquatic_resident(a) else clampf(320.0+maxf(0.0,P.eye(w,a).z-10.0)*3.0,320.0,768.0)
		var ids:Dictionary={};w.motion_grid=grid
		for b in P.candidates(w,a,radius):ids[b.uid]=true
		w.motion_grid={}
		var actual:=0;var beyond:=0
		for b in w.animals.values():
			if not b.alive or b.is_egg or b.hp<=0 or not w.Profiles.prey_for(a,b):continue
			var seen:=P.direct(w,a,b)
			if seen:
				actual+=1
				if not ids.has(b.uid):candidate_errors+=1
				if w.Motor.point3(w,a).distance_to(w.Motor.point3(w,b))>legacy:beyond+=1
				if w.Profiles.aquatic_resident(a) and not w.Profiles.aquatic_resident(b):wet_errors+=1
				if w.Defense.concealed(w,b) or b.has("underground") or b.has("containment"):hidden_errors+=1
		if beyond>0:extended+=1
		var clues:=P.scent_clues(w,a)
		if not clues.is_empty():smell_hunters+=1;smell_clues+=clues.size()
		if a.species_id in ["GROWLITHE","ZUBAT","EKANS","SCYTHER","PIDGEY","HORSEA"]:ranges[a.uid]={"species":a.species_id,"vision_cells":P.range_px(w,a)/32.0,"scent_cells":P.range_px(w,a,"scent")/32.0,"direct_prey":actual,"beyond_legacy":beyond,"scent_clues":clues.size()}
	ck(hunters>0,"formal snapshot contains actual live hunters")
	ck(extended>0,"real prey detected beyond prior sensor radius")
	ck(candidate_errors==0,"live grid never drops a directly sensed eligible prey")
	ck(wet_errors==0 and hidden_errors==0,"no cross-medium or concealed direct detection")
	ck(smell_hunters>0,"live prey scent contributes actual search bearings")
	ck(before==JSON.stringify(w.snapshot(),"",true),"sensory audit grants no food or progression")
	print("INDEPENDENT_SENSE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"revision":rows[0].get("revision"),"hunters":hunters,"extended":extended,"candidate_errors":candidate_errors,"smell_hunters":smell_hunters,"smell_clues":smell_clues,"ranges":ranges}))
	quit(0 if failures.is_empty() else 1)
