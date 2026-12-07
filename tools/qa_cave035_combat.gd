extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const M=preload("res://runtime/ecology/ecology_motor.gd")
var checks:=0
var failed:=0
func check(ok:bool,name:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",name)
	if not ok: failed+=1
func clone(w:W)->W:
	var n:=W.new()
	n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true
	n.spatial_motion_enabled=true; n.size_variation_enabled=true; n.realtime_combat_enabled=true; n.continuous_ground_enabled=true; n.continuous_space_enabled=true
	return n if n.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func norm(v:Variant)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func _initialize()->void:
	var w:=W.new()
	w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.setup(20261204)
	var a:Dictionary={}; var b:Dictionary={}
	for p in w.animals.values():
		if p.species_id=="RATTATA":
			if a.is_empty(): a=p
			else: b=p
	if a.is_empty() or b.is_empty(): quit(1); return
	var c:Dictionary=w.caves["burrow:0001"]
	# Isolated ready actors, at two actual legal room cells. No damage or
	# battle receipt is injected; all releases and impacts use the live motor.
	for p in [a,b]:
		p.size_value=0.5; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.stress=0.0; p.social=10.0; p.cleanliness=100.0; p.nature="JOLLY"
		for k in p.contest: p.contest[k]=200
		p.cell=c.portals[0].surface.duplicate()
		check(C.enter(w,p,c.id,0),"actual entrance")
		p.underground.cell=[4,8] if p.uid==a.uid else [5,8]
		p.activity="rest"
	a.direction=6; b.direction=4
	check(not C.combat_clear(w,a,M.point(a),Vector2(0,0)),"solid rock denies movement")
	var outside:Dictionary={}
	for p in w.animals.values():
		if not p.has("underground") and p.alive: outside=p; break
	check(not C.combat_visible(w,a,outside) and not w.hit(a,outside,999),"cross-layer perception and damage denied")
	check(C.start_spar(w,a,b),"same cave and real room accept mutual spar")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	check(not C.leave(w,a,0),"active battle cannot exit or teleport")
	var hp:int=a.hp+b.hp; var before:=M.point(a)
	var pp:int=w.Realtime.pp_entry(a,"TACKLE").pp
	for i in range(24): w.advance_realtime(M.DT)
	var copy:=clone(w)
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"mid-battle underground save restores")
	var contact:=false; var count:=0
	while w.duels.has(id) and count<1600:
		w.advance_realtime(M.DT)
		if copy!=null: copy.advance_realtime(M.DT)
		count+=1
		for e in w.events:
			if e.kind=="hit" and e.data.get("session")==id:
				contact=true
	check(contact and a.hp+b.hp<hp and M.point(a)!=before,"real 60Hz tackle displaces and damages in cave")
	check(w.Realtime.pp_entry(a,"TACKLE").pp==pp,"shared stamina not PP")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"deterministic continuation from underground save")
	check(not w.duels.has(id),"bounded real battle ends")
	var saved:=clone(w)
	check(saved!=null,"historical local contact receipts restore")
	if saved!=null:
		var forged:Dictionary=w.snapshot()
		for e in forged.events:
			if e.kind=="hit" and e.data.get("session")==id:
				e.data.rt.source[0]+=100; break
		check(not saved.restore(forged),"forged underground impact rejected")
	print("CAVE_COMBAT_QA ",checks," failed=",failed," ticks=",count)
	quit(1 if failed else 0)
