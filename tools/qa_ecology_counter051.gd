extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.3,0.8)
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var unit=w.individual.unit(a); unit.learn_move("COUNTER"); a.merge(unit.state,true)
	a.iv.SPEED=0; b.iv.SPEED=31
	var recipe={"base":"COUNTER","carrier":"part_contact","mix":{"FIGHTING":100}}
	check(P.configure(w,a,recipe),"native counter recipe")
	var s:=start(w,a,b); check(not s.is_empty(),"real counter spar")
	if s.is_empty(): quit(1); return
	check(RT.Counter.offer(w,s,a).is_empty(),"no prior actual damage cannot counter")
	var c:Model=null
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if c!=null: c.advance_realtime(Motor.DT)
		elif releases(w).any(func(e):return e.data.move=="COUNTER"): c=clone(w)
		if results(w).any(func(e):return e.data.move=="COUNTER" and e.data.damage>0) or not w.duels.has(s.id): break
	var actual:=results(w).filter(func(e):return e.data.move=="COUNTER" and e.data.damage>0)
	check(not actual.is_empty(),"paid counter lands at local contact")
	if not actual.is_empty():
		var d:Dictionary=actual[0].data
		check(hits(w).any(func(e):return RT.Counter.matches(d.rt.counter,e,a.uid,s.id)) and d.damage<=2*d.rt.counter.amount and Stamina.valid_cost(d,"COUNTER"),"only actual preceding physical hit supplies bounded counter")
		check(c!=null and norm(c.snapshot())==norm(w.snapshot()) and clone(w)!=null,"counter deterministic resume")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="rt_move_released" and e.data.move=="COUNTER": e.data.counter.amount+=3; break
		check(not Model.new().restore(bad),"forged previous damage refused")
	else: print("COUNTER_DIAG ",results(w))
	print("COUNTER051_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
