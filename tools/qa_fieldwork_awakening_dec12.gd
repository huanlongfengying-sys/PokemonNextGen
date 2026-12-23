extends "res://tools/qa_ecology_skill_autonomous122.gd"
const Field=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
const G=preload("res://runtime/ecology/ecology_skill_grammar_research.gd")
func run()->void:
	var w:=fixture(); var duo:=pair(w,0.0,0.0); var a:Dictionary=duo[0]; var b:Dictionary=duo[1]
	for v in duo:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); u.learn_move("GUST"); v.merge(u.state,true)
		v.age=3000; v.contest.smart=255; v.entertainment=25.0; v.activity_saturation.exercise=0.0
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}),"real partner known nonlethal technique")
	var initial:=norm(w.snapshot())
	var plan:=P.next_candidate(w,a)
	print("FIRST ",plan)
	check(not plan.is_empty() and plan.has("vm") and P.knows(w,a,plan) and not a.has("skill_research"),"fresh legal program without any parent")
	check(norm(plan)==norm(P.next_candidate(w,a)) and initial==norm(w.snapshot()),"pure deterministic discovery query")
	var rng:=RandomNumberGenerator.new(); rng.seed=177
	var unique:Dictionary={}; var operations:Dictionary={}; var nested:=0; var valid:=0
	var parents:Array=[]
	for i in range(160):
		var p:=G.build(rng,w,a,P,16,parents)
		if p.is_empty() or not P.knows(w,a,p): continue
		valid+=1; unique[P.recipe_key(p)]=true
		for op in P.VM.Flow.operations(p.vm):
			operations[op.op]=true
			if op.op in ["if","while","await"]: nested+=1
		if parents.size()<10: parents.append(p)
	print("GENERATION valid=",valid," unique=",unique.size()," ops=",operations.keys()," nested=",nested)
	check(valid>=100 and unique.size()>=90 and operations.size()>=10 and nested>=20,"many distinct legal generated and recombined programs")
	w.minute=480
	Combat.tick(w)
	var id:String=w.duel_of(a.uid)
	check(id!="" and a.has("skill_research") and P.same_recipe(a.skill_research.recipe,plan) and a.skill_research.hits==0 and a.skill_research.trials==0,"ordinary ecological invitation discovers grammar without manual configuration")
	var s:Dictionary=w.duels.get(id,{})
	for i in range(10):
		if s.is_empty() or s.phase=="realtime": break
		w.advance_realtime(0.8)
	check(not s.is_empty() and s.phase=="realtime","actual ordinary invitation enters native realtime battle")
	if s.is_empty(): quit(1); return
	for i in range(1200):
		if not w.duels.has(s.id) or a.skill_research.trials>0: break
		w.advance_realtime(Motor.DT)
	var cast:=releases(w).filter(func(e):return e.uid==a.uid and P.same_recipe(e.data.program,plan))
	var actual:=results(w).filter(func(e):return e.uid==a.uid and P.same_recipe(e.data.get("program",{}),plan) and not e.data.rt.get("branch_partial",false))
	print("FIRST_TRIAL ",a.skill_research," actual=",actual.size())
	check(not cast.is_empty() and not actual.is_empty() and a.skill_research.trials>=1 and Stamina.valid_cost(cast[0].data,plan.base),"actual paid trial receipt whether success or failure")
	check(clone(w)!=null,"generated skill and trial journal restore")
	var cells:=G.archive(w,a,P,P.records(a),P.observed_archive(w,a))
	check(cells.size()==1 and cells.values()[0].solution.hits==a.skill_research.hits and cells.values()[0].solution.serial==a.skill_research.last_serial,"pyribs niche selected by actual trial and hit journal")
	if w.duels.has(s.id): Combat.finish(w,s.id,"interrupted")
	rest_fixture(w,a,b); a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
	check(mastery(w,a,b) and a.skill_research.origin=="grammar" and P.equip(w,a,true),"first generated program earns three actual successes")
	var f=Field.new()
	var mastered:Array=w.recent_events("skill_mastered").filter(func(e):return e.uid==a.uid)
	check(not mastered.is_empty(),"actual mastery receipt exists")
	if not mastered.is_empty():
		var e:Dictionary=mastered.back()
		check(f.event_live(w,"awakening",a,e,w.pos(a.cell)),"only earned grammar mastery qualifies")
		var seen:=false
		var center:Vector2i=w.pos(a.cell)
		for y in range(-8,9):
			for x in range(-8,9):
				var q:=center+Vector2i(x,y)
				if not w.inside(q) or not w.walkable(q) or w.distance(q,center)<7 or w.distance(q,center)>8:continue
				if f.scan(w,q).any(func(row):return row.kind=="awakening" and row.id==a.uid):seen=true;break
			if seen:break
		check(seen,"actual mastered skill available as local encounter")
		var fake:Dictionary=e.duplicate(true);fake.data.recipe={}
		check(not f.event_live(w,"awakening",a,fake,center),"forged recipe denied")

	check(innovate(w,a,b) and a.skill_research.origin=="grammar" and a.skill_research.trials==0 and a.skill_research.hits==0 and not P.same_recipe(plan,a.skill_research.recipe),"next generation autonomously uses grammar again, zero inherited mastery")
	check(P.records(a).has(P.recipe_key(plan)) and P.records(a)[P.recipe_key(plan)].hits>=P.MASTERY_HITS,"mastered previous program retained")
	var next:Dictionary=a.skill_research.recipe
	var second:=start(w,a,b)
	check(not second.is_empty(),"second generation native spar")
	if not second.is_empty():
		for i in range(1200):
			if not w.duels.has(second.id) or a.skill_research.trials>0: break
			w.advance_realtime(Motor.DT)
		check(a.skill_research.trials>0 and releases(w).any(func(e):return e.uid==a.uid and P.same_recipe(e.data.program,next) and Stamina.valid_cost(e.data,next.base)),"second new generation actual trial")
	check(clone(w)!=null,"two generation provenance restored")
	var forged:=w.snapshot()
	forged.animals[a.uid].skill_research.erase("origin")
	check(not Model.new().restore(forged),"forged research provenance rejected")
	print("FRAMEWORK161_SCHEDULER_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
