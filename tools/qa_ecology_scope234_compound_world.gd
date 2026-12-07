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
	var life:Dictionary={"mode":"pulse","start":2,"interval":16,"count":4,"detach":true,"world":true,"drift":true,"fuse":true}
	var raw:Dictionary={"carrier":"compound","mix":{"BUG":100},"split":[{"carrier":"part_contact","part":"mouth","share":20,"angle":0,"vm":[{"op":"contact_off"}]},{"carrier":"net","share":80,"angle":0,"materialize":true,"vm":[{"op":"turn","degrees":60}],"delivery":life}]}
	check(P.configure(w,a,raw),"compound world lane accepted")
	check(P.configure(w,b,{"carrier":"net","mix":{"BUG":100},"materialize":true,"vm":[{"op":"turn","degrees":-60}],"payload":[{"kind":"damage","share":100}],"delivery":life,"multi":true}),"independent world carrier")
	for v in [c,d]:
		check(P.configure(w,v,{"carrier":"net","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"target hold")
	if not a.has("skill_research") or not b.has("skill_research"): quit(1); return
	check(Combat.start(w,a.uid,c.uid) and Combat.start(w,b.uid,d.uid),"two real sessions")
	var id1:=w.duel_of(a.uid); var id2:=w.duel_of(b.uid)
	if id1=="" or id2=="": quit(1); return
	Combat.tick(w)
	check(RT.arm(w,w.duels[id1],a,c) and RT.arm(w,w.duels[id2],b,d),"paid native releases")
	var copy:Model=null; var fused:=false; var promoted:=false
	for i in range(120):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not promoted and w.world_fields.values().any(func(r):return r.field.has("lane")):
			promoted=true
			var row:Dictionary=w.world_fields.values().filter(func(r):return r.field.has("lane"))[0]
			check(F.allocation(row.field)==80 and F.source_budget(row)==432,"lane retains only remaining parent allocation")
			check(clone(w)!=null,"active compound handoff restores")
			var bad_owner:=w.snapshot()
			var original:Dictionary=bad_owner.duels.get(id1,{}).get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{})
			check(not original.is_empty() and int(original.get("spent_children",0))&(1<<int(row.field.lane))!=0,"original motor marks transferred lane spent")
			if not original.is_empty():
				original.spent_children=int(original.spent_children)&~(1<<int(row.field.lane))
				check(not Model.new().restore(bad_owner),"simultaneously spendable original and world lane rejected")
		var events:=w.events.filter(func(e):return e.kind=="world_field_fused" and e.data.sources.any(func(x):return x.field.has("lane")))
		if not fused and not events.is_empty():
			fused=true; var event:Dictionary=events[0].data
			check(event.sources.size()==2 and event.sources[0].field.paid.session!=event.sources[1].field.paid.session,"compound and independent field physically fuse")
			var sum:=0
			for source in event.solution.chemistry.sources.values():
				for n in source.values(): sum+=int(n)
			check(sum==972,"fusion conserves 432 + 540 remaining units")
			copy=clone(w); check(copy!=null,"fused compound state restores")
		if fused and w.world_fields.is_empty(): break
	check(promoted and fused,"real handoff and fusion")
	var pulses:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.field.has("lane"))
	check(pulses.size()==3 and pulses.all(func(e):return e.data.share==20 and e.data.target in ["",c.uid]),"three remaining pulses with original permissions and share")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact completed replay")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="world_field_promoted" and e.data.has("lane"): e.data.parent.program.split[1].share=100; break
	check(promoted and not Model.new().restore(bad),"forged parent allocation rejected")
	print("SCOPE234_COMPOUND_WORLD ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
