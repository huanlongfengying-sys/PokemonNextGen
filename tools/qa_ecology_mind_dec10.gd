extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var unit=w.individual.unit(a);unit.learn_move("SHADOWBALL");a.merge(unit.state,true)
	var p:=P.compile({"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"perception","technique":"CAPABILITY_MIND_LINK","share":100}]})
	check(not p.is_empty() and P.compile(P.graph_for(p))==p,"canonical general mind effect")
	check(P.configure(w,a,p),"legal paid sensory program")
	var s:=start(w,a,b)
	check(not s.is_empty(),"native duel")
	if s.is_empty():quit(1);return
	var rows:Array=[]
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		rows=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_perception"))
		if not rows.is_empty():break
	check(not rows.is_empty(),"actual paid mind contact")
	if rows.is_empty():quit(1);return
	var d:Dictionary=rows[0].data
	check(d.rt.payload_perception.mind==100 and Stamina.valid_cost(d,p.base),"bounded native energy receipt")
	check(is_same(RT.Cognition.mind(w,a),b) and is_same(RT.Cognition.mind(w,b),a),"reciprocal cognitive owner; no new mind or actor")
	check(is_same(RT.Cognition.mind(w,a).memories,b.memories) and is_same(RT.Cognition.mind(w,b).memories,a.memories),"existing memory dictionaries, no cloned memory")
	check(a.uid!=b.uid and a.hp>0 and b.hp>0 and not b.moves.any(func(m):return m.id=="SHADOWBALL"),"body identity and skill permissions stay physical")
	var copy:=clone(w)
	check(copy!=null,"active cognitive owner restores")
	if copy!=null:
		check(is_same(RT.Cognition.mind(copy,copy.animals[a.uid]),copy.animals[b.uid]),"restored mind owner")
		for i in range(12):w.advance_realtime(Motor.DT);copy.advance_realtime(Motor.DT)
		check(norm(w.snapshot())==norm(copy.snapshot()),"actual mental link deterministic continuation")
	var bad:=w.snapshot()
	if bad.duels.has(s.id):
		bad.duels[s.id].rt.motors[b.uid].perception.mind=99
		var invalid:=Model.new();invalid.spatial_motion_enabled=true;invalid.realtime_combat_enabled=true;invalid.continuous_ground_enabled=true
		check(not invalid.restore(bad),"forged mind link rejected")
	if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
	check(is_same(RT.Cognition.mind(w,a),a) and is_same(RT.Cognition.mind(w,b),b),"native minds return without duplicated state")
	check(clone(w)!=null,"completed history restores")
	print("MIND_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
