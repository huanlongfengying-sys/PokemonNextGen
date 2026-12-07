extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const V=preload("res://runtime/ecology/ecology_skill_vm.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0)
	var code:Array=[{"op":"wait","ticks":1},{"op":"anchor"},{"op":"shape","form":"net"},{"op":"wait","ticks":4},{"op":"resume"},{"op":"velocity","percent":50},{"op":"repeat","count":2,"body":[{"op":"turn","degrees":15},{"op":"wait","ticks":2},{"op":"turn","degrees":-15},{"op":"wait","ticks":2}]},{"op":"velocity","percent":100}]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":code,"delay":5}
	var p:=P.compile(recipe)
	check(not p.is_empty() and p.vm.size()==15,"bounded repeat compiles to executable instructions")
	check(P.compile(P.graph_for(p))==p,"graph roundtrip")
	var bad:=recipe.duplicate(true); bad.vm=[{"op":"repeat","count":999,"body":code}]
	check(P.compile(bad).is_empty(),"oversized loop refused")
	bad=recipe.duplicate(true); bad.vm=[{"op":"velocity","percent":500}]
	check(P.compile(bad).is_empty(),"unpaid acceleration refused")
	var at:=Vector2(50,50)
	var first:=V.sample(p.vm,"ball",at,Vector2.RIGHT,1); var anchor:=V.sample(p.vm,"ball",at,Vector2.RIGHT,4)
	check(anchor.point==first.point and anchor.shape=="net" and anchor.anchored,"real trajectory anchor and shape")
	var curve:=V.sample(p.vm,"ball",at,Vector2.RIGHT,8)
	check(curve.point.y>at.y and curve.point.x>anchor.point.x and not curve.anchored,"resumed movement changes direction")
	for a in actors:
		var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); a.merge(u.state,true)
		var probe:Dictionary=a.duplicate(true); probe.moves=probe.moves.filter(func(slot):return slot.id!="STRINGSHOT" and slot.id!="ELECTROWEB")
		check(not P.knows(w,probe,p),"unlearned net shape refused")
		u=w.individual.unit(a); u.learn_move("STRINGSHOT"); a.merge(u.state,true)
		check(P.configure(w,a,recipe),"learned program admitted")
	var s:=start(w,actors[0],actors[1]); check(not s.is_empty(),"real spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var tried:=false; var seen_net:=false; var hit:Dictionary={}
	for i in range(1600):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		for m in s.rt.motors.values():
			if m.phase!="dash" or not m.attack.get("program",{}).has("vm"): continue
			var age:int=int(m.age)-int(p.delay)
			if age>1:
				seen_net=seen_net or C.current_shape(m.attack,age)=="net"
				if not tried:
					tried=true; copy=clone(w)
					if copy==null: dump(w,"mid")
		var landed:=results(w).filter(func(e):return e.data.get("program",{}).has("vm") and e.data.damage>0)
		if not landed.is_empty(): hit=landed[0].data; break
	check(seen_net,"actual running carrier changes shape")
	check(not hit.is_empty(),"actual VM carrier hits canonical HP")
	if not hit.is_empty():
		check(hit.rt.carrier.shape=="net" and C.branch_matches(hit.rt.carrier,p) and Stamina.valid_cost(hit,"SHADOWBALL"),"paid dynamic contact proof")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"mid-VM replay deterministic")
		var finished:=clone(w); check(finished!=null,"completed dynamic receipt reloads")
		if finished==null: dump(w,"end")
		if copy!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.data.get("program",{}).has("vm") and e.data.damage>0:
					e.data.rt.carrier.vm[1]={"op":"velocity","percent":100}; break
			check(not copy.restore(forged),"forged instruction trace refused")
	print("SKILL084_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)

func dump(w:Model,tag:String)->void:
	var f:=FileAccess.open("res://.motion-unification/skill084/"+tag+".json",FileAccess.WRITE); f.store_string(JSON.stringify(w.snapshot())); f.close()
