extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func run()->void:
	var w:=fixture(); var at:=point(w)
	var a:=add_actor(w,at+Vector2i.UP,0.0); var b:=add_actor(w,at+Vector2i.DOWN,0.0)
	var c:=add_actor(w,at+Vector2i.UP+Vector2i.RIGHT,0.0); var d:=add_actor(w,at+Vector2i.DOWN+Vector2i.RIGHT,0.0)
	for pair_now in [[a,c],[b,d]]:
		pair_now[0].relationships[pair_now[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		pair_now[1].relationships[pair_now[0].uid]=pair_now[0].relationships[pair_now[1].uid].duplicate(true)
	for v in [a,b,c,d]:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("GUST"); v.merge(unit.state,true)
	var u=w.individual.unit(a); u.learn_move("EMBER",0); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("WATERGUN",0); b.merge(u.state,true)
	for j in range(2):
		var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"FIRE":100} if j==0 else {"WATER":100},"materialize":true,"vm":[{"op":"turn","degrees":60 if j==0 else -60}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":2,"interval":16,"count":4,"detach":true,"world":true,"drift":true,"fuse":true},"multi":true}
		check(P.same_recipe(P.compile(P.graph_for(p)),P.compile(p)) and P.configure(w,[a,b][j],p),"actual world fusion recipe")
	for v in [c,d]: check(P.configure(w,v,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual target hold")
	check(Combat.start(w,a.uid,c.uid) and Combat.start(w,b.uid,d.uid),"two independent native sessions")
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid)
	if id1=="" or id2=="": quit(1); return
	Combat.tick(w)
	var s:Dictionary=w.duels[id1]; var t:Dictionary=w.duels[id2]
	check(RT.arm(w,s,a,c) and RT.arm(w,t,b,d),"native paid casts")
	var copy:Model=null; var fused:=false; var both:=false; var common:=false
	for i in range(120):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if w.world_fields.size()>=2: both=true
		var events:=w.events.filter(func(e):return e.kind=="world_field_fused")
		if not fused and not events.is_empty():
			fused=true; var event:Dictionary=events[0].data; print("WORLD_FUSION ",event)
			check(both and event.sources.size()==2 and event.sources[0].field.paid.session!=event.sources[1].field.paid.session,"two actual detached sources fuse")
			check(event.solution.shape=="cloud" and event.solution.chemistry.reactions==[{"a":"heat","b":"liquid","product":"steam","pairs":900}],"conserved remaining heat and water form steam")
			check(event.solution.chemistry.sources.values().all(func(x):return x=={"steam":900}),"both original owners retain remaining paid units")
			copy=clone(w); check(copy!=null,"active fusion restore")
		if fused and w.world_fields.size()==2: common=common or F.entity_groups(w).size()==1
		if fused and w.world_fields.is_empty(): break
	check(fused and common,"shared physical entity")
	var pulses:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.uid in [a.uid,b.uid])
	check(pulses.size()==6 and pulses.all(func(e):return e.data.target=="" or (e.uid==a.uid and e.data.target==c.uid) or (e.uid==b.uid and e.data.target==d.uid)),"original independent pulse timers and target permissions")
	check(releases(w).filter(func(e):return e.uid in [a.uid,b.uid] and e.data.program.get("delivery",{}).get("fuse",false)).size()==2,"exact original payments")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay after both sources expire")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="world_field_fused": e.data.solution.chemistry.sources.values()[0].steam+=1; break
	check(fused and not Model.new().restore(bad),"forged world fusion material rejected")
	print("SCOPE234_WORLD_FUSION ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
