extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	for mode in ["bind","status","guard"]: test_mode(mode)
	print("SKILL123_BODY_EFFECTS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_mode(mode:String)->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var u=w.individual.unit(a); u.learn_move("BITE",0); u.learn_move("STRINGSHOT"); u.learn_move("PROTECT" if mode=="guard" else "POISONPOWDER"); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); b.merge(u.state,true)
	var tech:String={"bind":"STRINGSHOT","status":"POISONPOWDER","guard":"PROTECT"}[mode]
	var recipe:Dictionary={"base":"BITE","carrier":"part_contact","mix":{"NORMAL":100} if mode!="status" else {"POISON":100},"payload":[{"kind":mode,"share":100,"technique":tech}]}
	print("CONFIG ",a.moves," ",P.compile(recipe)," ",P.knows(w,a,recipe)); check(P.configure(w,a,recipe),mode+" known melee effect recipe")
	var other:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"delay":20} if mode=="guard" else {"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	print("OPP ",b.moves," ",P.compile(other)," ",P.knows(w,b,other)); check(P.configure(w,b,other),mode+" opponent")
	var s:=start(w,a,b); check(not s.is_empty(),mode+" actual spar")
	if s.is_empty(): return
	var copy:Model=null; var attempted:=false; var result:Dictionary={}; var incoming:Dictionary={}
	for i in range(1400):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.motors[a.uid].phase=="dash":
			attempted=true; copy=clone(w)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_"+mode))
		if not found.is_empty(): result=found[0].data
		if mode=="guard":
			var r:=w.events.filter(func(e):return e.kind=="skill_guard_intercepted" and e.uid==a.uid)
			if not r.is_empty(): incoming=r[0].data; break
		elif not result.is_empty(): break
	check(not result.is_empty(),mode+" actual body contact")
	if result.is_empty(): print("DIAG ",w.events.slice(-8)); return
	print("BODY_EFFECT_RECEIPT ",mode," ",result)
	check(result.rt.has("body") and Stamina.valid_cost(result,"BITE") and result.rt.payload_budget.share==100,mode+" actual geometry and debit")
	match mode:
		"bind": check(result.rt.payload_bind.duration==120 and s.rt.motors[b.uid].net_until==result.rt.payload_bind.until, "native binding duration")
		"status": check(result.rt.payload_status.applied and b.status=="POISON" and b.status_turns==12,"native poison status")
		"guard": check(not incoming.is_empty() and incoming.before==840 and incoming.energy==840 and incoming.after==0,"funded melee shield intercepts real projectile")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,mode+" exact replay and restore")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_"+mode):
			match mode:
				"bind": e.data.rt.payload_bind.duration+=1
				"status": e.data.rt.payload_status.chance+=1
				"guard": e.data.rt.payload_guard.capacity+=1
			break
	check(not Model.new().restore(bad),mode+" forged effect rejected")
