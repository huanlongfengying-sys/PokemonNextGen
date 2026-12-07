extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const D=preload("res://runtime/ecology/ecology_skill_delivery.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); v.merge(u.state,true)
	var rows:Array=[]
	for sign in [-1,1]:
		rows.append({"angle":sign*45,"share":50,"vm":[{"op":"velocity","percent":25},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign*45},{"op":"velocity","percent":100}]})
	var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"fork_after":1,"merge_after":9,"split":rows,"multi":true,"payload":[{"kind":"damage","share":100}]}
	var compiled:=P.compile(p)
	print("MERGE_COMPILE ",compiled)
	check(not compiled.is_empty() and P.same_recipe(P.compile(P.graph_for(p)),p) and P.configure(w,a,p),"convergent recipe canonical")
	var bad:=p.duplicate(true); bad.split[1].vm[1].ticks=3
	check(P.compile(bad).is_empty(),"nonconvergent paths rejected")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opponent hold")
	var s:=start(w,a,b)
	check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var before:Model=null; var after:Model=null; var terminal:Dictionary={}; var forked:=false; var joined:=false
	for i in range(1600):
		w.advance_realtime(Motor.DT)
		if before!=null: before.advance_realtime(Motor.DT)
		if after!=null: after.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).has("merge_after"):
			var pts:=C.visual_points(m)
			if int(m.age)>1 and int(m.age)<9 and pts.size()==2 and pts[0].distance_to(pts[1])>0.1:
				forked=true
				if before==null: before=clone(w); check(before!=null,"prejoin restore")
			if m.attack.get("merged",false) and pts.size()==1:
				joined=true
				if after==null: after=clone(w); check(after!=null,"postjoin restore")
		var rs:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not rs.is_empty(): terminal=rs[0].data; break
	check(forked and joined,"real two carriers converge to one")
	var merges:=w.events.filter(func(e):return e.uid==a.uid and e.kind=="skill_merged")
	check(merges.size()==1,"one measured merge event")
	check(not terminal.is_empty(),"terminal result")
	if not terminal.is_empty():
		print("MERGE_RESULT ",terminal)
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		check(parts.size()==1 and parts[0].data.rt.payload_budget.share==100 and parts[0].data.effect=="damage","one postjoin hit with conserved 100 percent")
		check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1 and Stamina.valid_cost(terminal,p.base),"one paid cast")
		check(before!=null and after!=null and norm(before.snapshot())==norm(w.snapshot()) and norm(after.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_merged": e.data.point[0]+=1; break
		check(not Model.new().restore(bad),"forged merge location rejected")
		var at:=w.events.find(merges[0])
		var retained:Array=w.events.slice(at).duplicate(true)
		while retained.size()<500: retained.append({"kind":"qa_boundary_pad","uid":a.uid,"data":{}})
		check(P.Branch.valid_history({},retained),"retained merge after release eviction")
		var forged:=retained.duplicate(true); forged[0].data.point[0]+=1
		check(not P.Branch.valid_history({},forged),"evicted release still rejects forged convergence")
		retained.pop_front(); retained.append({"kind":"qa_boundary_pad","uid":a.uid,"data":{}})
		check(P.Branch.valid_history({},retained),"retained hit after merge eviction")
	print("SKILL120_MERGE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
