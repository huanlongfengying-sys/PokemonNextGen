extends "res://tools/qa_ecology_feedback_evolution.gd"
func run()->void:
	var discovered:=false
	for seed in range(190,250):
		var w:=fixture(); w.rng.seed=seed; var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
		var u=w.individual.unit(a); u.learn_move("SHADOWBALL",0); u.learn_move("STRINGSHOT"); u.learn_move("WATERGUN"); u.learn_move("THUNDERSHOCK",1); a.merge(u.state,true)
		u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
		for actor in ab: actor.age=3000; actor.contest.smart=255; actor.entertainment=25.0; actor.activity_saturation.exercise=0.0
		var net:=P.native_recipe(w,"STRINGSHOT")
		if not P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":net}]}): continue
		var first:=P.next_candidate(w,a)
		if first.is_empty() or not P.GoalSearch.simple(P,first) or not first.has("vm"): continue
		var scene:Dictionary={"origin":Motor.point(a),"at":Motor.point(b),"target":b,"sample":P.Operations.live_sample(w,a,b,P.Operations.LIVE_METRICS.keys())}
		if P.GoalSearch.evaluate(w,a,P,first,scene).reaches: continue
		print("AUTONOMOUS_INITIAL seed=",seed," ",first)
		w.minute=480; Combat.tick(w)
		var id:String=w.duel_of(a.uid)
		if id=="" or not a.has("skill_research") or not P.same_recipe(first,a.skill_research.recipe): continue
		for round in range(6):
			if round>0:
				rest_ready(w,a,b); Combat.tick(w); id=w.duel_of(a.uid)
			if id=="": break
			for frame in range(1600):
				if not w.duels.has(id) or a.skill_research.trials>=12 or a.skill_research.hits>0: break
				w.advance_realtime(Motor.DT)
			if w.duels.has(id): Combat.finish(w,id,"interrupted")
			if a.skill_research.trials>=12 or a.skill_research.hits>0: break
		if a.skill_research.trials<12 or a.skill_research.hits>0: continue
		rest_ready(w,a,b)
		var goal:=P.GoalSearch.propose(w,a,P,P.records(a))
		if goal.is_empty(): continue
		print("AUTONOMOUS_GOAL ",goal)
		Combat.tick(w); id=w.duel_of(a.uid)
		if id=="" or not P.same_recipe(goal.recipe,a.skill_research.recipe): continue
		for frame in range(1600):
			if not w.duels.has(id) or a.skill_research.trials>0: break
			w.advance_realtime(Motor.DT)
		if a.skill_research.hits<=0: continue
		check(P.records(a)[P.recipe_key(first)].trials>=12 and P.records(a)[P.recipe_key(first)].hits==0,"automatically generated initial skill has genuine failed history")
		check(releases(w).any(func(e):return e.uid==a.uid and P.same_recipe(e.data.program,goal.recipe) and Stamina.valid_cost(e.data,goal.recipe.base)),"autonomously repaired skill actually paid for execution")
		check(not goal.baseline.reaches and goal.prediction.reaches and clone(w)!=null,"purposeful repair plus original failed record restores")
		print("AUTONOMOUS_SUCCESS seed=",seed," ",a.skill_research)
		discovered=true; break
	check(discovered,"fresh autonomous invention and purposeful repair without manually specifying either recipe")
	print("GOAL_FROM_SCRATCH_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
