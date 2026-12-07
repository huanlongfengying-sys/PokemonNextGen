extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var pair_data:=pair(w,0.5,0.5)
	var a:Dictionary=pair_data[0]; var b:Dictionary=pair_data[1]
	var recipe={"base":"STRINGSHOT","carrier":"net","mix":{"BUG":100}}
	check(P.configure(w,a,recipe),"native silk technique research")
	var s:=start(w,a,b); check(not s.is_empty(),"real spar")
	if s.is_empty(): quit(1); return
	var hp:int=b.hp
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.move=="STRINGSHOT" and e.data.effect=="speed"): break
	var bound:=results(w).filter(func(e):return e.data.move=="STRINGSHOT" and e.data.effect=="speed")
	check(not bound.is_empty(),"actual silk sweep binds target")
	if not bound.is_empty():
		var d:Dictionary=bound[0].data
		check(d.damage==0 and b.hp==hp and Stamina.valid_cost(d,"STRINGSHOT"),"silk spends SP without fake damage")
		check(s.rt.motors[b.uid].net_material=="silk" and RT.slow(s,s.rt.motors[b.uid])<1,"silk changes actual movement")
		check(a.skill_research.hits==1 and clone(w)!=null,"paid control mastery and save")
	print("SILK048_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
