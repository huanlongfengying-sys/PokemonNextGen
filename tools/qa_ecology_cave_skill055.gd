extends "res://tools/qa_cave035_combat.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	for move in ["BITE","SHADOWBALL","GUST","GROWL","HARDEN","FURYSWIPES"]:
		test_move(move)
	print("CAVE_SKILL055_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
func test_move(move:String)->void:
	var w:=W.new()
	w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.setup(20261204)
	var actors:Array=[]
	for a in w.animals.values():
		if a.species_id=="RATTATA": actors.append(a)
		if actors.size()==2: break
	if actors.size()!=2: check(false,"fixture"); return
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]; var c:Dictionary=w.caves["burrow:0001"]
	for p in actors:
		p.size_value=0.5; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.stress=0.0; p.social=10.0; p.cleanliness=100.0; p.nature="JOLLY"
		for k in p.contest: p.contest[k]=200
		var unit=w.individual.unit(p); unit.learn_move(move); p.merge(unit.state,true)
		var row:Dictionary=w.individual.catalog.get_record("moves",move)
		check(P.configure(w,p,{"base":move,"carrier":P.FORMS[move],"mix":{row.type:100}}),move+" recipe")
		p.cell=c.portals[0].surface.duplicate()
		check(C.enter(w,p,c.id,0),move+" entrance")
		p.underground.cell=[4,8] if p.uid==a.uid else [5,8]; p.activity="rest"
	a.direction=6; b.direction=4
	check(RT.Carrier.first_blocker(w,a,b,M.point(a),Vector2(0,0),"line")>=0,move+" rock blocks ray")
	check(C.start_spar(w,a,b),move+" legal spar")
	var id:String=w.duel_of(a.uid)
	if id=="": return
	var copy:W=null; var saved:=false
	for i in range(1000):
		w.advance_realtime(M.DT)
		if copy!=null: copy.advance_realtime(M.DT)
		elif not saved and w.events.any(func(e):return e.kind=="rt_move_released" and e.data.move==move):
			saved=true; copy=clone(w)
		if not w.duels.has(id): break
	var found:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.move==move and e.data.effect in ["damage","defense","debuff","combo"])
	if move=="SHADOWBALL": check(w.events.any(func(e):return e.kind=="battle_action" and e.data.move==move and e.data.effect=="immune"),"ghost cannot damage normal rodent")
	else: check(not found.is_empty(),move+" actual effect")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,move+" deterministic resume and history")
	check(not w.events.any(func(e):return e.kind=="skill_material_contact"),move+" no surface resource changes")