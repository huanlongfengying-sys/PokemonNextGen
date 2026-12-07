extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func run()->void:
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	var e:=add_actor(w,at+Vector2i(-2,0),0.0); var f:=add_actor(w,at+Vector2i(-2,-1),0.0)
	for row in [[a,c],[b,d],[e,f]]:
		row[0].relationships[row[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		row[1].relationships[row[0].uid]=row[0].relationships[row[1].uid].duplicate(true)
	for v in [a,b,c,d,e,f]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	var unit=w.individual.unit(a); unit.learn_move("EMBER",0); a.merge(unit.state,true)
	unit=w.individual.unit(b); unit.learn_move("WATERGUN",0); b.merge(unit.state,true)
	for j in range(2):
		var sign_now:=1 if j==0 else -1
		var p:Dictionary={"base":"SHADOWBALL","carrier":"line" if j==0 else "ball","mix":{"FIRE":100} if j==0 else {"WATER":100},"coalesce":true,"couple":true,"vm":[{"op":"turn","degrees":sign_now*60}],"after_fusion":[{"op":"wait","ticks":45},{"op":"track","rate":10}],"payload":[{"kind":"damage","share":100}]}
		check(P.same_recipe(P.compile(P.graph_for(p)),p),"single carrier graph round trip")
		check(P.configure(w,[a,b][j],p),"independent learned source")
	var u=w.individual.unit(e); u.learn_move("ICEBEAM",0); e.merge(u.state,true)
	check(P.configure(w,e,{"base":"SHADOWBALL","carrier":"line","mix":{"ICE":100},"coalesce":true,"couple":true,"vm":[{"op":"turn","degrees":90}],"after_fusion":[{"op":"track","rate":10}],"payload":[{"kind":"damage","share":100}]}),"third learned ice source")
	for v in [c,d,f]: check(P.configure(w,v,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual target hold")
	check(Combat.start(w,a.uid,c.uid) and Combat.start(w,b.uid,d.uid) and Combat.start(w,e.uid,f.uid),"three ordinary separate admitted spar sessions")
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid); var id3:=w.duel_of(e.uid)
	if id1=="" or id2=="" or id1==id2: quit(1); return
	Combat.tick(w)
	var s:Dictionary=w.duels[id1]; var t:Dictionary=w.duels[id2]; var z:Dictionary=w.duels[id3]
	check(s.phase=="realtime" and t.phase=="realtime" and z.phase=="realtime","two genuine realtime sessions")
	if s.phase!="realtime" or t.phase!="realtime": quit(1); return
	check(RT.arm(w,s,a,c) and RT.arm(w,t,b,d) and RT.arm(w,z,e,f),"three native independent windups")
	var copy:Model=null; var first:Dictionary={}; var second:Dictionary={}
	for i in range(110):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		var es:=w.events.filter(func(evt):return evt.kind=="skill_carrier_collision_fused")
		if first.is_empty() and not es.is_empty():
			first=es[0].data; print("FIRST ",first.solution)
			check(first.solution.get("chemistry",{}).get("reactions",[]).any(func(x):return x.product=="steam"),"first actual fire water collision")
			copy=clone(w); check(copy!=null,"first reaction restores")
		if es.size()>=2:
			second=es[1].data; print("SECOND ",second.solution)
			break
		if i%10==0:
			print("FRAME ",i," ",D.current_groups(w).map(func(g):return [g[0].owner,g[0].segment.to,g.size()]))
	check(not first.is_empty() and not second.is_empty(),"two real collision events")
	if not second.is_empty():
		var ch:Dictionary=second.solution.get("chemistry",{})
		check(second.units==3600 and second.sources.size()==3 and second.sources.any(func(x):return x.owner==e.uid),"three actual paid sources combine")
		check(not ch.is_empty() and ch.reactions.any(func(x):return x.a=="cold" and x.b=="steam" and x.product=="liquid"),"second actual ice collision consumes previously formed steam")
		check(ch.sources.values().all(func(x):return D.Collision.Chemistry.total(x)==1200),"all three origin budgets conserved")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"real chain reaction replay")
		var bad:=w.snapshot()
		for evt in bad.events:
			if evt.kind=="skill_carrier_collision_fused" and evt.data.units==3600:
				evt.data.solution.chemistry.reactions[0].pairs+=1; break
		check(not Model.new().restore(bad),"forged chain conversion refused")
	print("FRAMEWORK161_CHAIN_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
