extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); v.merge(u.state,true)
	var rows:Array=[]
	for j in range(3):
		var sign1:int=-1 if j<2 else 1
		var sign2:int=-1 if j==0 else 1
		rows.append({"angle":[-45,0,45][j],"share":[30,30,40][j],"vm":[{"op":"wait","ticks":1},{"op":"turn","degrees":sign1*45},{"op":"velocity","percent":25},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign1*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign1*45},{"op":"wait","ticks":2},{"op":"turn","degrees":sign2*45},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign2*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign2*45},{"op":"velocity","percent":100}]})
	var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"coalesce":true,"split":rows,"multi":true,"payload":[{"kind":"damage","share":100}]}
	check(not P.compile(p).is_empty() and P.same_recipe(P.compile(P.graph_for(p)),p) and P.configure(w,a,p),"dynamic graph canonical, no declared phases")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opponent actual hold")
	var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var observed:Array=[]; var terminal:Dictionary={}; var max_groups:=0; var groups_by_age:Dictionary={}
	for i in range(1400):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).get("coalesce",false) and int(m.age)>0:
			var groups:=D.current_groups(w)
			var n:=groups.size()
			groups_by_age[int(m.age)]=groups.map(func(g):return D.keys(g))
			max_groups=maxi(max_groups,n)
			if observed.is_empty() or observed.back()!=n: observed.append(n)
			if copy==null and n==2: copy=clone(w); check(copy!=null,"actual mid-split reload")
		var rs:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not rs.is_empty(): terminal=rs[0].data; break
	print("OBSERVED ",observed," BYAGE ",groups_by_age)
	check(observed.size()>=5 and observed.slice(0,5)==[1,2,1,2,1],"actual automatic repeated split and merge")
	var events:=w.events.filter(func(e):return e.kind in ["skill_carrier_coalesced","skill_carrier_separated"])
	print("EVENTS ",events.map(func(e):return [e.kind,e.data.sources.map(func(x):return x.key),e.data.units]))
	check(events.any(func(e):return e.kind=="skill_carrier_coalesced" and e.data.units==1200) and events.any(func(e):return e.kind=="skill_carrier_separated"),"actual transition records preserve paid source energy")
	check(not terminal.is_empty(),"one paid terminal")
	if not terminal.is_empty():
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		var sum:=0
		for e in parts: sum+=int(e.data.rt.payload_budget.share)
		check(parts.size()==3 and sum==100 and Stamina.valid_cost(terminal,p.base),"three native component receipts, exactly 100 percent")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact native replay and history restore")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_carrier_coalesced": e.data.units+=1; break
		check(not Model.new().restore(bad),"forged energy refused")
	print("FRAMEWORK142_DYNAMIC_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
