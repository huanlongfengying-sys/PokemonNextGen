extends "res://tools/qa_ecology_feedback_evolution.gd"
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL",0); u.learn_move("STRINGSHOT"); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	for actor in ab: actor.age=3000; actor.contest.smart=255; actor.entertainment=25.0; actor.activity_saturation.exercise=0.0
	var net:=P.native_recipe(w,"STRINGSHOT")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":net}]}),"real nonlethal partner")
	var paid:=0
	for i in range(1,36):
		if i>1: rest_ready(w,a,b)
		var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"wait","ticks":i}],"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
		if not P.configure(w,a,p,"grammar"): print("CONFIG_FAIL ",i," ",P.compile(p)," moves=",a.moves); break
		var s:=start(w,a,b)
		if s.is_empty(): print("START_FAIL ",i," eligible=",Combat.eligible(w,a),"/",Combat.eligible(w,b)," duel=",w.duels); break
		for frame in range(1200):
			if not w.duels.has(s.id) or a.skill_research.trials>0: break
			w.advance_realtime(Motor.DT)
		if a.skill_research.trials>0 and releases(w).any(func(e):return e.uid==a.uid and e.data.session==s.id and P.same_recipe(e.data.program,p) and Stamina.valid_cost(e.data,p.base)): paid+=1
		if w.duels.has(s.id): Combat.finish(w,s.id,"interrupted")
		if i%5==0: print("PAID_CAPACITY ",i," ",paid)
	var records:=P.records(a)
	print("CAPACITY_TOTAL ",paid," records=",records.size())
	check(paid==35 and records.size()==35 and records.values().all(func(r):return r.trials>0),"35 distinct actual paid experiments survive former lifetime limit")
	check(P.library_room(records) and clone(w)!=null,"tested library persists through old event window and still permits new hypotheses")
	var saved:=norm(w.snapshot()); var p:=P.next_candidate(w,a)
	check(not p.is_empty() and not records.has(P.recipe_key(p)) and norm(w.snapshot())==saved,"research remains possible after 35 paid records")
	var drafts:=0
	for i in range(32):
		var angles:Array=[-40,-35,-30,-25,-20,-15,-10,-5,5,10,15,20,25,30,35,40]
		var raw:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"turn","degrees":angles[i%16]},{"op":"wait","ticks":1+int(i/16)}],"payload":[{"kind":"damage","share":100}]}
		if P.configure(w,a,raw): drafts+=1
	check(drafts==32 and not P.library_room(P.records(a)) and P.records(a).size()==67,"untried draft bound retained without deleting paid history")
	check(not P.configure(w,a,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}],"payload":[{"kind":"damage","share":100}]}),"33rd untested draft rejected")
	check(clone(w)!=null,"tested and draft records restore together")
	print("RESEARCH_CAPACITY_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
