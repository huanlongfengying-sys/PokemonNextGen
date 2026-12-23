extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func run()->void:
	var fiber:bool="--fiber" in OS.get_cmdline_user_args()
	var form:="ball" if fiber else "cloud"
	var product:="wet_fiber" if fiber else "steam"
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	for row in [[a,c],[b,d]]:
		row[0].relationships[row[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		row[1].relationships[row[0].uid]=row[0].relationships[row[1].uid].duplicate(true)
	for v in [a,b,c,d]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	var unit=w.individual.unit(a); unit.learn_move("BUGBITE" if fiber else "EMBER",0); a.merge(unit.state,true)
	unit=w.individual.unit(b); unit.learn_move("WATERGUN",0); b.merge(unit.state,true)
	for j in range(2):
		var sign_now:=1 if j==0 else -1
		var p:Dictionary={"base":"SHADOWBALL","carrier":"line" if j==0 else "ball","mix":{("BUG" if fiber else "FIRE"):100} if j==0 else {"WATER":100},"coalesce":true,"couple":true,"vm":[{"op":"turn","degrees":sign_now*60}],"after_fusion":[{"op":"wait","ticks":2},{"op":"turn","degrees":-sign_now*70},{"op":"velocity","percent":100},{"op":"track","rate":10}],"payload":[{"kind":"damage","share":100}]}
		if fiber:p.materialize=true
		check(P.same_recipe(P.compile(P.graph_for(p)),p),"single carrier graph round trip")
		if fiber:print("SOURCE ",j," ",[a,b][j].moves," energy=",P.energy_types(w,[a,b][j])," known=",P.knows(w,[a,b][j],P.compile(p)))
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
			check(event.solution.shape==form and event.solution.has("chemistry") and event.solution.chemistry.reactions==[{"a":"liquid" if fiber else "heat","b":"fiber" if fiber else "liquid","product":product,"pairs":1200}],"actual BUG + WATER absorbs water into fiber" if fiber else "actual FIRE + WATER forms moving steam cloud")
			check(event.solution.chemistry.sources.values().all(func(x):return x=={product:1200}),"both paid owners retain exact transformed units")
			copy=clone(w); check(copy!=null,"active cross-session fusion reload")
		var ends:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and not e.data.rt.get("branch_partial",false))
		if ends.size()==2: break
	check(fused,"collision actually happened")
	var parts:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.reason=="contact")
	print("SESSION_CONTACTS ",parts.map(func(e):return [e.uid,e.data.target,e.data.damage,e.data.session]))
	check(parts.size()==2 and parts.all(func(e):return (e.uid==a.uid and e.data.target==c.uid and e.data.session==id1) or (e.uid==b.uid and e.data.target==d.uid and e.data.session==id2)),"each source can only settle its own session and target")
	check(parts.all(func(e):return e.data.damage>0),"both original target HP actually changed")
	check(parts.size()==2 and parts.all(func(e):return e.data.rt.carrier.resume.form==form and e.data.rt.carrier.shape==form and e.data.rt.carrier.resume.materials=={product:1200}),"both real contacts sweep actual wet fiber form with conserved source" if fiber else "both real contacts sweep actual steam form with conserved source")
	var chemistry=D.Collision.Chemistry
	if fiber:
		var sample:Array=[{"key":"old","units":2400,"reaction_enabled":true,"materials":{"wet_fiber":2400},"resume":{"materials":{"wet_fiber":2400}},"materialize":true},{"key":"charge","units":1800,"reaction_enabled":true,"materials":{"charge":1800}}]
		var reaction:=chemistry.react(sample)
		check(reaction.reactions==[{"a":"charge","b":"wet_fiber","product":"charged_fiber","pairs":1800}] and reaction.sources.old=={"charged_fiber":1800,"wet_fiber":600} and reaction.sources.charge=={"charged_fiber":1800},"actual reaction material can conduct next charge, pure source accounting")
		var freeze:=chemistry.react([{"key":"wet","units":2400,"reaction_enabled":true,"materials":reaction.sources.old,"materialize":true},{"key":"ice","units":2400,"reaction_enabled":true,"materials":{"cold":2400}}])
		check(chemistry.total(freeze.sources.wet)==2400 and chemistry.total(freeze.sources.ice)==2400 and chemistry.Properties.properties(freeze.sources.wet).material_rigidity==90,"further freeze changes rigidity while conserving both sources")
	else:
		var sample:Array=[{"key":"old","units":1200,"reaction_enabled":true,"materials":{"steam":1200},"resume":{"materials":{"steam":1200}}},{"key":"ice","units":1800,"reaction_enabled":true,"materials":{"cold":1800}}]
		var reaction:=chemistry.react(sample)
		check(reaction.reactions.size()==2 and reaction.reactions[0].product=="liquid" and reaction.reactions[1].product=="ice" and reaction.sources.values().reduce(func(n,x):return n+chemistry.total(x),0)==3000,"pure chained reaction preserves each original owner budget")
		check(chemistry.total(reaction.sources.old)==1200 and chemistry.total(reaction.sources.ice)==1800,"no extra material from repeated chemistry")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="skill_carrier_collision_fused": e.data.solution.chemistry.sources.values()[0][product]+=1; break
	check(not Model.new().restore(bad),"forged product budget rejected")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"cross-session continuation replay")
	print("FRAMEWORK168_FIBER_QA " if fiber else "FRAMEWORK158_CHEMISTRY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
