extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func run()->void:
	var memory:bool="--memory" in OS.get_cmdline_user_args()
	var returned_mode:bool="--return" in OS.get_cmdline_user_args()
	var timed:bool=returned_mode or "--timed" in OS.get_cmdline_user_args()
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	for row in [[a,c],[b,d]]:
		row[0].relationships[row[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		row[1].relationships[row[0].uid]=row[0].relationships[row[1].uid].duplicate(true)
	for v in [a,b,c,d]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	var unit=w.individual.unit(a); unit.learn_move("EMBER",0)
	if timed:unit.learn_move("WATERGUN",1)
	a.merge(unit.state,true)
	unit=w.individual.unit(b); unit.learn_move("WATERGUN",0); b.merge(unit.state,true)
	var legacy:bool="--trajectory-only" in OS.get_cmdline_user_args()
	for j in range(2):
		var sign_now:=1 if j==0 else -1
		var p:Dictionary={"base":"SHADOWBALL","carrier":"line" if j==0 else "ball","mix":{"FIRE":100} if j==0 else {"WATER":100},"coalesce":true,"couple":true,"vm":[{"op":"if","when":{"op":"gte","metric":"material_moisture","value":80},"then":[{"op":"turn","degrees":-60}],"else":[{"op":"turn","degrees":60}]}],"after_fusion":[{"op":"if","when":{"op":"all","items":[{"op":"gte","metric":"material_heat","value":70},{"op":"gte","metric":"material_moisture","value":80},{"op":"gte","metric":"self_energy","value":15}]},"then":[{"op":"wait","ticks":2},{"op":"turn","degrees":-sign_now*70},{"op":"velocity","percent":100},{"op":"track","rate":10}],"else":[{"op":"anchor"}]}],"payload":[{"kind":"damage","share":100}]}
		if legacy:p.after_fusion[0].when.items.pop_back()
		elif memory:
			p.vm.push_front({"op":"remember","slot":"r0","value":{"metric":"material_moisture"}})
			p.after_fusion[0].when.items.append({"op":"eq","metric":"r0","value":0 if j==0 else 100})
			p.after_fusion.push_front({"op":"inherit"})
		elif timed:
			if j==0:p.mix={"FIRE":60,"WATER":40}
			p.materialize=true;p.reaction_interval=2;p.after_fusion[0].when.items[0].value=20
		if returned_mode:
			p.delivery={"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":3},{"op":"relaunch","turn":180,"return":true,"vm":[{"op":"inherit"},{"op":"wait","ticks":4},{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"shape","form":"net"},{"op":"track","rate":10},{"op":"if","when":{"op":"gte","metric":"material_moisture","value":60},"then":[{"op":"velocity","percent":100}],"else":[{"op":"velocity","percent":50}]}]}]}; p.multi=true
		check(P.same_recipe(P.compile(P.graph_for(p)),p),"fused timed relaunch graph round trip" if returned_mode else "single carrier graph round trip")
		check(P.configure(w,[a,b][j],p),"independent learned source")
	for v in [c,d]: check(P.configure(w,v,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual target hold")
	check(Combat.start(w,a.uid,c.uid) and Combat.start(w,b.uid,d.uid),"two ordinary separate admitted spar sessions")
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid)
	if id1=="" or id2=="" or id1==id2: quit(1); return
	Combat.tick(w)
	var s:Dictionary=w.duels[id1]; var t:Dictionary=w.duels[id2]
	check(s.phase=="realtime" and t.phase=="realtime","two genuine realtime sessions")
	if s.phase!="realtime" or t.phase!="realtime": quit(1); return
	check(RT.arm(w,s,a,c) and RT.arm(w,t,b,d),"both native independent windups")
	var copy:Model=null; var fused:=false
	for i in range(140):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		var events:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused")
		if not fused and not events.is_empty():
			fused=true; var event:Dictionary=events[0].data
			print("CROSS_SESSION_FUSION ",event.sources.map(func(x):return [x.paid.session,x.owner])," ",event.solution)
			check(event.sources.size()==2 and event.sources.any(func(x):return x.paid.session==id1) and event.sources.any(func(x):return x.paid.session==id2),"actual carrier combines distinct battle identities")
			check(event.solution.shape=="cloud" and event.solution.has("chemistry") and event.solution.chemistry.reactions==[{"a":"heat","b":"liquid","product":"steam","pairs":240 if timed else 1200}],"actual FIRE + WATER forms moving steam cloud")
			check((event.solution.chemistry.sources.values().all(func(x):return D.Collision.Chemistry.total(x)==1200) and event.solution.chemistry.sources.values().any(func(x):return x=={"steam":1200}) if timed else event.solution.chemistry.sources.values().all(func(x):return x=={"steam":1200})),"both paid owners retain exact transformed units")
			copy=clone(w); check(copy!=null,"active cross-session fusion reload")
		var ends:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and not e.data.rt.get("branch_partial",false))
		if ends.size()==2: break
	check(fused,"collision actually happened")
	var parts:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.reason=="contact")
	print("SESSION_CONTACTS ",parts.map(func(e):return [e.uid,e.data.target,e.data.damage,e.data.session]))
	if returned_mode:
		check(parts.size()==6 and parts.all(func(e):return (e.uid==a.uid and e.data.target==c.uid and e.data.session==id1) or (e.uid==b.uid and e.data.target==d.uid and e.data.session==id2)),"each source completes contact attachment and return in original session")
		var returned:=parts.filter(func(e):return e.data.rt.carrier.get("life_slot",0)==2)
		print("RETURNED ",returned); print("ALL_ENDS ",results(w).filter(func(e):return e.uid in [a.uid,b.uid] and not e.data.rt.get("branch_partial",false)))
		check(returned.size()==2 and returned.all(func(e):return e.data.rt.carrier.resume.has("materials") and e.data.rt.carrier.resume.material_age<e.data.rt.carrier.resume.age),"real returned carrier preserves fused material origin")
		check(returned.size()==2 and returned.all(func(e):return e.data.rt.carrier.resume.vm.back().when.left.offset==e.data.rt.carrier.resume.age-e.data.rt.carrier.resume.material_age),"relaunch material curve carries elapsed fusion time")
		check(returned.size()==2 and parts.any(func(e):return e.data.damage>0),"actual paid fused sequence damage")
		var altered:=w.snapshot()
		for e in altered.events:
			if e.kind=="battle_action" and e.data.rt.get("carrier",{}).get("resume",{}).has("material_age"):
				e.data.rt.carrier.resume.material_age+=1; break
		check(not Model.new().restore(altered),"forged material clock rejected")
	else:
		check(parts.size()==2 and parts.all(func(e):return (e.uid==a.uid and e.data.target==c.uid and e.data.session==id1) or (e.uid==b.uid and e.data.target==d.uid and e.data.session==id2)),"each source can only settle its own session and target")
		check(parts.all(func(e):return e.data.damage>0),"both original target HP actually changed")
		if memory:
			check(parts.size()==2 and parts.all(func(e):return e.data.rt.carrier.resume.registers.get("r0")== (0.0 if e.uid==a.uid else 100.0)),"distinct original memory survives common material fusion")
			var corrupt:=w.snapshot()
			for e in corrupt.events:
				if e.kind=="battle_action" and e.uid in [a.uid,b.uid] and e.data.rt.get("carrier",{}).get("resume",{}).has("registers"): e.data.rt.carrier.resume.registers.r0=55.0; break
			check(not Model.new().restore(corrupt),"forged source memory rejected")
		check(parts.size()==2 and parts.all(func(e):return (e.data.rt.carrier.resume.vm[0].when.items.all(func(x):return x.metric=="age" and x.value==0) if legacy else (e.data.rt.carrier.resume.vm[1 if memory else 0].when.items.slice(0,2).all(func(x):return x.has("left") and x.left.has("curve")) if timed else e.data.rt.carrier.resume.vm[1 if memory else 0].when.items.slice(0,2).all(func(x):return x.metric=="age" and x.value==0)) and e.data.rt.carrier.resume.trace.sensors.size()==e.data.rt.carrier.resume.trace.targets.size() and e.data.rt.carrier.resume.trace.sensors.back().self_energy>=15)),"actual fused steam properties select new trajectory in both sources")
		for owner in [a,b]:
			var recipe:Dictionary=owner.skill_research.recipe
			var pre:=P.Delivery.code(recipe,0)
			check((pre[0].when.left.curve[0]==(40.0 if owner.uid==a.uid else 100.0) if timed else pre[1 if memory else 0].when.metric=="age" and pre[1 if memory else 0].when.value==(180 if owner.uid==a.uid else 0)),"source material determines initial physical direction")
		check(parts.size()==2 and parts.all(func(e):return e.data.rt.carrier.resume.form=="cloud" and e.data.rt.carrier.shape=="cloud" and (D.Collision.Chemistry.total(e.data.rt.carrier.resume.materials)==1200 if timed else e.data.rt.carrier.resume.materials=={"steam":1200})),"both real contacts sweep actual steam form with conserved source")
	var chemistry=D.Collision.Chemistry
	var sample:Array=[{"key":"old","units":1200,"reaction_enabled":true,"materials":{"steam":1200},"resume":{"materials":{"steam":1200}}},{"key":"ice","units":1800,"reaction_enabled":true,"materials":{"cold":1800}}]
	var reaction:=chemistry.react(sample)
	check(reaction.reactions.size()==2 and reaction.reactions[0].product=="liquid" and reaction.reactions[1].product=="ice" and reaction.sources.values().reduce(func(n,x):return n+chemistry.total(x),0)==3000,"pure chained reaction preserves each original owner budget")
	check(chemistry.total(reaction.sources.old)==1200 and chemistry.total(reaction.sources.ice)==1800,"no extra material from repeated chemistry")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="skill_carrier_collision_fused": e.data.solution.chemistry.sources.values()[0].steam+=1; break
	check(not Model.new().restore(bad),"forged product budget rejected")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"cross-session continuation replay")
	print("SCOPE234_FUSED_RETURN " if returned_mode else "SCOPE2_FUSION_MEMORY " if memory else "TIMED_FUSION_QA " if timed else "FRAMEWORK175_FUSION_SENSOR_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
