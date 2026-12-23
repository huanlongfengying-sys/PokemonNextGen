extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var simple:bool="--simple" in OS.get_cmdline_user_args()
	var w:=fixture(); var duo:=pair(w,0.0,0.0); var a:Dictionary=duo[0]; var b:Dictionary=duo[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(2,0),0.0); duo.append(c)
	var recipe:Dictionary={"carrier":"compound","mix":{"BUG":100},"split":[{"carrier":"net","angle":0,"share":80,"vm":[{"op":"wait","ticks":17},{"op":"shape","form":"cloud"},{"op":"anchor"}],"delivery":{"mode":"pulse","start":18,"interval":8,"count":2,"targets":2}},{"carrier":"part_contact","part":"mouth","angle":180,"share":20,"vm":[{"op":"contact_off"}]}]}
	if simple:recipe={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"wait","ticks":16},{"op":"shape","form":"net"},{"op":"anchor"}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":17,"interval":8,"count":2,"targets":2},"multi":true}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	var ids:Array=[]
	for p in duo:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT") if simple else u.learn_move("POISONPOWDER",0); p.merge(u.state,true)
		ids.append(p.uid)
		for x in duo:
			if p.uid!=x.uid: p.relationships[x.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"learned stationary spread")
	if simple:check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe),"spread recipe graph")
	else:check(P.same_recipe(P.invention_graph(recipe),P.compile(recipe)),"spread recipe graph")
	var invalid:=recipe.duplicate(true)
	if simple:invalid.vm.append({"op":"resume"})
	else:invalid.split[0].vm.append({"op":"resume"})
	check(P.compile(invalid).is_empty(),"moving area spread rejected")
	check(Combat.start_group(w,ids),"real group")
	var id:=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	for p in duo:
		var target:Dictionary=w.animals[s.rt.motors[p.uid].opponent]
		RT.face(p,Motor.point(target)-Motor.point(p)); check(RT.arm(w,s,p,target),"actual preparation")
	var copy:Model=null; var terminal:Dictionary={}
	for i in range(900):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if copy==null and m.attack.get("branch_rows",[]).size()==2:
			copy=clone(w); check(copy!=null,"save after simultaneous victims")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty(),"actual field terminal")
	if not terminal.is_empty():
		print("SPREAD ",terminal," RELEASES ",releases(w)," PARTS ",results(w))
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		check(parts.size()==4,"four actual contacts")
		if parts.size()==4:
			check(parts[0].data.rt.tick==parts[1].data.rt.tick and parts[2].data.rt.tick==parts[3].data.rt.tick and parts[2].data.rt.tick-parts[0].data.rt.tick==8,"two simultaneous victims per pulse")
			check(parts[0].data.target!=parts[1].data.target and parts[2].data.target!=parts[3].data.target,"unique victims at each pulse")
			var sum:=0
			for e in parts: sum+=int(e.data.rt.payload_budget.share)
			check(sum==(100 if simple else 80) and parts.all(func(e):return e.data.damage>0) and releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1,"single conserved budget across four impacts")
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("branch_partial",false) and e.data.rt.carrier.pulse_rank==1: e.data.rt.carrier.pulse_rank=0; break
			check(not Model.new().restore(bad),"forged duplicate pulse rank rejected")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"spread exact replay")
	print("SKILL105_SPREAD_QA " if simple else "SCOPE234_NEXT_SPREAD ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
