extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const D=preload("res://runtime/ecology/ecology_skill_coherent.gd")
func run()->void:
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	for row in [[a,c],[b,d]]:
		row[0].relationships[row[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		row[1].relationships[row[0].uid]=row[0].relationships[row[1].uid].duplicate(true)
	for v in [a,b,c,d]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	for j in range(2):
		var sign_now:=1 if j==0 else -1
		var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"coalesce":true,"couple":true,"vm":[{"op":"turn","degrees":sign_now*60}],"after_fusion":[{"op":"if","when":{"op":"lte","metric":"speed","value":5},"then":[{"op":"resume"},{"op":"turn","degrees":-sign_now*70},{"op":"velocity","percent":100},{"op":"track","rate":10}],"else":[{"op":"turn","degrees":sign_now*90},{"op":"velocity","percent":50},{"op":"wait","ticks":4},{"op":"turn","degrees":90},{"op":"turn","degrees":90}]}],"payload":[{"kind":"damage","share":100}]}
		check(P.same_recipe(P.compile(P.graph_for(p)),p),"single carrier graph round trip")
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
	var copy:Model=null; var fused:=false; var separate:=false; var second:=false
	for i in range(140):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		var events:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused")
		if not fused and not events.is_empty():
			fused=true; var event:Dictionary=events[0].data
			print("CROSS_SESSION_FUSION ",event.sources.map(func(x):return [x.paid.session,x.owner])," ",event.solution)
			check(event.sources.size()==2 and event.sources.any(func(x):return x.paid.session==id1) and event.sources.any(func(x):return x.paid.session==id2),"actual carrier combines distinct battle identities")
			copy=clone(w); check(copy!=null,"active cross-session fusion reload")
		if fused and not second:
			var groups:=D.current_groups(w)
			separate=separate or groups.size()==2
			if events.size()>=2:
				second=true
				check(separate and events[1].data.sources.all(func(x):return x.has("resume")) and events[1].data.frame>events[0].data.frame,"actual physical clearance and second cross-caster collision")
				check(events[1].data.units==events[0].data.units and events[1].data.units==2400,"second collision does not create or consume SP")
				check(clone(w)!=null,"second fusion state restores")
		var ends:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and not e.data.rt.get("branch_partial",false))
		if ends.size()==2: break
	check(fused and second,"both physical collisions happened")
	var parts:=results(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.rt.reason=="contact")
	print("SESSION_CONTACTS ",parts.map(func(e):return [e.uid,e.data.target,e.data.damage,e.data.session]))
	check(parts.size()==2 and parts.all(func(e):return (e.uid==a.uid and e.data.target==c.uid and e.data.session==id1) or (e.uid==b.uid and e.data.target==d.uid and e.data.session==id2)),"each source can only settle its own session and target")
	check(parts.all(func(e):return e.data.damage>0),"both original target HP actually changed")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"cross-session continuation replay")
	print("FRAMEWORK154_RECOUPLE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
