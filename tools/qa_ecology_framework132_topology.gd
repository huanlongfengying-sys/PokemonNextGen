extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
const D=preload("res://runtime/ecology/ecology_skill_delivery.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); v.merge(u.state,true)
	var rows:Array=[]
	for j in range(3):
		var sign1:int=-1 if j<2 else 1
		var sign2:int=-1 if j==0 else 1
		rows.append({"angle":[-45,0,45][j],"share":[30,30,40][j],"vm":[{"op":"wait","ticks":1},{"op":"turn","degrees":sign1*45},{"op":"velocity","percent":25},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign1*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign1*45},{"op":"wait","ticks":2},{"op":"turn","degrees":sign2*45},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign2*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign2*45},{"op":"velocity","percent":100}]})
	var phases:Array=[{"at":0,"groups":[[-45,0,45]]},{"at":1,"groups":[[-45,0],[45]]},{"at":9,"groups":[[-45,0,45]]},{"at":11,"groups":[[-45],[0,45]]},{"at":19,"groups":[[-45,0,45]]}]
	var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"topology":phases,"split":rows,"multi":true,"payload":[{"kind":"damage","share":100}]}
	var compiled:=P.compile(p)
	print("MERGE_COMPILE ",compiled)
	check(not compiled.is_empty() and P.same_recipe(P.compile(P.graph_for(p)),compiled) and P.configure(w,a,p),"convergent recipe canonical")
	var bad:=p.duplicate(true); bad.split[1].vm[3].ticks=3
	check(P.compile(bad).is_empty(),"nonconvergent paths rejected")
	bad=p.duplicate(true); bad.topology[1].groups[0].append(45)
	check(P.compile(bad).is_empty(),"duplicate paid leaf rejected")
	bad=p.duplicate(true); bad.topology[3].groups=[[-45,0],[45]]
	check(P.compile(bad).is_empty(),"wrong physical grouping rejected")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opponent hold")
	var s:=start(w,a,b)
	check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var copies:Array=[]; var terminal:Dictionary={}; var stages:Dictionary={}; var physical:=true
	for i in range(1600):
		w.advance_realtime(Motor.DT)
		for copy in copies: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).has("topology"):
			var pts:=C.visual_points(m)
			var n:int=int(m.attack.get("topology_stage",0))
			if int(m.age)>0:
				physical=physical and pts.size()==[1,2,1,2,1][n]
				if not stages.has(n):
					stages[n]=true
					var copy:=clone(w)
					check(copy!=null,"phase %d actual live restore"%n)
					if copy!=null: copies.append(copy)
		var rs:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not rs.is_empty(): terminal=rs[0].data; break
	check(physical and stages.size()==5,"actual 1->2->1->2->1 carrier path")
	var transitions:=w.events.filter(func(e):return e.uid==a.uid and e.kind=="skill_topology_transition")
	check(transitions.size()==4 and transitions[0].data.groups.map(func(x):return x.share)==[60,40] and transitions[2].data.groups.map(func(x):return x.share)==[30,70],"four measured phase changes, regrouped partial energy")
	check(not terminal.is_empty(),"actual terminal result")
	if not terminal.is_empty():
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		check(parts.size()==1 and parts[0].data.rt.payload_budget.share==100 and parts[0].data.effect=="damage","one actual post-rejoin hit, 100 percent")
		check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1 and Stamina.valid_cost(terminal,p.base),"one paid cast")
		check(copies.size()==5 and copies.all(func(copy):return norm(copy.snapshot())==norm(w.snapshot())) and clone(w)!=null,"exact all-phase replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_topology_transition": e.data.groups[0].point[0]+=1; break
		check(not Model.new().restore(bad),"forged topology location rejected")
		bad=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_topology_transition": e.data.groups[0].share+=5; break
		check(not Model.new().restore(bad),"forged topology share rejected")
	print("FRAMEWORK132_TOPOLOGY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
