extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func recipe()->Dictionary:
	return {"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":60,"BUG":40}}
func run()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0); var a:Dictionary=actors[1]; var b:Dictionary=actors[0]
	var program:=recipe()
	check(P.compile(program)==program,"canonical mixed contact recipe")
	var bad:=recipe(); bad.mix.BUG=45
	check(P.compile(bad).is_empty(),"energy budget cannot exceed 100")
	bad=recipe(); bad.carrier="net"
	check(P.compile(bad).is_empty(),"unimplemented carrier rejected")
	bad=recipe(); bad.mix={"NORMAL":60,"FIRE":40}
	check(not P.configure(w,a,bad),"unlearned fire energy cannot be invented")
	var unit=w.individual.unit(a); unit.learn_move("STRINGSHOT",0); a.merge(unit.state,true)
	check(P.configure(w,a,program),"native learned bug technique authorizes research")
	check(not P.equip(w,a,true),"unpracticed variant cannot be equipped")
	check(is_equal_approx(P.weighted_multiplier(w,a,b,program),0.6*w.Combat.effectiveness(w,a,b,"NORMAL")+0.4*1.5*w.Combat.effectiveness(w,a,b,"BUG")),"weighted type contribution, no double full damage")
	a.iv.SPEED=0; b.iv.SPEED=31
	var s:=start(w,a,b)
	check(not s.is_empty(),"real accepted spar enters existing fixed step executor")
	if s.is_empty(): quit(1); return
	var uid:String=a.uid; var victim:String=b.uid
	var loaded:Model=null
	var paid:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if not paid:
			for e in releases(w):
				if e.uid==uid and e.data.has("program"):
					paid=true
					check(e.data.program==program and Stamina.valid_cost(e.data,"TACKLE"),"actual release freezes recipe and debits existing SP once")
					loaded=clone(w)
					check(loaded!=null and norm(loaded.snapshot())==norm(w.snapshot()),"inflight mixed attack save exact")
					if loaded!=null:
						var forged:=w.snapshot(); forged.duels[s.id].rt.motors[uid].attack.program.mix.BUG=90
						var prior:=norm(loaded.snapshot())
						check(not loaded.restore(forged) and norm(loaded.snapshot())==prior,"forged in-flight recipe rejected transactionally")
					break
		elif loaded!=null:
			loaded.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.uid==uid and e.data.has("program")): break
	check(paid,"research actually released")
	var outcomes:=results(w).filter(func(e):return e.uid==uid and e.data.has("program"))
	check(not outcomes.is_empty(),"real contact executor settles recipe")
	if not outcomes.is_empty():
		var d:Dictionary=outcomes[0].data
		print("DIAG outcome=",d," research=",a.skill_research," all=",results(w))
		check(d.program==program and d.damage>0 and d.rt.reason=="contact" and d.hp_before-d.hp_after==d.damage,"single authoritative damage and mixed program receipt")
		check(a.skill_research.trials==1 and a.skill_research.hits==1 and a.skill_research.last_serial==d.serial,"mastery counts actual paid contact only")
		check(not P.equip(w,a,true),"one hit insufficient for mastery")
		if loaded!=null: check(norm(loaded.snapshot())==norm(w.snapshot()),"deterministic replay from paid mixed release")
		check(clone(w)!=null,"post contact research save valid")
	print("SKILL042_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)