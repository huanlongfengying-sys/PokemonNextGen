extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	for mode in ["mixed","heal","fortify"]:
		var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
		var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("RECOVER"); u.learn_move("HARDEN",0); a.merge(u.state,true)
		var ub=w.individual.unit(b); ub.learn_move("SHADOWBALL"); b.merge(ub.state,true)
		var rows:Array=[{"kind":"damage","share":50},{"kind":"heal","share":25,"technique":"RECOVER"},{"kind":"fortify","share":25,"technique":"HARDEN"}] if mode=="mixed" else [{"kind":mode,"share":100,"technique":"RECOVER" if mode=="heal" else "HARDEN"}]
		var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":rows}
		check(P.compile(P.graph_for(p))==p and P.configure(w,a,p),mode+" legal learned recipe")
		var bad:=p.duplicate(true); bad.mix={"BUG":100}
		check(not P.knows(w,a,bad),mode+" required energy type")
		check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),mode+" stationary opponent")
		var s:=start(w,a,b); check(not s.is_empty(),mode+" actual spar")
		if s.is_empty(): continue
		a.hp=ceili(float(Vitals.maximum(a))*0.60); a.hp_residual=0.0
		var before:float=float(a.hp); var hunger:float=a.hunger; var thirst:float=a.thirst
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
		print("SUPPORT_RECEIPT ",mode," ",result)
		check(result.effect==("damage" if mode=="mixed" else "heal" if mode=="heal" else "defense"),mode+" canonical effect")
		check(Stamina.valid_cost(result,"SHADOWBALL") and a.skill_research.hits==1,mode+" paid real mastery evidence")
		if mode!="fortify":
			var scale:=2500 if mode=="mixed" else 10000
			var expected:=minf(float(Vitals.maximum(a)),before+float(Vitals.maximum(a))*0.5*scale/10000.0)
			check(result.rt.has("payload_heal") and absf(float(a.hp)+float(a.hp_residual)-expected)<0.000003 and absf(float(a.hunger)-hunger-6.0*scale/10000.0)<0.000003 and absf(float(a.thirst)-thirst-4.0*scale/10000.0)<0.000003,mode+" exact HP and nutritional debit")
		if mode!="heal":
			var expected:=25 if mode=="mixed" else 100
			check(result.rt.has("payload_fortify") and s.rt.motors[a.uid].body_boost.stages.DEFENSE==expected and RT.Boost.stage(s,s.rt.motors[a.uid],"DEFENSE")==float(expected)/100.0,mode+" actual defense stat owner")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),mode+" deterministic continuation")
		var restored:=clone(w); check(restored!=null,mode+" terminal restore")
		if restored==null:
			var snap:=JSON.parse_string(JSON.stringify(w.snapshot())) as Dictionary
			print("DIAG ","combat=",Combat.valid_receipts(w,snap.events,snap.animals,snap.totals,int(snap.minute))," boost=",RT.Boost.valid_active(snap.duels,snap.events)," research=",P.valid_research_receipts(snap.animals,snap.events)," proof=",RT.valid_proof(w,result,a,b,result.damage>0)," payload=",P.Payload.valid(w,result,w.individual.species(b).types,result.damage>0))
		if restored!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_budget"):
					if mode=="fortify": e.data.rt.payload_fortify.stages.DEFENSE+=100
					else: e.data.rt.payload_heal.after+=1
					break
			check(not restored.restore(forged),mode+" forged healing or boost refused")
	print("SKILL087_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
