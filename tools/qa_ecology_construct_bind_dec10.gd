extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");u.learn_move("STRINGSHOT");u.learn_move("GUST");actor.merge(u.state,true)
	var raw:=recipe("tether")
	raw.mix={"BUG":100}
	raw.payload=[{"kind":"bind","technique":"STRINGSHOT","share":100}]
	raw.delivery.construct.width=24;raw.delivery.construct.bend=0;raw.delivery.construct.length=128
	raw.delivery.construct.mechanics={"stiffness":30,"elasticity":15,"strength":180,"force":75}
	raw.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":100}]
	raw.delivery.interval=12
	var p:=P.compile(raw)
	check(not p.is_empty() and P.compile(P.graph_for(p))==p,"shared bind payload compile")
	if p.is_empty():quit(1);return
	check(P.configure(w,a,p),"native bind configuration")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"native opponent")
	var s:=start(w,a,b);check(not s.is_empty(),"native spar")
	if s.is_empty():quit(1);return
	var id:=wait_field(w,a,s);check(id!="","paid field promoted")
	if id=="":quit(1);return
	var copy:=clone(w);check(copy!=null,"active restore")
	for i in range(160):
		if not w.world_fields.has(id):break
		w.advance_realtime(Motor.DT)
		if copy!=null:copy.advance_realtime(Motor.DT)
	var events:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.id==id and e.data.get("effects",{}).has("payload_bind"))
	check(not events.is_empty(),"native tether applied existing binding")
	check(events.any(func(e):return e.data.effects.get("force",{}).get("applied",false)),"native bound target dragged")
	check(events.size()>1,"multiple paid contacts sustain binding")
	check(copy!=null and norm(w.snapshot())==norm(copy.snapshot()),"deterministic binding replay")
	check(clone(w)!=null,"binding history restores")
	if not events.is_empty():
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="world_field_pulse" and e.data.id==id and e.data.get("effects",{}).has("payload_bind"):e.data.effects.payload_bind.duration+=99;break
		check(not Model.new().restore(bad),"forged hold duration rejected")
	print("BIND_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
