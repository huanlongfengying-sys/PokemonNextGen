extends "res://tools/qa_ecology_skill_autonomous122.gd"
const G=P.GrammarResearch
const O=P.Operations
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	var u=w.individual.unit(a)
	u.learn_move("BUGBITE",0); u.learn_move("SHADOWBALL",1); u.learn_move("HARDEN"); u.learn_move("GUST"); a.merge(u.state,true)
	for v in ab:
		v.age=3000; v.contest.smart=255; v.entertainment=25.0; v.activity_saturation.exercise=0.0
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}),"real nonlethal partner")
	var rng:=RandomNumberGenerator.new(); rng.seed=164
	var learned:Array=[]
	for i in range(200):
		var p:=G.build_any(rng,w,a,P,16,[])
		if p.get("base")!="BUGBITE" or p.has("condition") or p.mix.size()<2 or learned.any(func(x):return P.same_recipe(x,p)): continue
		learned.append(p)
		if learned.size()==8: break
	check(learned.size()>=2,"independent generated physical recipes available")
	if learned.size()<2: quit(1); return
	var mastered:=0
	for p in learned:
		rest_fixture(w,a,b); a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
		if P.configure(w,a,p,"grammar") and mastery(w,a,b) and P.equip(w,a,true):
			mastered+=1
			check(true,"generated recipe genuinely earns mastery and equipment")
		else: print("UNMASTERED_GENERATED_RECIPE ",p," actual record=",a.get("skill_research",{}))
		if mastered==2: break
	check(mastered==2,"two distinct recipes genuinely mastered within bounded attempts")
	check(P.composite_ready(a),"two earned grammar records allow autonomous composition")
	rest_fixture(w,a,b); a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
	Combat.tick(w)
	var id:=w.duel_of(a.uid)
	check(id!="" and a.has("skill_chain") and P.plan_allowed(w,a,a.skill_chain),"ordinary ecological invitation installs generated mixed action plan without manual chain configuration")
	if id=="" or not a.has("skill_chain"): quit(1); return
	var s:Dictionary=w.duels[id]
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if releases(w).any(func(e):return e.uid==a.uid and e.data.has("chain") and Stamina.valid_cost(e.data,e.data.move)): break
	check(releases(w).any(func(e):return e.uid==a.uid and e.data.has("chain") and Stamina.valid_cost(e.data,e.data.move)),"autonomous composite actually launches a paid native operation")
	check(clone(w)!=null,"autonomous generated plan and original mastery history restore")
	check(a.get("skill_chain_autonomous",false),"autonomous origin distinguished from player fixed chain")
	for round in range(4):
		if round>0:
			rest_fixture(w,a,b); a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
			s=start(w,a,b)
			if s.is_empty(): break
		for i in range(1500):
			if not w.duels.has(s.id) or P.chain_exercised(w,a): break
			w.advance_realtime(Motor.DT)
		if w.duels.has(s.id): Combat.finish(w,s.id,"interrupted")
		if P.chain_exercised(w,a): break
	check(P.chain_exercised(w,a),"actual paid compound practice reaches a stopping criterion")
	if P.chain_exercised(w,a):
		var old:=P.records(a)
		rest_fixture(w,a,b); a.hp=Vitals.maximum(a); b.hp=Vitals.maximum(b); a.hp_residual=0.0; b.hp_residual=0.0
		Combat.tick(w)
		check(not a.has("skill_chain") and not old.has(P.recipe_key(a.skill_research.recipe)) and a.skill_research.trials==0,"normal ecology continues to invent after compound practice rather than freezing")
		check(clone(w)!=null,"prior compound receipts survive new hypothesis and restore")
	print("FRAMEWORK164_AUTO_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
