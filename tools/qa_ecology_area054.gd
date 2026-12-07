extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var recipe={"base":"EARTHQUAKE","carrier":"area","mix":{"GROUND":100}}
	for actor in actors:
		var u=w.individual.unit(actor); u.learn_move("EARTHQUAKE"); actor.merge(u.state,true)
		check(P.configure(w,actor,recipe),"learned area technique")
	check(P.compile(P.graph_for(recipe))==recipe,"typed wave program")
	var s:=start(w,a,b); check(not s.is_empty(),"real area spar")
	if s.is_empty(): quit(1); return
	var bystander:=add_actor(w,w.pos(a.cell)+Vector2i.DOWN*2,0.5)
	check(not RT.Area.safe(w,s,a,recipe),"uninvolved actual body inside radius blocks practice")
	w.animals.erase(bystander.uid)
	check(RT.Area.safe(w,s,a,recipe),"empty safe arena permits propagation")
	var c:Model=null
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if c!=null: c.advance_realtime(Motor.DT)
		elif releases(w).any(func(e):return e.data.move=="EARTHQUAKE"): c=clone(w)
		if results(w).any(func(e):return e.data.move=="EARTHQUAKE" and e.data.damage>0) or not w.duels.has(s.id): break
	var actual:=results(w).filter(func(e):return e.data.move=="EARTHQUAKE" and e.data.damage>0)
	check(not actual.is_empty(),"finite area wave reaches actual target")
	if not actual.is_empty():
		var d:Dictionary=actual[0].data
		check(Stamina.valid_cost(d,"EARTHQUAKE") and RT.Area.valid_contact(w.animals[d.target],d.move,Motor.unpack(d.rt.source),Motor.unpack(d.rt.target),d.rt.area) and not d.rt.has("recoil"),"paid radius edge geometry, not fake lunge")
		check(c!=null and norm(c.snapshot())==norm(w.snapshot()) and clone(w)!=null,"area deterministic reload")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.move=="EARTHQUAKE" and e.data.damage>0: e.data.rt.area.radius+=50; break
		check(not Model.new().restore(bad),"forged radius rejected")
	print("AREA054_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
