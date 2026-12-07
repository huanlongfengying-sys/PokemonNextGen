extends "res://tools/qa_ecology_feedback_evolution.gd"
func clone(w:Model)->Model:
	var other:=Model.new(); other.spatial_motion_enabled=true; other.realtime_combat_enabled=true; other.continuous_ground_enabled=true
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run()->void:
	var w:=fixture(); w.continuous_ground_enabled=true; var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL",0); u.learn_move("STRINGSHOT"); u.learn_move("WATERGUN"); u.learn_move("THUNDERSHOCK",1); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	for actor in ab: actor.age=3000; actor.contest.smart=255; actor.entertainment=25.0; actor.activity_saturation.exercise=0.0
	var net:=P.native_recipe(w,"STRINGSHOT")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":net}]}),"ordinary learned training partner")
	var p:Dictionary={"carrier":"compound","mix":{"BUG":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":50,"vm":[{"op":"contact_off"}]},{"carrier":"net","angle":0,"share":50,"after":{"lane":0,"inherit":true,"delay":1,"origin":"contact"}}]}
	check(P.configure(w,a,p,"grammar"),"initial compound hypothesis has inaccessible first contact prerequisite")
	for i in range(6):
		if a.skill_research.trials>=12: break
		if i>0: rest_ready(w,a,b)
		var s:=start(w,a,b)
		if s.is_empty(): break
		complete(w,s,a)
	print("FAILED ",a.skill_research)
	check(a.skill_research.trials>=12 and a.skill_research.hits==0,"actual paid failures prevent dependent branch")
	if a.skill_research.trials<12 or a.skill_research.hits>0: quit(1); return
	rest_ready(w,a,b)
	check(Motor.queue_ground(w,b,w.pos(b.cell)+Vector2i.UP,"crawl"),"actual target begins native walk")
	for i in range(6): w.advance_realtime(Motor.DT)
	var g:=P.GoalSearch.problem(w,a,P); var before:=norm(w.snapshot()); var result:=P.GoalSearch.propose(w,a,P,P.records(a))
	check(not g.is_empty() and g.velocity.length()>0.001 and g.velocity.y<0,"observed actual motion rather than future route")
	check(not result.is_empty() and result.baseline.get("hypotheses",[]).size()==4 and result.prediction.get("hypotheses",[]).size()==4,"moving target, stop and turn hypotheses compared")
	if not g.is_empty():
		var track:=P.GoalSearch.predicted_track(w,g,5); check((track.back()-g.at).dot(g.velocity)>0.0,"prediction advances in observed direction")
	print("GOAL ",result)
	check(g.get("goal")=="reach_contact" and not result.is_empty() and not result.baseline.reaches and result.prediction.reaches,"derive unmet effect goal and verify candidate on current sensed geometry")
	check(not result.is_empty() and result.recipe.carrier=="compound" and norm(w.snapshot())==before,"automatically edits actuator dependencies or instructions without state mutation")
	if result.is_empty(): quit(1); return
	check(P.prepare_autonomous(w,a) and P.same_recipe(a.skill_research.recipe,result.recipe) and a.skill_research.trials==0,"native autonomous selection uses moving observation")
	for i in range(200):
		if not b.has("rt_walk"): break
		w.advance_realtime(Motor.DT)
	check(not b.has("rt_walk"),"target completes native route")
	# The isolated experiment resets readiness as in the original paid
	# research fixture; no selected recipe or trial receipt is altered.
	var id:String=w.duel_of(a.uid)
	if id=="":
		var elapsed_minute:int=w.minute
		for actor in [a,b]:
			w.Social.cancel(w,actor); w.Leisure.remove(w,actor,"hit"); w.Courtship.cancel(w,actor); w.Defense.clear(w,actor,"fixture"); w.detach(actor)
		rest_ready(w,a,b)
		w.minute=maxi(w.minute,ceili(float(elapsed_minute)/15.0)*15)
		print("READINESS ",Combat.eligible(w,a)," ",Combat.eligible(w,b)," venue ",Combat.venue(w,a,b)," sessions ",w.duels.keys())
		Combat.tick(w)
		id=w.duel_of(a.uid)
	var s:Dictionary=w.duels.get(id,{})
	check(id!="","autonomously chosen program enters actual practice")
	if id=="": quit(1); return
	var copy:=clone(w); check(copy!=null,"new hypothesis saves before execution")
	for i in range(1600):
		if not w.duels.has(id) or a.skill_research.trials>0: break
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
	var actual:=results(w).filter(func(e):return e.uid==a.uid and P.same_recipe(e.data.get("program",{}),result.recipe) and e.data.damage>0)
	print("ACTUAL ",actual)
	check(not actual.is_empty() and a.skill_research.hits>0 and Stamina.valid_cost(actual[0].data,result.recipe.base),"actual successor compound contact, paid damage and earned experience")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay and history restore")
	print("SCOPE234_DYNAMIC_GOAL ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
