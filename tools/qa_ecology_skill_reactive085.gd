extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const V=preload("res://runtime/ecology/ecology_skill_vm.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); v.merge(u.state,true)
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"split":[{"angle":-45,"share":40,"vm":[{"op":"track","rate":8},{"op":"near","distance":24},{"op":"shape","form":"net"}]},{"angle":45,"share":60,"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}]}
	check(P.compile(P.graph_for(p))==p and P.configure(w,a,p),"reactive branch compiled and admitted")
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,b,hold),"opponent controlled paid stationary carrier")
	var s:=start(w,a,b); check(not s.is_empty(),"actual accepted spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var observed:=false; var shape_change:=false
	for i in range(1100):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).has("split") and int(m.age)>2 and m.attack.has("vm_traces"):
			var h:=C.visual_headings(m)
			if h.size()==2 and h[0].distance_to(Motor.unpack(m.heading).rotated(deg_to_rad(-45)))>0.1: observed=true
			if "net" in C.visual_shapes(m): shape_change=true
			if not attempted:
				attempted=true; copy=clone(w)
				if copy==null: dump(w,"mid")
		if results(w).any(func(e):return e.uid==a.uid and e.data.damage>0 and e.data.get("program",{}).has("split")): break
	var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.damage>0 and e.data.get("program",{}).has("split"))
	check(observed,"actual homing changes flight heading")
	check(not rows.is_empty(),"actual reactive contact hits canonical HP")
	if not rows.is_empty():
		var d:Dictionary=rows[0].data
		check(d.rt.carrier.shape=="net" and d.rt.carrier.has("trace") and C.branch_matches(d.rt.carrier,p),"proximity-triggered shape and paid trace")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"mid-homing save deterministic")
		var restored:=clone(w); check(restored!=null,"terminal trace reloads")
		if restored==null: dump(w,"end")
		else:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.damage>0 and e.data.rt.carrier.has("trace"):
					e.data.rt.carrier.trace.targets[-1][0]+=100; break
			check(not restored.restore(forged),"forged terminal target refused")
	print("REACTIVE085_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func dump(w:Model,tag:String)->void:
	var f:=FileAccess.open("res://.motion-unification/skill085/"+tag+".json",FileAccess.WRITE); f.store_string(JSON.stringify(w.snapshot())); f.close()
