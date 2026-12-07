extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0)
	var recipe={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"split":[{"angle":-10,"share":40},{"angle":0,"share":60}],"delay":12}
	check(P.compile(P.graph_for(recipe))==recipe,"bounded split and wait graph roundtrip")
	var bad:=recipe.duplicate(true); bad.split[0].share=80
	check(P.compile(bad).is_empty(),"child energy sum must equal original budget")
	bad=recipe.duplicate(true); bad.delay=21
	check(P.compile(bad).is_empty(),"delay bounded")
	for a in actors:
		var unit=w.individual.unit(a); unit.learn_move("SHADOWBALL"); unit.learn_move("STRINGSHOT"); a.merge(unit.state,true)
		check(P.configure(w,a,recipe),"learned shared recipe")
	var s:=start(w,actors[0],actors[1]); check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var copied:Model=null; var waiting:=false; var fan:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copied!=null: copied.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		for m in s.rt.motors.values():
			if m.phase!="dash" or not m.attack.has("program"): continue
			if m.age<12:
				waiting=waiting or C.visual_points(m).is_empty()
				if copied==null: copied=clone(w)
			if C.visual_points(m).size()==2 and C.visual_points(m)[0].distance_to(C.visual_points(m)[1])>0.1: fan=true
		if results(w).any(func(e):return e.data.has("program") and e.data.damage>0): break
	check(waiting and fan,"paid delay then actual separate branches")
	var actual:=results(w).filter(func(e):return e.data.has("program") and e.data.damage>0)
	check(not actual.is_empty(),"actual split contact")
	if not actual.is_empty():
		var d:Dictionary=actual[0].data
		check(d.rt.carrier.share in [40,60] and C.branch_matches(d.rt.carrier,recipe) and Stamina.valid_cost(d,"SHADOWBALL"),"first winning branch has original budget fraction and one payment")
		check(copied!=null and norm(copied.snapshot())==norm(w.snapshot()),"split save and replay deterministic")
		check(clone(w)!=null,"impact proof restores")
		if copied!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.data.get("program",{}).has("split") and e.data.damage>0:
					e.data.rt.carrier.share=100; break
			check(not copied.restore(forged),"forged child share refused")
	print("SPLIT045_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)