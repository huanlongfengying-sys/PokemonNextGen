extends "res://tools/qa_cave035_combat.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var w:=W.new()
	w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.setup(20261204)
	var actors:Array=[]
	for a in w.animals.values():
		if a.species_id=="RATTATA": actors.append(a)
		if actors.size()==2: break
	if actors.size()!=2: check(false,"fixture"); quit(1); return
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]; var c:Dictionary=w.caves["burrow:0001"]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"velocity","percent":50},{"op":"accelerate","rate":300,"percent":100},{"op":"track","rate":8},{"op":"distance","pixels":3},{"op":"shape","form":"line"}],"payload":[{"kind":"damage","share":50},{"kind":"bind","share":50,"technique":"STRINGSHOT"}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in actors:
		p.size_value=0.5; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.stress=0.0; p.social=10.0; p.cleanliness=100.0; p.nature="JOLLY"
		for k in p.contest: p.contest[k]=200
		var unit=w.individual.unit(p)
		var j:=0
		for move in ["SHADOWBALL","STRINGSHOT","GUST"]:
			if not unit.state.moves.any(func(m):return m.id==move):
				unit.learn_move(move,-1 if unit.state.moves.size()<4 else j)
			j+=1
		p.merge(unit.state,true)
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"learned cave composite")
		p.cell=c.portals[0].surface.duplicate()
		check(C.enter(w,p,c.id,0),"actual entrance")
		p.underground.cell=[4,8] if p.uid==a.uid else [5,8]; p.activity="rest"
	a.direction=6; b.direction=4
	var unsupported:=recipe.duplicate(true); unsupported.vm=[{"op":"reflect","count":1}]
	check(P.composite_venue_permits({"cave":c.id},recipe) and P.composite_venue_permits({"cave":c.id},unsupported),"cave reflection now admitted by verified adapter")
	check(RT.Carrier.first_blocker(w,a,b,M.point(a),Vector2(0,0),"line")>=0,"actual wall blocks trajectory")
	check(C.start_spar(w,a,b),"legal underground spar")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var copy:W=null; var saved:=false; var found:Dictionary={}
	for i in range(1000):
		w.advance_realtime(M.DT)
		if copy!=null: copy.advance_realtime(M.DT)
		if not w.duels.has(id): break
		var m:Dictionary=w.duels[id].rt.motors[a.uid]
		if not saved and m.phase=="dash" and m.attack.get("program",{}).has("vm"):
			saved=true; copy=clone(w)
		var hits:=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_budget"))
		if not hits.is_empty(): found=hits[0].data; break
	check(not found.is_empty(),"actual composite cave hit")
	if not found.is_empty():
		print("CAVE_RECEIPT ",found)
		check(found.damage>0 and found.rt.cave==c.id and found.rt.carrier.shape=="line" and found.rt.payload_bind.duration==60,"actual cave shape, HP and binding")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"cave mid-cast exact replay")
		var restored:=clone(w); check(restored!=null,"cave composite history restore")
		if restored!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_budget"):
					e.data.rt.carrier.trace.targets[-1][0]+=100; break
			check(not restored.restore(forged),"forged cave trajectory refused")
	check(not w.events.any(func(e):return e.kind=="skill_material_contact"),"no surface material effects")
	print("SKILL088_CAVE_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
