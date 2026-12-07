extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func test_sound()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var p={"base":"GROWL","carrier":"sound","mix":{"NORMAL":100}}
	for actor in actors:
		var unit=w.individual.unit(actor); unit.learn_move("GROWL"); actor.merge(unit.state,true)
		check(P.configure(w,actor,p),"learned sound recipe")
	check(P.compile(P.graph_for(p))==p,"sound arrival and debuff compile")
	var s:=start(w,a,b); check(not s.is_empty(),"actual sound spar")
	if s.is_empty(): return
	var before:int=a.hp+b.hp
	var c:Model=null
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if c!=null: c.advance_realtime(Motor.DT)
		elif releases(w).any(func(e):return e.data.move=="GROWL"): c=clone(w)
		if results(w).any(func(e):return e.data.move=="GROWL" and e.data.effect=="debuff"): break
	var actual:=results(w).filter(func(e):return e.data.move=="GROWL" and e.data.effect=="debuff")
	check(not actual.is_empty(),"finite actual wave arrival")
	if actual.is_empty(): return
	var d:Dictionary=actual[0].data; var target:Dictionary=w.animals[d.target]
	check(a.hp+b.hp==before and Stamina.valid_cost(d,"GROWL") and d.damage==0,"sound does not fabricate physical damage")
	check(RT.effective_stat(w,target,"ATTACK")==floorf(float(w.individual.stats(target).ATTACK)/1.5),"actual negative attack stage")
	check(c!=null and norm(c.snapshot())==norm(w.snapshot()) and clone(w)!=null,"sound propagation replay")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="battle_action" and e.data.move=="GROWL" and e.data.effect=="debuff": e.data.rt.sound.age=1; break
	check(not Model.new().restore(bad),"forged early arrival refused")
func test_quick()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var p={"base":"QUICKATTACK","carrier":"body_contact","mix":{"NORMAL":100}}
	var unit=w.individual.unit(a); unit.learn_move("QUICKATTACK"); a.merge(unit.state,true)
	check(P.configure(w,a,p),"native quick attack recipe")
	var s:=start(w,a,b); check(not s.is_empty(),"actual quick attack spar")
	if s.is_empty(): return
	var origin:=Motor.point(a); var moved:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if Motor.point(a).distance_to(origin)>0.1: moved=true
		if results(w).any(func(e):return e.data.move=="QUICKATTACK" and e.data.damage>0): break
	var actual:=results(w).filter(func(e):return e.data.move=="QUICKATTACK" and e.data.damage>0)
	check(not actual.is_empty() and moved,"real accelerated body contact")
	if actual.is_empty(): return
	check(Stamina.valid_cost(actual[0].data,"QUICKATTACK") and clone(w)!=null,"paid motion and real contact restore")
func test_selfcare()->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]
	var unit=w.individual.unit(a); unit.learn_move("RECOVER"); a.merge(unit.state,true)
	a.hp=ceili(float(Vitals.maximum(a))*0.6); a.hp_residual=0.0
	var energy:=Stamina.units(a); var old:int=a.hp
	check(RT.Recovery.selfcare(w,a) and a.hp>old and Stamina.units(a)==energy-Stamina.cost("RECOVER"),"life recovery really spends shared SP")
	check(not RT.Recovery.selfcare(w,a),"no repeated free healing")
	check(clone(w)!=null,"life recovery receipt reload")
func run()->void:
	test_sound(); test_quick(); test_selfcare()
	print("SOUND_MOTION053_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
