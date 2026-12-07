extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(2,0),0.0); actors.append(c)
	var ids:Array=[]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"sequence","steps":[{"op":"contact"},{"op":"pierce"},{"op":"attach","interval":8},{"op":"attach","interval":5}]},"multi":true}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in actors:
		ids.append(p.uid)
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); p.merge(u.state,true)
		for x in actors:
			if p.uid!=x.uid: p.relationships[x.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"known sequence/hold")
	check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe),"sequence graph roundtrip")
	var invalid:=recipe.duplicate(true); invalid.delivery.steps[3]={"op":"pierce"}
	check(P.compile(invalid).is_empty(),"unphysical return to original flying trajectory rejected")
	check(Combat.start_group(w,ids),"actual group")
	var id:=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	for p in actors:
		var target:Dictionary=w.animals[s.rt.motors[p.uid].opponent]
		RT.face(p,Motor.point(target)-Motor.point(p)); check(RT.arm(w,s,p,target),"actual preparation")
	var copy:Model=null; var terminal:Dictionary={}; var attempted:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()==2:
			attempted=true; copy=clone(w); check(copy!=null,"transition save")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty(),"actual terminal")
	if not terminal.is_empty():
		var rows:Array=terminal.rt.branch_rows
		print("SEQUENCE ",terminal)
		check(rows.size()==4 and rows[0].target==b.uid and rows[1].target==c.uid and rows[2].target==c.uid and rows[3].target==c.uid,"one carrier changes from pierce to attachment")
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		if parts.size()==4:
			check(parts[2].data.rt.carrier.attachment.serial==parts[1].data.serial and parts[3].data.rt.carrier.attachment.serial==parts[1].data.serial,"second victim not first is anchor")
			check(parts[2].data.rt.tick-parts[1].data.rt.tick==8 and parts[3].data.rt.tick-parts[2].data.rt.tick==5,"independent stage intervals")
			var sum:=0
			for e in parts: sum+=int(e.data.rt.payload_budget.share)
			check(sum==100 and rows.all(func(x):return x.amount>0) and releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1,"four real impacts from single conserved budget")
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("carrier",{}).has("attachment"): e.data.rt.carrier.attachment.serial=parts[0].data.serial; break
			check(not Model.new().restore(bad),"forged previous victim anchor rejected")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"sequence exact replay")
	print("SKILL100_SEQUENCE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
