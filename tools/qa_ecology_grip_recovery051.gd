extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func test_grip()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var unit=w.individual.unit(a); unit.learn_move("BIND"); a.merge(unit.state,true)
	var recipe={"base":"BIND","carrier":"part_contact","mix":{"NORMAL":100}}
	check(P.configure(w,a,recipe),"learned bind uses existing compiler")
	var s:=start(w,a,b); check(not s.is_empty(),"real grip spar")
	if s.is_empty(): return
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if s.rt.has("grip") or not w.duels.has(s.id): break
	check(s.rt.has("grip"),"actual local hit creates tether")
	if not s.rt.has("grip"): return
	var grip:Dictionary=s.rt.grip.duplicate(true)
	var old:=Motor.point(a)
	check(RT.Grip.caught(s,b.uid) and RT.Grip.holding(s,a.uid),"both ends of physical tether")
	var c:=clone(w); check(c!=null,"real tether restore")
	if c!=null:
		var bad:=w.snapshot(); bad.duels[s.id].rt.grip.until+=1
		check(not c.restore(bad),"forged duration refused")
		check(c.restore(w.snapshot()),"transactional restore")
	for i in range(120):
		w.advance_realtime(Motor.DT)
		if c!=null: c.advance_realtime(Motor.DT)
		if not s.rt.has("grip") or not w.duels.has(s.id): break
	check(not s.rt.has("grip"),"bounded real tether ends")
	var ev:=w.events.filter(func(e):return e.kind=="grip_escape")
	check(not ev.is_empty() and Stamina.valid_cost(ev[0].data,"EVADE"),"actual paid strength-based escape")
	check(Motor.point(a).distance_to(old)<0.1,"holder cannot walk away during grasp")
	check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"deterministic escape replay")
	check(clone(w)!=null,"released tether restore")
func test_heal()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var unit=w.individual.unit(a); unit.learn_move("RECOVER"); a.merge(unit.state,true)
	var recipe={"base":"RECOVER","carrier":"self_heal","mix":{"NORMAL":100}}
	check(P.configure(w,a,recipe) and P.compile(P.graph_for(recipe))==recipe,"shared self recovery program")
	check(not RT.Recovery.ready(w,a,recipe),"healthy body cannot farm healing")
	var s:=start(w,a,b); check(not s.is_empty(),"real recovery spar")
	if s.is_empty(): return
	# Controlled health fixture after legal invitation; no manufactured receipt.
	a.hp=ceili(float(Vitals.maximum(a))*0.60); a.hp_residual=0.0
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.move=="RECOVER" and e.data.effect=="heal") or not w.duels.has(s.id): break
	var actual:=results(w).filter(func(e):return e.data.move=="RECOVER" and e.data.effect=="heal")
	check(not actual.is_empty(),"actual paid recovery completes")
	if actual.is_empty(): return
	var d:Dictionary=actual[0].data
	check(Stamina.valid_cost(d,"RECOVER") and RT.Recovery.valid(d.rt.heal,recipe) and d.damage==0,"one HP owner, actual hunger thirst and SP")
	check(a.skill_research.hits==1 and clone(w)!=null,"heal trains and restores")
	var forged:=w.snapshot()
	for e in forged.events:
		if e.kind=="battle_action" and e.data.move=="RECOVER" and e.data.effect=="heal": e.data.rt.heal.after+=1
	var c:=Model.new()
	check(not c.restore(forged),"fake heal receipt refused")
func run()->void:
	test_grip(); test_heal()
	print("GRIP_RECOVERY051_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
