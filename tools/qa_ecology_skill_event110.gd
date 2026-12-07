extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); p.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"wait","ticks":6},{"op":"anchor"}],"payload":[{"kind":"damage","share":60,"when":{"op":"lte","metric":"age","value":10}},{"kind":"bind","share":40,"technique":"STRINGSHOT","when":{"op":"all","items":[{"op":"gte","metric":"age","value":15},{"op":"lte","metric":"age","value":20}]}}],"delivery":{"mode":"pulse","start":7,"interval":10,"count":3},"multi":true}
	check(P.compile(P.graph_for(recipe))==P.compile(recipe) and P.configure(w,a,recipe),"event-driven payload graph and known techniques")
	var invalid:=recipe.duplicate(true); invalid.payload[0].when={"op":"eq","metric":"free_energy","value":1}
	check(P.compile(invalid).is_empty(),"invalid event metric rejected")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual waiting opponent")
	var s:=start(w,a,b); check(not s.is_empty(),"real field spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var terminal:Dictionary={}
	for i in range(900):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()==1:
			attempted=true; copy=clone(w); check(copy!=null,"event-selected field restores between pulses")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty(),"one terminal cast")
	if not terminal.is_empty():
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		print("EVENT_PAYLOAD ",terminal," PARTS ",parts)
		check(parts.size()==3,"all three scheduled physical contacts")
		if parts.size()==3:
			var x:Dictionary=parts[0].data; var y:Dictionary=parts[1].data; var z:Dictionary=parts[2].data
			check(x.damage>0 and x.rt.payload_budget.rows.size()==1 and x.rt.payload_budget.rows[0].kind=="damage" and not x.rt.has("payload_bind"),"early event selects damage only")
			check(y.damage==0 and y.rt.payload_bind.duration>0 and y.rt.payload_budget.rows.size()==1 and y.rt.payload_budget.rows[0].kind=="bind","later event selects actual binding only")
			check(z.damage==0 and z.effect=="immune" and z.rt.payload_budget.rows.is_empty(),"unmatched event dissipates its allocation")
			var sum:=0
			for e in parts: sum+=int(e.data.rt.payload_budget.share)
			check(sum==100 and releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1,"one debit and no refund or duplicate energy")
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("branch_partial",false) and e.data.rt.carrier.age==27:
					e.data.rt.payload_budget.rows=[recipe.payload[0]]; break
			check(not Model.new().restore(bad),"forged conditional effect refused")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"event selection exact deterministic restore")
	print("SKILL110_EVENT_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
