extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0)
	var first={"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":60,"BUG":40}}
	var second={"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":20,"BUG":80}}
	for a in actors:
		var unit=w.individual.unit(a); unit.learn_move("STRINGSHOT"); a.merge(unit.state,true)
		check(P.candidates(w,a).size()>=4,"native knowledge generates multiple energy ratios")
		check(P.configure(w,a,first),"real research configuration")
	actors[0].iv.SPEED=31; actors[1].iv.SPEED=0
	var s:=start(w,actors[0],actors[1])
	check(not s.is_empty(),"real practice session")
	if s.is_empty(): quit(1); return
	for i in range(1600):
		w.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
	var actual:=results(w).filter(func(e):return e.data.has("program") and e.data.damage>0)
	check(not actual.is_empty() and not w.duels.has(s.id),"actual practice naturally settles")
	if not actual.is_empty() and not w.duels.has(s.id):
		var a:Dictionary=w.animals[actual[0].uid]
		var prior:=norm(a.skill_research)
		check(P.configure(w,a,second) and P.records(a).size()==2 and a.skill_research.hits==0,"second variant keeps previous paid evidence")
		var n:=clone(w)
		check(n!=null and norm(n.snapshot())==norm(w.snapshot()),"multivariant save roundtrip")
		if n!=null:
			var bad:=w.snapshot(); bad.animals[a.uid].skill_library[P.recipe_key(first)].hits+=20
			check(not n.restore(bad),"forged archived mastery rejected")
		check(P.configure(w,a,first) and norm(a.skill_research)==prior,"switching back restores exact mastery")
		check(clone(w)!=null,"selection history reloads")
	var autonomous:=fixture(); autonomous.minute=480
	var duo:=pair(autonomous)
	for a in duo:
		var unit=autonomous.individual.unit(a); unit.learn_move("STRINGSHOT"); a.merge(unit.state,true)
		a.age=3000; a.entertainment=25.0
		a.activity_saturation.exercise=0.0
		a.nature="JOLLY"
	Combat.tick(autonomous)
	check(not autonomous.duels.is_empty() and duo.any(func(a):return a.has("skill_research")),"existing natural invitation chooses actual novel research")
	if not autonomous.duels.is_empty():
		var id:String=autonomous.duels.keys()[0]
		for i in range(2400):
			autonomous.advance_realtime(Motor.DT)
			if not autonomous.duels.has(id): break
		check(results(autonomous).any(func(e):return e.data.has("program")),"autonomous research spends SP in real spar")
		check(clone(autonomous)!=null,"autonomous research save continuity")
	print("SKILL_LIBRARY043_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)