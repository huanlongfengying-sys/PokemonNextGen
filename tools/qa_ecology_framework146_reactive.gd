extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func run()->void:
	var w:=fixture(); var ab:=pair(w,0.0,0.0); var a:Dictionary=ab[0]; var b:Dictionary=ab[1]
	for v in ab:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); u.learn_move("STRINGSHOT"); v.merge(u.state,true)
	var rows:Array=[]
	for j in range(20):
		var sign_now:int=-1 if j<10 else 1
		var vm:Array=[{"op":"near","distance":28},{"op":"velocity","percent":10}]
		for i in range(5):
			vm.append_array([{"op":"turn","degrees":sign_now*45},{"op":"wait","ticks":2},{"op":"turn","degrees":-sign_now*90},{"op":"wait","ticks":2},{"op":"turn","degrees":sign_now*45},{"op":"wait","ticks":1}])
		vm.append_array([{"op":"velocity","percent":100},{"op":"track","rate":10}])
		rows.append({"angle":-95+j*10,"share":5,"vm":vm})
	var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"coalesce":true,"split":rows,"multi":true,"payload":[{"kind":"bind","technique":"STRINGSHOT","share":100}]}
	var compiled:=P.compile(p)
	check(not compiled.is_empty() and compiled.split.size()==20,"20 independently budgeted branches compile")
	check(P.configure(w,a,p),"20 branch reactive recipe actually learned")
	var bad:=p.duplicate(true); bad.split.append({"angle":110,"share":5})
	check(P.compile(bad).is_empty(),"105 percent budget cannot create extra source")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opponent actual hold")
	var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var observed:Array=[]; var copy:Model=null; var terminal:Dictionary={}
	var trace_ok:=false
	for i in range(300):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).get("coalesce",false) and int(m.age)>0:
			var groups:=D.current_groups(w)
			var n:=groups.size()
			if observed.is_empty() or observed.back()!=n: observed.append(n)
			if n==2:
				trace_ok=trace_ok or groups[0][0].trace.get("targets",[]).size()>0
				if copy==null: copy=clone(w); check(copy!=null,"reactive topology midflight restore")
		var rs:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not rs.is_empty(): terminal=rs[0].data; break
	print("OBSERVED ",observed)
	check(observed.size()>=11 and trace_ok,"five measured split/rejoin cycles driven by real target trace")
	check(not terminal.is_empty(),"native terminal")
	var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
	var sum:=0
	for e in parts: sum+=int(e.data.rt.payload_budget.share)
	print("PARTS ",parts.size()," SUM ",sum)
	check(parts.size()==20 and sum==100 and parts.all(func(e):return e.data.rt.has("payload_bind")),"all twenty native bind receipts consume exactly 100 percent")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"reactive topology replay and terminal restore")
	print("FRAMEWORK146_REACTIVE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
