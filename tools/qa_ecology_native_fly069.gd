extends "res://tools/qa_ecology_unified_motion.gd"
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
func run()->void:
	for move in ["GUST","CONFUSION"]: test_move(move)
	print("NATIVE_FLY069_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_move(move:String)->void:
	var w:=fixture(); w.minute=420
	var a:Dictionary={}; var b:Dictionary={}
	for y in range(30,43):
		for x in range(6,26):
			var p:=Vector2i(x,y); var q:=p+Vector2i(2,0)
			var probe:Dictionary={"uid":"probe","species_id":"BUTTERFREE","is_egg":false,"size_value":0.5,"attached":""}
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,q): continue
			if not Space.permits(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)) or not Space.permits(w,probe,Vector3(q.x*32,q.y*32,0),Vector3(q.x*32,q.y*32,36)): continue
			a=add(w,"BUTTERFREE",p); b=add(w,"BUTTERFREE",q)
			if not a.is_empty() and not b.is_empty(): break
			if not a.is_empty(): w.animals.erase(a.uid); a={}
			if not b.is_empty(): w.animals.erase(b.uid); b={}
		if not a.is_empty() and not b.is_empty(): break
	check(not a.is_empty() and not b.is_empty(),"legal bird air fixture")
	if a.is_empty() or b.is_empty(): quit(1); return
	for v in [a,b]:
		var unit=w.individual.unit(v); unit.learn_move(move,0); v.merge(unit.state,true); v.moves=v.moves.filter(func(m):return m.id==move)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0
		v.contest.smart=255 if v.uid==a.uid else 0; v.ev.SPEED=0; v.iv.SPEED=0
		var learner=w.individual.unit(v); learner.learn_move(move); v.merge(learner.state,true)
		var row:Dictionary=w.individual.catalog.get_record("moves",move)
		check(RT.supported(v) and not v.has("skill_research") and RT.pp_entry(v,"TACKLE").is_empty(),move+" native mobility without invented Tackle")
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"actual takeoff")
	a.direction=6; b.direction=4; b.nature="BRAVE"
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"actual air spar accepted")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]; var m:Dictionary=s.rt.motors[a.uid]
	if not RT.Program.melee(move): check(RT.air_arm(w,s,a,b,m),"actual 3D attack preparation")
	var copy:Model=null; var saved:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and w.events.any(func(e):return e.kind=="rt_move_released" and e.data.move==move):
			saved=true; copy=clone(w)
		if not w.duels.has(s.id): break
	var found:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.move==move and e.data.effect in ["damage","defense","debuff"])
	print("FLY_DIAG ",w.events.filter(func(e):return e.kind in ["battle_action","rt_move_released","spar_finished","spar_cancelled"]))
	check(not found.is_empty(),move+" actual 3D effect")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,move+" exact resume")
	check(not found.is_empty() and found.all(func(e):return e.data.get("native_origin",false)),"native source proof and no fabricated research")
	check(w.events.filter(func(e):return e.kind=="rt_move_released").all(func(e):return e.data.move==move),"never releases unlearned Tackle")
	check(not a.has("skill_research") and not b.has("skill_research"),"no research ledger or mastery injected")
	if not found.is_empty():
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.get("native_origin",false): e.data.native_origin=false; break
		var verify:=clone(w); check(verify!=null and not verify.restore(bad),"native proof forgery rejected")