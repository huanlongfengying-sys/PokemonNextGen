extends "res://tools/qa_ecology_staged_reaction.gd"
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.85,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	teach(w,a,"SHADOWBALL")
	var u=w.individual.unit(b); u.learn_move("SHADOWBALL"); b.merge(u.state,true)
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":MIX,"materialize":true,"reaction_interval":2,"split":[{"angle":-5,"share":50},{"angle":5,"share":50}],"multi":true,"payload":[{"kind":"damage","share":100,"when":{"op":"gte","metric":"material_conductivity","value":75}}],"vm":[{"op":"contact_off"},{"op":"anchor"},{"op":"await","when":{"op":"all","items":[{"op":"gte","metric":"material_conductivity","value":75},{"op":"gte","metric":"self_hp","value":70}]},"timeout":8,"then":[{"op":"resume"},{"op":"contact_on"},{"op":"track","rate":10}],"else":[{"op":"contact_off"}]}]}
	check(P.same_recipe(p,P.graph_for(p)) and P.knows(w,a,P.compile(p)),"timed split program legal")
	check(P.configure(w,a,p) and P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual spar owners configured")
	var s:=start(w,a,b); check(not s.is_empty(),"actual timed split spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var hits:Array=[]
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if w.duels.has(s.id) and copy==null and s.rt.motors[a.uid].phase=="dash": copy=clone(w)
		hits=results(w).filter(func(e):return e.uid==a.uid and e.data.damage>0 and e.data.rt.has("carrier") and e.data.rt.has("payload_budget"))
		if hits.size()>=2 or not w.duels.has(s.id): break
	print("TIMED_SPLIT_HITS ",hits)
	check(hits.size()==2,"two actual branch contacts")
	if hits.size()==2:
		check(hits.all(func(e):return e.data.rt.carrier.share==50 and e.data.rt.carrier.age>=5 and Stamina.valid_cost(e.data,"SHADOWBALL")),"each branch reacts and spends original share")
		check(hits[0].data.rt.carrier.branch!=hits[1].data.rt.carrier.branch,"distinct native branches")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"timed split exact replay and restore")
	print("TIMED_SPLIT_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
