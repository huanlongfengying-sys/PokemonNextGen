extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func learn(w:Model,a:Dictionary)->void:
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); a.merge(u.state,true)
func wait_program()->Dictionary:
	return {"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
func run()->void:
	var compound:bool="--compound-pierce" in OS.get_cmdline_user_args()
	if not compound:field_case()
	pierce_case(compound)
	print("SCOPE234_COMPOUND_PIERCE " if compound else "SKILL095_DELIVERY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func field_case()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors: learn(w,p)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"wait","ticks":6},{"op":"anchor"}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":10,"count":3},"multi":true}
	check(P.compile(P.graph_for(recipe))==recipe and P.configure(w,a,recipe),"single-carrier field graph and knowledge")
	var invalid:=recipe.duplicate(true); invalid.delivery.count=99
	check(P.compile(invalid).is_empty(),"unbounded field rejected")
	check(P.configure(w,b,wait_program()),"real opposing wait")
	var s:=start(w,a,b); check(not s.is_empty(),"actual field spar")
	if s.is_empty(): return
	var copy:Model=null; var attempted:=false; var terminal:Dictionary={}
	for i in range(900):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()==1:
			attempted=true; copy=clone(w); check(copy!=null,"field persists between pulses and saves")
			if copy!=null:
				var bad:=w.snapshot(); bad.duels[s.id].rt.motors[a.uid].attack.branch_rows[0].index=3
				check(not copy.restore(bad),"unpaid pulse slot refused")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty(),"field terminal receipt")
	if terminal.is_empty(): return
	var rows:Array=terminal.rt.branch_rows
	var part:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
	print("FIELD ",terminal," parts=",part.size())
	check(rows.size()==3 and part.size()==3 and rows.all(func(x):return x.amount>0),"three actual field pulses")
	if part.size()==3:
		check(part[0].data.rt.carrier.to==part[1].data.rt.carrier.to and part[1].data.rt.carrier.to==part[2].data.rt.carrier.to,"world-anchored field stays in place")
		check(part[1].data.rt.tick-part[0].data.rt.tick==10 and part[2].data.rt.tick-part[1].data.rt.tick==10,"real fixed interval")
		var shares:=0
		for e in part: shares+=int(e.data.rt.payload_budget.share)
		check(shares==100 and releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1,"three pulses share exactly one budget")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("branch_partial",false):
				e.data.rt.carrier.life_slot=2; break
		check(not Model.new().restore(bad),"forged pulse timing rejected")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"field deterministic replay")
func pierce_case(compound:bool=false)->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(2,0),0.0); actors.append(c)
	var ids:Array=[]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pierce","count":2},"multi":true}
	if compound:recipe={"carrier":"compound","mix":{"BUG":100},"split":[{"carrier":"net","angle":0,"share":80,"vm":[{"op":"velocity","percent":100}],"delivery":{"mode":"pierce","count":2}},{"carrier":"part_contact","part":"mouth","angle":180,"share":20,"vm":[{"op":"contact_off"}]}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in actors:
		ids.append(p.uid); learn(w,p)
		for x in actors:
			if p.uid!=x.uid: p.relationships[x.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"pierce/hold learned")
	check(Combat.start_group(w,ids),"three physical group actors")
	var id:=w.duel_of(a.uid)
	if id=="": return
	var s:Dictionary=w.duels[id]
	for p in actors:
		var target:Dictionary=w.animals[s.rt.motors[p.uid].opponent]
		RT.face(p,Motor.point(target)-Motor.point(p)); check(RT.arm(w,s,p,target),"physical preparation")
	var copy:Model=null; var attempted:=false; var terminal:Dictionary={}
	for i in range(900):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()==1:
			attempted=true; copy=clone(w); check(copy!=null,"piercing saves after first body")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty(),"pierce terminal receipt")
	if terminal.is_empty(): return
	var rows:Array=terminal.rt.branch_rows
	print("PIERCE ",terminal)
	check(rows.size()==2 and rows[0].target==b.uid and rows[1].target==c.uid and rows.all(func(r):return r.amount>0),"one carrier strikes two distinct bodies in order")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"piercing exact replay")
	if rows.size()==2:
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("branch_rows"):
				e.data.rt.branch_rows[1].target=e.data.rt.branch_rows[0].target; break
		check(not Model.new().restore(bad),"duplicate piercing victim rejected")
