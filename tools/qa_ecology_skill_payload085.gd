extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	for mode in ["mixed","poison"]:
		var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
		var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); u.learn_move("POISONPOWDER"); a.merge(u.state,true)
		var ub=w.individual.unit(b); ub.learn_move("SHADOWBALL"); b.merge(ub.state,true)
		var rows:Array=[{"kind":"damage","share":50},{"kind":"bind","share":25,"technique":"STRINGSHOT"},{"kind":"status","share":25,"technique":"POISONPOWDER"}] if mode=="mixed" else [{"kind":"status","share":100,"technique":"POISONPOWDER"}]
		var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"POISON":100},"payload":rows}
		check(P.compile(P.graph_for(recipe))==recipe,mode+" graph roundtrip")
		var bad:=recipe.duplicate(true); bad.payload[0].share=95
		check(P.compile(bad).is_empty(),mode+" inflated effect budget refused")
		var probe:Dictionary=a.duplicate(true); probe.moves=probe.moves.filter(func(x):return x.id!="POISONPOWDER")
		check(not P.knows(w,probe,recipe),mode+" unlearned effect refused")
		check(P.configure(w,a,recipe),mode+" configure")
		check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),mode+" opponent")
		var s:=start(w,a,b); check(not s.is_empty(),mode+" real spar")
		if s.is_empty(): continue
		var copy:Model=null; var attempted:=false; var result:Dictionary={}
		for i in range(1100):
			w.advance_realtime(Motor.DT)
			if copy!=null: copy.advance_realtime(Motor.DT)
			if not w.duels.has(s.id): break
			if not attempted and s.rt.motors[a.uid].phase=="dash":
				attempted=true; copy=clone(w)
			var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_budget"))
			if not found.is_empty(): result=found[0].data; break
		check(not result.is_empty(),mode+" actual carrier contact")
		if result.is_empty(): continue
		print("PAYLOAD_RECEIPT ",mode," ",result)
		if mode=="mixed":
			check(result.damage>0 and result.rt.payload_bind.duration==30 and result.rt.payload_status.chance==25 and s.rt.motors[b.uid].net_until==result.rt.payload_bind.until,"actual damage plus independent binding and status roll")
		else:
			check(result.damage==0 and result.effect=="status" and b.status=="POISON" and b.status_turns==12,"actual independent poison uses native status owner")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),mode+" deterministic replay")
		var restored:=clone(w); check(restored!=null,mode+" completed receipt restore")
		if restored!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_budget"):
					e.data.rt.payload_status.chance=101; break
			check(not restored.restore(forged),mode+" forged effect budget refused")
	print("PAYLOAD085_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
