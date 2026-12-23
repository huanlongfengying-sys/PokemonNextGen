extends "res://tools/qa_ecology_feedback_evolution.gd"
func run()->void:
	var compound:bool="--compound" in OS.get_cmdline_user_args()
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL",0); u.learn_move("STRINGSHOT"); u.learn_move("WATERGUN"); u.learn_move("THUNDERSHOCK",1); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	for actor in ab: actor.age=3000; actor.contest.smart=255; actor.entertainment=25.0; actor.activity_saturation.exercise=0.0
	var net:=P.native_recipe(w,"STRINGSHOT")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":net}]}),"ordinary learned training partner")
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":40,"WATER":40,"ELECTRIC":20},"materialize":true,"reaction_interval":6,"payload":[{"kind":"damage","share":100,"when":{"op":"all","items":[{"op":"gte","metric":"material_conductivity","value":75},{"op":"gte","metric":"target_hp","value":1}]}}]}
	if compound:p={"carrier":"compound","mix":{"BUG":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":50,"vm":[{"op":"contact_off"}]},{"carrier":"net","angle":0,"share":50,"after":{"lane":0,"inherit":true,"delay":1,"origin":"contact"}}]}
	check(P.configure(w,a,p,"grammar"),"initial compound hypothesis has inaccessible first contact prerequisite" if compound else "initial hypothesis has material and live-sensor effect prerequisite")
	for i in range(6):
		if a.skill_research.trials>=12: break
		if i>0: rest_ready(w,a,b)
		var s:=start(w,a,b)
		if s.is_empty(): break
		complete(w,s,a)
	print("FAILED ",a.skill_research)
	check(a.skill_research.trials>=12 and a.skill_research.hits==0,"actual paid failures prevent dependent branch" if compound else "actual early contacts fail material prerequisite")
	if a.skill_research.trials<12 or a.skill_research.hits>0: quit(1); return
	rest_ready(w,a,b)
	var g:=P.GoalSearch.problem(w,a,P); var before:=norm(w.snapshot()); var result:=P.GoalSearch.propose(w,a,P,P.records(a))
	print("GOAL ",result)
	check(g.get("goal")==("reach_contact" if compound else "effective_contact") and not result.is_empty() and not result.baseline.reaches and result.prediction.reaches,"derive unmet effect goal and verify candidate on current sensed geometry")
	check(not result.is_empty() and (result.recipe.carrier=="compound" if compound else P.VM.Flow.operations(result.recipe.get("vm",[])).any(func(row):return row.op=="await")) and norm(w.snapshot())==before,"automatically edits actuator dependencies or instructions without state mutation" if compound else "automatically composes prerequisite, waiting and contact motion without state mutation")
	if result.is_empty(): quit(1); return
	Combat.tick(w)
	var id:String=w.duel_of(a.uid)
	check(id!="" and P.same_recipe(a.skill_research.recipe,result.recipe) and a.skill_research.trials==0,"normal ecology invitation selects goal-derived program without manual configuration")
	if id=="": quit(1); return
	var copy:=clone(w); check(copy!=null,"new hypothesis saves before execution")
	for i in range(1600):
		if not w.duels.has(id) or a.skill_research.trials>0: break
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
	var actual:=results(w).filter(func(e):return e.uid==a.uid and P.same_recipe(e.data.get("program",{}),result.recipe) and e.data.damage>0)
	print("ACTUAL ",actual)
	check(not actual.is_empty() and a.skill_research.hits>0 and Stamina.valid_cost(actual[0].data,result.recipe.base),"actual successor compound contact, paid damage and earned experience" if compound else "actual successor contact after reaction, paid damage and earned experience")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay and history restore")
	print("SCOPE234_GOAL_COMPOUND " if compound else "GOAL_MATERIAL_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
