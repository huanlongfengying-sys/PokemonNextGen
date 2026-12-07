extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5)
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var recipe={"base":"PROTECT","carrier":"barrier","mix":{"NORMAL":100}}
	check(P.compile(P.graph_for(recipe))==recipe,"typed guard uses same compiler")
	check(not P.configure(w,b,recipe),"unlearned shield rejected")
	var unit=w.individual.unit(b); unit.learn_move("PROTECT"); b.merge(unit.state,true)
	check(P.configure(w,b,recipe),"learned shield")
	var s:=start(w,a,b); check(not s.is_empty(),"real spar")
	if s.is_empty(): quit(1); return
	var initial_hp:int=b.hp; var loaded:Model=null
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if loaded!=null: loaded.advance_realtime(Motor.DT)
		if loaded==null and releases(w).any(func(e):return e.uid==b.uid and e.data.move=="PROTECT"):
			loaded=clone(w)
		if results(w).any(func(e):return e.data.move=="PROTECT" and e.data.effect=="defense"): break
	var guards:=results(w).filter(func(e):return e.data.move=="PROTECT" and e.data.effect=="defense")
	check(not guards.is_empty(),"paid shield intercepts actual incoming attack")
	if not guards.is_empty():
		var d:Dictionary=guards[0].data
		var blocked:=results(w).filter(func(e):return e.data.rt.reason=="guard_blocked" and e.data.rt.guard==d.rt.guard)
		check(blocked.size()==1 and blocked[0].data.damage==0 and b.hp==initial_hp,"one matching blocked attack with no invented HP damage")
		check(Stamina.valid_cost(d,"PROTECT") and b.skill_research.hits==1,"paid successful intercept trains shield")
		check(loaded!=null and norm(loaded.snapshot())==norm(w.snapshot()),"midshield save and replay")
		check(clone(w)!=null,"actual shield receipt reload")
	print("BARRIER046_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)