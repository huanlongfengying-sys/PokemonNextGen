extends "res://tools/qa_ecology_skill_autonomous108.gd"
const G=P.GrammarResearch
const O=P.Operations
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a); u.learn_move("BUGBITE",0); u.learn_move("SHADOWBALL",1); u.learn_move("HARDEN"); u.learn_move("GUST"); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}),"real partner known nonlethal technique")
	var rng:=RandomNumberGenerator.new(); rng.seed=162
	var families:Dictionary={}; var body:Dictionary={}; var unique:Dictionary={}; var delivery:Dictionary={}
	for i in range(200):
		var p:=G.build_any(rng,w,a,P,16,[])
		if p.is_empty(): continue
		check_valid(p,a,w)
		var f:=O.family(P,p)
		families[f]=int(families.get(f,0))+1
		unique[P.recipe_key(p)]=true
		if p.has("delivery"): delivery[p.delivery.mode]=true
		if f=="body" and p.base=="BUGBITE" and p.mix.size()>1 and not p.has("condition") and body.is_empty(): body=p
	print("MIXED_GENERATION ",families," distinct=",unique.size()," delivery=",delivery," body=",body)
	check(delivery.size()==4,"all four existing delivery operators generated from shared registry")
	check(families.has("body") and families.has("carrier") and families.has("self") and unique.size()>70,"grammar produces distinct body, carrier and self operations")
	check(not body.is_empty() and P.configure(w,a,body,"grammar"),"generated mixed-energy physical body technique selected without parent")
	var s:=start(w,a,b)
	check(not s.is_empty(),"actual body research combat")
	if s.is_empty(): quit(1); return
	for i in range(1000):
		if not w.duels.has(s.id) or a.skill_research.trials>0: break
		w.advance_realtime(Motor.DT)
	var rs:=results(w).filter(func(e):return e.uid==a.uid and P.same_recipe(e.data.get("program",{}),body))
	check(not rs.is_empty() and a.skill_research.trials>0 and Stamina.valid_cost(rs[0].data,body.base),"generated body technique real paid terminal receipt")
	check(clone(w)!=null,"generated body experiment reloads")
	# A fresh isolated fixture tests the generated multi-family plan,
	# not a manually filled-in sequence. Existing native techniques
	# need no new mastery; custom leaves still require earned mastery.
	w=fixture(); ab=pair(w,0.0,0.0); a=ab[0]; b=ab[1]
	u=w.individual.unit(a); u.learn_move("BUGBITE",0); u.learn_move("SHADOWBALL",1); u.learn_move("HARDEN"); u.learn_move("GUST"); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("STRINGSHOT",0); b.merge(u.state,true)
	P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]})
	var before:=norm(w.snapshot()); var plan:=G.design_chain(w,a,P,163)
	print("PLAN ",plan)
	check(not plan.is_empty() and P.plan_allowed(w,a,plan) and norm(w.snapshot())==before,"generated mixed plan is deterministic and side effect free")
	check(plan.steps.size()==3 and P.chain_leaves(plan).any(func(p):return O.family(P,p)=="body") and P.chain_leaves(plan).any(func(p):return O.family(P,p)=="carrier") and P.chain_leaves(plan).any(func(p):return O.family(P,p)=="self"),"actual callable catalog supplies all three families")
	check(P.configure_chain(w,a,plan),"generated native plan admitted")
	s=start(w,a,b); check(not s.is_empty(),"generated mixed plan enters realtime combat")
	if s.is_empty(): quit(1); return
	var sense:=O.sense(w,s,a,P)
	print("SENSE ",sense)
	var good:Dictionary={"op":"all","items":[{"op":"gte","metric":"self_hp","value":1},{"op":"lte","metric":"target_distance","value":512},{"op":"not","item":{"op":"eq","metric":"self_bound","value":1}}]}
	check(O.guard_valid(good) and P.chain_guard(w,s,a,good) and not P.chain_guard(w,s,a,{"op":"not","item":good}),"composed sensor gates evaluate actual native state")
	check(not O.guard_valid({"op":"eq","metric":"invented","value":1}),"unknown sensor rejected")
	var copy:Model=null; var actual:Dictionary={}
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif releases(w).any(func(e):return e.uid==a.uid): copy=clone(w)
		for e in results(w):
			if e.uid==a.uid and e.data.has("chain"): actual[O.family(P,e.data.program)]=true
		if actual.size()>=3 or not w.duels.has(s.id): break
	check(copy!=null and norm(w.snapshot())==norm(copy.snapshot()) and clone(w)!=null,"generated mixed chain exact midflight and terminal restore")
	# A paid sequence can span ordinary bouts. The existing terminal
	# cursor is not reset when a session ends. Restore only the fixture
	# readiness after each actual bout, never add a receipt or advance
	# the chain manually.
	for n in range(3):
		if actual.size()>=3: break
		if w.duels.has(s.id): Combat.finish(w,s.id,"interrupted")
		rest_fixture(w,a,b); a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
		s=start(w,a,b)
		if s.is_empty(): break
		for i in range(1200):
			w.advance_realtime(Motor.DT)
			for e in results(w):
				if e.uid==a.uid and e.data.has("chain"): actual[O.family(P,e.data.program)]=true
			if actual.size()>=3 or not w.duels.has(s.id): break
	print("ACTUAL ",actual)
	check(actual.size()>=3 and results(w).filter(func(e):return e.uid==a.uid and e.data.has("chain")).all(func(e):return Stamina.valid_cost(e.data,e.data.move)),"generated program actually executes multiple physical families with native payments")
	check(clone(w)!=null,"mixed chain across actual bouts restores")
	var bad:=w.snapshot()
	bad.animals[a.uid].skill_chain.steps[0].steps[0].when={"op":"eq","metric":"invented","value":1}
	check(not Model.new().restore(bad),"forged sensor plan rejected")
	print("FRAMEWORK163_UNIFIED_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func check_valid(p:Dictionary,a:Dictionary,w:Model)->void:
	if not P.knows(w,a,p) or not P.valid_program(p): check(false,"generator emitted invalid operation")
