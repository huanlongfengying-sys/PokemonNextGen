extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); v.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","vm":[{"op":"track","rate":10}],"mix":{"NORMAL":100},"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}],"delivery":{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":5},{"op":"relaunch","turn":180,"return":true,"vm":[{"op":"wait","ticks":5},{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"shape","form":"net"},{"op":"track","rate":10}]},{"op":"attach","interval":5}]},"multi":true}
	check(P.configure(w,a,recipe) and P.same_recipe(P.compile(P.graph_for(recipe)),recipe),"canonical return with reactive continuation")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual opposing hold")
	var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var terminal:Dictionary={}; var attempted:=false; var clear:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.attack.get("branch_rows",[]).size()==2:
			var seed:=P.Delivery.resume_for(w,m,0)
			if seed.has("trace"):
				var pos:Vector2=P.Delivery.resume_state(seed,recipe.carrier,int(m.age)).point
				
				if RT.Carrier.fraction(b,pos,pos,Motor.point(b),recipe.carrier)<0:
					clear=true
					if not attempted:
						attempted=true; copy=clone(w); check(copy!=null,"live resumed homing trace restores")
						var forged:=w.snapshot(); forged.duels[s.id].rt.motors[a.uid].attack.resume_traces["0"].trace.uid=a.uid
						check(not Model.new().restore(forged),"forged pending target lock rejected")
						forged=w.snapshot(); forged.duels[s.id].rt.motors[a.uid].attack.resume_traces["0"].trace.targets.pop_back()
						check(not Model.new().restore(forged),"truncated pending trace rejected")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(clear,"actual prior host clearance")
	check(not terminal.is_empty(),"terminal receipt")
	var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
	print("RETURN_PARTS ",parts)
	check(parts.size()==4 and parts.all(func(e):return e.data.target==b.uid),"same target four actual effects with departure")
	if parts.size()==4:
		var c:Dictionary=parts[2].data.rt.carrier
		check(c.resume.trace.uid==b.uid and c.resume.trace.targets.size()==c.age-c.resume.age and c.age-c.resume.age>5 and c.shape=="net" and c.initial_shape=="line","second flight tracks actual host and changes carrier shape")
		check(parts[3].data.rt.carrier.attachment.serial==parts[2].data.serial,"reattachment anchors latest hit")
		var sum:=0
		for e in parts: sum+=int(e.data.rt.payload_budget.share)
		check(sum==100 and releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1,"single payment, full allocated budget")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact mid-return replay")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.get("rt",{}).get("carrier",{}).has("resume"):
				e.data.rt.carrier.resume.trace.targets[-1][0]+=32; break
		check(not Model.new().restore(bad),"forged actual target rejected")
	no_clearance()
	print("SKILL128_RETURN_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)

func no_clearance()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); v.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}],"delivery":{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":5},{"op":"relaunch","turn":0,"return":true}]},"multi":true}
	check(P.configure(w,a,recipe),"no clearance negative recipe")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"no clearance opponent")
	var s:=start(w,a,b); check(not s.is_empty(),"no clearance actual spar")
	if s.is_empty(): return
	var terminal:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty() and terminal.rt.branch_rows.size()==2,"overlapping departure never grants free recontact")
	check(clone(w)!=null,"negative terminal restores")
