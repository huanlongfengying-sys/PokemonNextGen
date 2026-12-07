extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func test_form(move:String,form:String)->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0)
	var recipe={"base":move,"carrier":form,"mix":{"BUG":100}}
	check(P.compile(P.graph_for(recipe))==recipe,move+" typed recipe")
	for a in actors:
		var unit=w.individual.unit(a); unit.learn_move(move); unit.learn_move("STRINGSHOT"); a.merge(unit.state,true)
		check(P.configure(w,a,recipe),move+" learned native base and bug energy")
	actors[0].iv.SPEED=31; actors[1].iv.SPEED=0
	var s:=start(w,actors[0],actors[1])
	check(not s.is_empty(),move+" real invitation")
	if s.is_empty(): return
	var copied:Model=null; var paid:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if not paid and releases(w).any(func(e):return e.data.move==move):
			paid=true; copied=clone(w); check(copied!=null,move+" paid flight save")
		elif copied!=null: copied.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.move==move and e.data.damage>0): break
	var actual:=results(w).filter(func(e):return e.data.move==move and e.data.damage>0)
	check(paid and not actual.is_empty(),move+" actual released carrier contacts")
	if not actual.is_empty():
		var d:Dictionary=actual[0].data
		check(d.rt.carrier.shape==form and Stamina.valid_cost(d,move) and Carrier.valid_contact(w.animals[d.target],d.rt.carrier,Motor.unpack(d.rt.target)),move+" shape-specific actual swept proof and native SP")
		check(not d.rt.has("recoil") and not d.rt.has("net_until"),move+" no fictitious body recoil or net slow")
		check(copied!=null and norm(copied.snapshot())==norm(w.snapshot()) and clone(w)!=null,move+" deterministic impact save")
func run()->void:
	test_form("SHADOWBALL","ball")
	test_form("GUST","line")
	print("CARRIERS044_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)