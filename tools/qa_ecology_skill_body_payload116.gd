extends "res://tools/qa_ecology_unified_motion.gd"
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Cap=preload("res://runtime/ecology/ecology_skill_capabilities.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
func run()->void:
	test_case(false,"beak")
	test_case(true,"wing")
	print("SKILL116_BODY_PAYLOAD_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_case(air:bool,part:String)->void:
	var w:=fixture(); w.minute=420
	var a:Dictionary={}; var b:Dictionary={}
	for y in range(30,43):
		for x in range(6,26):
			var p:=Vector2i(x,y); var q:=p+Vector2i(2 if air else 3,0)
			var probe:Dictionary={"uid":"probe","species_id":"SPEAROW","is_egg":false,"size_value":0.5,"attached":""}
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,q): continue
			if air and (not Space.permits(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)) or not Space.permits(w,probe,Vector3(q.x*32,q.y*32,0),Vector3(q.x*32,q.y*32,36))): continue
			a=add(w,"SPEAROW",p); b=add(w,"SPEAROW",q)
			if not a.is_empty() and not b.is_empty(): break
			if not a.is_empty(): w.animals.erase(a.uid); a={}
			if not b.is_empty(): w.animals.erase(b.uid); b={}
		if not a.is_empty() and not b.is_empty(): break
	check(not a.is_empty() and not b.is_empty(),part+" legal species fixture")
	if a.is_empty() or b.is_empty(): return
	var move:=Cap.part_id(part); var recipe:Dictionary={"base":move,"carrier":"part_contact","mix":{"NORMAL":40,"FLYING":60}}
	recipe.payload=[{"kind":"damage","share":50,"when":{"op":"lte","metric":"age","value":12}},{"kind":"heal","share":50,"technique":Cap.HEAL}]
	for v in [a,b]:
		v.moves=v.moves.filter(func(m):return not P.melee(m.id))
		if v.moves.is_empty():
			var u=w.individual.unit(v); u.learn_move("GROWL"); v.merge(u.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0; v.contest.smart=255
		check(not v.moves.any(func(m):return P.melee(m.id)) and not w.individual.catalog.has_record("moves",move),part+" no learned local attack")
		check(Cap.available_bases(v).has(move) and P.configure(w,v,recipe),part+" declared anatomy and energy authorize actual recipe")
		if air:
			var at:=w.pos(v.cell); Space.step(w,v,at,at,"fly",true,0)
			check(finish(w,v) and Space.airborne(v),part+" physical takeoff")
	check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe),part+" graph roundtrip")
	var wrong:=recipe.duplicate(true); wrong.base=Cap.part_id("tail")
	check(not P.knows(w,a,wrong),part+" missing anatomy refused")
	wrong=recipe.duplicate(true); wrong.mix={"FIRE":100}
	check(not P.knows(w,a,wrong),part+" undeclared energy refused")
	check(P.Payload.profile_rows_valid(w.Profiles.get_profile(a),recipe),part+" profile recovery permitted")
	var before:=norm(a.moves); var b_before:=norm(b.moves)
	a.direction=6; b.direction=4; b.nature="TIMID"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var started:bool=w.Combat.start_air(w,a,b,"spar") if air else w.Combat.start(w,a.uid,b.uid)
	check(started,part+" real accepted spar")
	if not started: return
	var id:=w.duel_of(a.uid); var copy:Model=null; var saved:=false; var injured:=false
	for i in range(7000):
		w.advance_realtime(Motor.DT)
		if not injured and w.duels.has(id) and w.duels[id].phase=="realtime":
			injured=true
			for v in [a,b]: v.hp=12; v.hp_residual=0.0
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and w.events.any(func(e):return e.kind=="rt_move_released" and e.data.move==move):
			saved=true; copy=clone(w); check(copy!=null,part+" paid active window restores")
		if w.events.any(func(e):return e.kind=="battle_action" and e.data.move==move and e.data.damage>0 and e.data.rt.has("payload_heal")): break
		if not w.duels.has(id): break
	var found:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.move==move and e.data.damage>0 and e.data.rt.has("payload_heal"))
	check(not found.is_empty(),part+" actual swept hit")
	if found.is_empty(): print("PART_DIAG ",w.duels.get(id,{})," ACTORS ",a.cell," ",b.cell," EVENTS ",w.events.slice(-8)); return
	var d:Dictionary=found[0].data
	print("BODY_PAYLOAD_RECEIPT ",d)
	check(d.rt.payload_budget.rows.size()==2 and absf(d.rt.payload_heal.after-d.rt.payload_heal.before-float(d.rt.payload_heal.cap)*0.175)<0.000003,part+" actual fractional local healing")
	check(d.hp_before-d.hp_after==d.damage and Stamina.valid_cost(d,move) and d.stamina_cost==720,part+" original HP/SP ownership")
	check(d.rt.has("air_contact") if air else d.rt.get("body",{}).get("part")==part,part+" native geometry proof")
	check(norm(a.moves)==before and norm(b.moves)==b_before,part+" no fabricated learned move")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,part+" exact replay")
	var forged:=w.snapshot()
	for e in forged.events:
		if e.kind=="battle_action" and e.data.move==move and e.data.damage>0 and e.data.rt.has("payload_heal"):
			e.data.rt.payload_heal.after+=1; break
	var verifier:=clone(w)
	check(verifier!=null and not verifier.restore(forged),part+" forged extra healing rejected")
