extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var tracking:bool="--track" in OS.get_cmdline_user_args()
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(2,2),0.0); actors.append(c)
	var ids:Array=[]
	for p in actors:
		ids.append(p.uid)
		for q in actors:
			if p.uid!=q.uid: p.relationships[q.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); p.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":45,"share":50}]}
	if tracking:
		recipe.split[0].vm=[{"op":"track","rate":5}]
		recipe.split[1].vm=[{"op":"track","rate":10}]
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,a,recipe),"learned group split recipe")
	check(P.configure(w,b,hold) and P.configure(w,c,hold),"two real opposing anchor recipes")
	check(Combat.start_group(w,ids),"legal three actor spar")
	var id:String=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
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
		print("GROUP_MULTI_RECEIPT ",terminal)
		var rows:Array=terminal.rt.branch_rows
		check(rows.size()==2 and rows[0].target!=rows[1].target and rows.all(func(r):return r.amount>0),"two distinct real targets hit")
		if tracking:
			var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
			check(parts.size()==2 and parts.all(func(e):return e.data.rt.carrier.trace.locks.back()==e.data.target),"independent actual group locks")
		check(P.Branch.actual_rows(w.events,rows,a.uid,id,int(terminal.rt.attack)) and P.Branch.total(rows)==terminal.branch_damage,"canonical real damage receipts")
		check(P.demonstrated_damage(terminal,b.uid) and P.demonstrated_damage(terminal,c.uid) and not P.demonstrated_damage(terminal,a.uid),"actual victims qualify as demonstrated students")
		var archive:=P.observed_archive(w,a)
		check(archive.size()==1 and archive.values()[0].solution.serial==terminal.serial and is_equal_approx(float(archive.values()[0].objective),float(terminal.branch_damage)*60.0/float(terminal.stamina_cost)),"one combined cast in research archive")
		check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1 and Stamina.valid_cost(terminal,terminal.move),"one paid cast")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"mid-flight deterministic restore")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("branch_rows"):
				e.data.rt.branch_rows[0].target=a.uid; break
		check(not Model.new().restore(bad),"forged target rejected")
	print("SKILL101_GROUP_TRACK_QA " if tracking else "SKILL092_GROUP_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
