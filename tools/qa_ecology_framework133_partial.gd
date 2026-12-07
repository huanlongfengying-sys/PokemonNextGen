extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var pos:=point(w); var a:=add_actor(w,pos,0.0); var b:=add_actor(w,pos+Vector2i(1,1),0.0)
	var c:=add_actor(w,pos+Vector2i(3,0),0.0); var actors:Array=[a,b,c]
	var ids:Array=[]
	for p in actors:
		ids.append(p.uid)
		for q in actors:
			if p.uid!=q.uid: p.relationships[q.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); p.merge(u.state,true)
	var rows:Array=[]
	for sign in [-1,1]:
		rows.append({"angle":sign*45,"share":60 if sign<0 else 40,"vm":[{"op":"wait","ticks":1},{"op":"turn","degrees":sign*45},{"op":"wait","ticks":12},{"op":"turn","degrees":-sign*90},{"op":"wait","ticks":12},{"op":"turn","degrees":sign*45}]})
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}],"split":rows,"topology":[{"at":0,"groups":[[-45,45]]},{"at":1,"groups":[[-45],[45]],"contact":true},{"at":25,"groups":[[-45,45]]}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,a,recipe),"learned group split recipe")
	check(P.configure(w,b,hold) and P.configure(w,c,hold),"two real opposing anchor recipes")
	check(Combat.start_group(w,ids),"legal three actor spar")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	s.rt.motors[a.uid].opponent=c.uid
	for p in actors:
		var target:Dictionary=w.animals[s.rt.motors[p.uid].opponent]
		RT.face(p,Motor.point(target)-Motor.point(p))
		check(RT.arm(w,s,p,target),"actual preparation "+p.uid)
	var copy:Model=null; var attempted:=false; var terminal:Dictionary={}
	for i in range(1100):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()==1:
			attempted=true; copy=clone(w); check(copy!=null,"save between distinct target hits")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty(),"one terminal multi cast")
	if not terminal.is_empty():
		print("PARTIAL_TOPOLOGY ",terminal)
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		check(parts.size()==2,"two physical hits")
		if parts.size()==2:
			check(parts[0].data.target==b.uid and parts[1].data.target==c.uid,"actual distinct targets")
			check(parts[0].data.rt.carrier.topology_mask==2 and parts[0].data.rt.payload_budget.share==40 and parts[1].data.rt.carrier.topology_mask==1 and parts[1].data.rt.payload_budget.share==60,"only surviving token merges, exact 40+60")
		var transitions:=w.events.filter(func(e):return e.kind=="skill_topology_transition" and e.uid==a.uid)
		check(transitions.size()==2 and transitions[1].data.before_mask==2 and transitions[1].data.after_mask==2 and transitions[1].data.groups[0].live_mask==1 and transitions[1].data.groups[0].share==60,"spent branch not resurrected")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact post-consumption merge replay")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_topology_transition" and e.data.stage==2:
				e.data.before_mask=0; e.data.after_mask=0; e.data.groups[0].live_mask=3; e.data.groups[0].share=100; break
		check(not Model.new().restore(bad),"forged resurrection refused")
	print("FRAMEWORK133_PARTIAL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
