extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var timed:bool="--timed" in OS.get_cmdline_user_args()
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(3,0),0.0); actors.append(c)
	var ids:Array=[]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","vm":[{"op":"remember","slot":"r0","value":{"metric":"material_heat"}},{"op":"track","rate":10}],"mix":{"FIRE":50,"WATER":50},"materialize":true,"reaction_interval":10,"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":8},{"op":"relaunch","turn":30,"vm":[{"op":"inherit"},{"op":"track","rate":10},{"op":"if","when":{"op":"all","items":[{"op":"gte","metric":"material_heat","value":70},{"op":"eq","metric":"r0","value":60}]},"then":[{"op":"shape","form":"net"}],"else":[{"op":"shape","form":"ball"}]}]},{"op":"attach","interval":5}]},"multi":true}
	if timed:
		recipe.vm.pop_front()
		recipe.delivery.steps[2].vm.pop_front()
		recipe.delivery.steps[2].vm[1].when={"op":"gte","metric":"material_heat","value":70}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in actors:
		ids.append(p.uid)
		var u=w.individual.unit(p)
		if p.uid==a.uid:
			u.learn_move("SHADOWBALL",1); u.learn_move("EMBER"); u.learn_move("WATERGUN")
		else: u.learn_move("SHADOWBALL"); u.learn_move("GUST")
		p.merge(u.state,true)
		if p.uid==a.uid: print("MOVES ",p.moves," ENERGY ",P.energy_types(w,p)," known=",P.knows(w,p,P.compile(recipe)))
		for x in actors:
			if p.uid!=x.uid: p.relationships[x.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"known sequence/hold")
	check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe),"sequence graph roundtrip")
	var invalid:=recipe.duplicate(true); invalid.delivery.steps[1]={"op":"relaunch","turn":0}
	check(P.compile(invalid).is_empty(),"relaunch without actual prior attachment rejected")
	check(Combat.start_group(w,ids),"actual group")
	var id:=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	for p in actors:
		var target:Dictionary=w.animals[s.rt.motors[p.uid].opponent]
		RT.face(p,Motor.point(target)-Motor.point(p)); check(RT.arm(w,s,p,target),"actual preparation")
	var copy:Model=null; var terminal:Dictionary={}; var attempted:=false; var measured:=false; var restarted:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()==2:
			attempted=true; copy=clone(w); check(copy!=null,"actual post-attachment transition save")
		if m.attack.get("branch_rows",[]).size()==2:
			var seed:=P.Delivery.resume_for(w,m,0)
			if not seed.is_empty():
				var points:=RT.Carrier.visual_points(m,w)
				var age:=int(m.age)-int(m.attack.program.get("delay",0))
				if points.size()==1:
					measured=measured or (age==seed.age and points[0].distance_to(Motor.unpack(seed.origin))<0.002)
					restarted=restarted or (age>seed.age and points[0].distance_to(Motor.unpack(seed.origin))>0.1)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(measured and restarted,"visible carrier departs from measured attached position")
	check(not terminal.is_empty(),"actual terminal")
	if not terminal.is_empty():
		var rows:Array=terminal.rt.branch_rows
		print("SEQUENCE ",terminal)
		check(rows.size()==4 and rows[0].target==b.uid and rows[1].target==b.uid and rows[2].target==c.uid and rows[3].target==c.uid,"one carrier attaches then relaunches to distinct body and attaches again")
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false))
		if parts.size()==4:
			check(parts[1].data.rt.carrier.attachment.serial==parts[0].data.serial and parts[3].data.rt.carrier.attachment.serial==parts[2].data.serial,"both attachments bind to actual latest host")
			var seed:Dictionary=parts[2].data.rt.carrier.resume
			var metric:Dictionary=seed.vm[1].when.left if timed else seed.vm[2].when.items[0].left
			check(metric.offset==seed.age and metric.curve==[60.0,80.0],"relaunch inherits elapsed reaction age rather than resetting material")
			check((timed or seed.registers.get("r0")==60.0) and seed.serial==parts[1].data.serial and seed.origin==parts[1].data.rt.carrier.attachment.center and seed.age==parts[1].data.rt.carrier.attachment.age and seed.trace.uid==c.uid and parts[2].data.rt.carrier.shape=="net","relaunch uses new opposing target lock and actual transformed carrier")
			check(parts[1].data.rt.tick-parts[0].data.rt.tick==8 and parts[2].data.rt.tick>parts[1].data.rt.tick and parts[3].data.rt.tick-parts[2].data.rt.tick==5,"actual attachment intervals and nonzero flight time")
			var sum:=0
			for e in parts: sum+=int(e.data.rt.payload_budget.share)
			check(sum==100 and rows.all(func(x):return x.amount>0) and releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1,"four real impacts from single conserved budget")
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("carrier",{}).has("resume"): e.data.rt.carrier.resume.origin[0]+=50; break
			check(not Model.new().restore(bad),"forged relaunch origin rejected")
			if not timed:
				var changed:=w.snapshot()
				for e in changed.events:
					if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("carrier",{}).has("resume"): e.data.rt.carrier.resume.registers.r0=99.0; break
				check(not Model.new().restore(changed),"forged inherited register rejected")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"sequence exact replay")
	print("TIMED_RELAUNCH_QA " if timed else "SCOPE2_RELAUNCH_MEMORY ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
