extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const B=preload("res://runtime/ecology/ecology_skill_body.gd")
const Boost=preload("res://runtime/ecology/ecology_skill_boost.gd")
func test_body()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0)
	var recipe={"base":"BITE","carrier":"part_contact","mix":{"DARK":60,"BUG":40}}
	check(P.compile(P.graph_for(recipe))==recipe,"shared typed program")
	check(not B.permits(actors[0],"WINGATTACK"),"worm cannot strike with wings")
	var registered:Array=[]
	check(B.register_hit(registered,"target") and not B.register_hit(registered,"target"),"upstream hitbox one-hit registration")
	for a in actors:
		var unit=w.individual.unit(a); unit.learn_move("BITE"); unit.learn_move("STRINGSHOT"); a.merge(unit.state,true)
		check(P.configure(w,a,recipe),"native known bite and insect energy")
	var s:=start(w,actors[0],actors[1])
	check(not s.is_empty(),"accepted actual spar")
	if s.is_empty(): return
	var copy:Model=null
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif releases(w).any(func(e):return e.data.move=="BITE"): copy=clone(w)
		if results(w).any(func(e):return e.data.move=="BITE" and e.data.damage>0): break
	var actual:=results(w).filter(func(e):return e.data.move=="BITE" and e.data.damage>0)
	check(not actual.is_empty(),"actual local mouth contact")
	if actual.is_empty(): return
	var d:Dictionary=actual[0].data
	check(Stamina.valid_cost(d,"BITE") and d.hp_before-d.hp_after==d.damage and d.rt.body.part=="mouth" and not d.rt.has("recoil"),"one paid local body hit, not dash")
	check(B.valid_contact(w.animals[actual[0].uid],w.animals[d.target],"BITE",Motor.unpack(d.rt.source),Motor.unpack(d.rt.target),d.rt.body),"actual swept mouth geometry")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"mid-action save/replay")
	if copy!=null:
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.move=="BITE" and e.data.damage>0: e.data.rt.body.to[0]+=50; break
		check(not copy.restore(bad),"forged local contact refused")
func test_boost()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var unit=w.individual.unit(a); unit.learn_move("HARDEN"); a.merge(unit.state,true)
	var recipe={"base":"HARDEN","carrier":"self_boost","mix":{"NORMAL":100}}
	check(P.configure(w,a,recipe) and P.compile(P.graph_for(recipe))==recipe,"native self boost graph")
	var original:Dictionary=w.individual.stats(a).duplicate()
	var s:=start(w,a,b)
	check(not s.is_empty(),"real boost spar")
	if s.is_empty(): return
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.move=="HARDEN" and e.data.effect=="defense"): break
	var actual:=results(w).filter(func(e):return e.data.move=="HARDEN" and e.data.effect=="defense")
	check(not actual.is_empty(),"paid self boost actually completes")
	if actual.is_empty(): return
	var d:Dictionary=actual[0].data; var m:Dictionary=s.rt.motors[a.uid]
	check(Stamina.valid_cost(d,"HARDEN") and d.damage==0 and Boost.active(s,m),"actual finite paid buff")
	check(RT.effective_stat(w,a,"DEFENSE")==floorf(float(w.individual.stats(a).DEFENSE)*1.5),"upstream stage table changes effective defense")
	check(w.individual.stats(a)==original,"base attributes unchanged")
	check(a.skill_research.hits==1 and clone(w)!=null,"successful boost trains and reloads")
	var restored:=clone(w)
	if restored!=null:
		var forged:=w.snapshot(); forged.duels[s.id].rt.motors[a.uid].body_boost.until+=1
		check(not restored.restore(forged),"forged active duration rejected against paid receipt")
	check(P.selected(w,s,a).is_empty(),"active boost cannot stack")
	s.rt.ticks=int(m.body_boost.until)
	check(not Boost.active(s,m) and RT.effective_stat(w,a,"DEFENSE")==float(w.individual.stats(a).DEFENSE),"expires without permanent stat change")
func test_fusion()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]
	var unit=w.individual.unit(a); unit.learn_move("HARDEN"); unit.learn_move("THUNDERSHOCK"); a.merge(unit.state,true)
	var recipe={"base":"HARDEN","carrier":"self_boost","mix":{"NORMAL":60,"ELECTRIC":40}}
	check(P.configure(w,a,recipe),"known elemental reinforcement")
	var s:=start(w,a,actors[1])
	check(not s.is_empty(),"real mixed boost spar")
	if s.is_empty(): return
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.move=="HARDEN" and e.data.effect=="defense"): break
	var m:Dictionary=s.rt.motors[a.uid]
	check(Boost.stage(s,m,"DEFENSE")==0.6 and Boost.stage(s,m,"SPEED")==0.4,"same single stage allocated across real channels")
	check(is_equal_approx(RT.speed_boost(s,m),1.2) and RT.effective_stat(w,a,"DEFENSE")==floorf(float(w.individual.stats(a).DEFENSE)*1.3),"mixed energy alters actual movement and damage factors")
	check(clone(w)!=null,"mixed boost actual save")
func run()->void:
	test_body(); test_boost(); test_fusion()
	print("BODY050_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
