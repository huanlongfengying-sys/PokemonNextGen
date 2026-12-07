extends "res://tools/qa_ecology_skill_autonomous122.gd"
const G=P.GrammarResearch
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL",0); u.learn_move("STRINGSHOT"); u.learn_move("WATERGUN"); u.learn_move("THUNDERSHOCK",1); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	for actor in [a,b]: actor.age=3000; actor.contest.smart=255; actor.entertainment=25.0; actor.activity_saturation.exercise=0.0
	var net:=P.native_recipe(w,"STRINGSHOT")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":net}]}),"real nonlethal training partner")
	var parent:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":40,"WATER":40,"ELECTRIC":20},"materialize":true,"reaction_interval":2,"vm":[{"op":"wait","ticks":2},{"op":"motion","param":"velocity","value":{"metric":"material_conductivity"}},{"op":"track","rate":10}],"payload":[{"kind":"damage","share":100}]}
	check(P.configure(w,a,parent,"grammar") and mastery(w,a,b) and P.equip(w,a,true),"actual successful staged parent earns mastery")
	if not a.get("skill_research",{}).get("equipped",false): quit(1); return
	rest_ready(w,a,b)
	var failed:=parent.duplicate(true); failed.vm=[{"op":"contact_off"},{"op":"anchor"}]
	check(P.configure(w,a,failed,"grammar"),"real alternative experiment configured")
	for i in range(5):
		if a.skill_research.trials>=12: break
		if i>0: rest_ready(w,a,b)
		var s:=start(w,a,b)
		if s.is_empty(): break
		complete(w,s,a)
	print("FAILED_EXPERIMENT ",a.skill_research)
	check(a.skill_research.trials>=12 and a.skill_research.hits==0 and not a.skill_research.equipped,"failed hypothesis recorded by twelve real paid trials, not synthetic failure")
	if a.skill_research.trials<12: quit(1); return
	rest_ready(w,a,b)
	var good:Dictionary=P.Wisdom.lookup(a,parent,b.uid);var bad:Dictionary=P.Wisdom.lookup(a,failed,b.uid)
	print("WISDOM_GOOD ",good," BAD ",bad)
	check(int(good.get("success",0))>=P.MASTERY_HITS and int(bad.get("n",0))>=12 and int(bad.get("success",-1))==0,"both real successes and failed casts retained")
	check(P.Wisdom.utility(a,parent,b.uid)>P.Wisdom.utility(a,failed,b.uid),"earned success is preferred to repeated failure")
	check(P.Wisdom.archive_keys(a,b.uid).has(P.recipe_key(parent)) and not P.Wisdom.archive_keys(a,b.uid).has(P.recipe_key(failed)),"recall shortlist retains proven recipe not failed draft")
	var records:=P.records(a); var cells:=G.archive(w,a,P,records,P.observed_archive(w,a))
	check(not cells.is_empty() and cells.values().all(func(c):return c.solution.hits>0 and not P.same_recipe(c.solution.recipe,failed)),"only successful real records become elite parents")
	check(G.feedback_score(parent,records,P)>G.feedback_score(failed,records,P),"actual failed experiment penalizes its neighborhood")
	var problem:=P.GoalSearch.problem(w,a,P); var purposeful:=P.GoalSearch.propose(w,a,P,records)
	print("GOAL_SEARCH ",purposeful)
	check(problem.get("goal")=="reach_contact" and problem.evidence.size()>=2 and not purposeful.is_empty() and not purposeful.baseline.reaches and purposeful.prediction.reaches,"own paid failures trigger explicit goal, native geometry forward verification")
	var rng:=RandomNumberGenerator.new(); rng.seed=90210
	var child:=G.feedback_candidate(rng,w,a,P,records,cells,24)
	check(not child.is_empty() and not records.has(P.recipe_key(child)) and P.knows(w,a,child) and child.has("reaction_interval"),"IsoLine produces new legal staged candidate from observed elites")
	var before:=norm(w.snapshot()); var chosen:=P.next_candidate(w,a)
	check(not purposeful.is_empty() and P.same_recipe(chosen,purposeful.recipe),"real goal search wins over undirected novelty")
	check(not chosen.is_empty() and chosen.has("reaction_interval") and not records.has(P.recipe_key(chosen)) and norm(chosen)==norm(P.next_candidate(w,a)) and norm(w.snapshot())==before,"autonomous feedback selection pure deterministic and novel")
	check(P.prepare_autonomous(w,a) and P.same_recipe(chosen,a.skill_research.recipe) and a.skill_research.hits==0 and a.skill_research.trials==0,"autonomous selection of successor with no inherited mastery")
	var s:=start(w,a,b); check(not s.is_empty(),"successor enters real native battle")
	if s.is_empty(): quit(1); return
	for i in range(1200):
		if not w.duels.has(s.id) or a.skill_research.trials>0: break
		w.advance_realtime(Motor.DT)
	check(a.skill_research.trials>0 and releases(w).any(func(e):return e.uid==a.uid and P.same_recipe(e.data.program,chosen) and Stamina.valid_cost(e.data,chosen.base)),"successor evaluated by actual paid native execution")
	check(P.records(a)[P.recipe_key(parent)].hits>=P.MASTERY_HITS and P.records(a)[P.recipe_key(failed)].trials>=12 and clone(w)!=null,"success/failure lineage and new actual trial restore")
	print("EVOLUTION_PARENT ",parent," SUCCESSOR ",chosen," TRIAL ",a.skill_research)
	print("FEEDBACK_EVOLUTION_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
func rest_ready(w:Model,a:Dictionary,b:Dictionary)->void:
	rest_fixture(w,a,b)
	for actor in [a,b]: actor.hp=Vitals.maximum(actor); actor.hp_residual=0.0
