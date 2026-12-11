extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");u.learn_move("GUST");actor.merge(u.state,true)
		var raw:=recipe("free")
		raw.delivery.construct.width=8
		raw.delivery.interval=16
		raw.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":100}]
		check(P.configure(w,actor,raw),"native opposing construct configured")
	var s:=start(w,a,b);check(not s.is_empty(),"actual opposing casts")
	if s.is_empty():quit(1);return
	var id:=wait_field(w,a,s);check(id!="","paid field promoted")
	if id=="":quit(1);return
	var copy:=clone(w);check(copy!=null,"active restore")
	var collisions:Array=[]
	for i in range(180):
		w.advance_realtime(Motor.DT)
		if copy!=null:copy.advance_realtime(Motor.DT)
		collisions=w.events.filter(func(e):return e.kind=="world_field_clash")
		if not collisions.is_empty():break
	check(collisions.size()==1,"actual destructive collision")
	if not collisions.is_empty():
		var d:Dictionary=collisions[0].data
		check(d.sources.all(func(r):return not w.world_fields.has(r.field.id)) and d.dissipated.all(func(n):return n>0),"both paid remaining budgets retired")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"deterministic destructive collision replay")
		check(clone(w)!=null,"collision history restores")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="world_field_clash":e.data.dissipated[0]+=1;break
		check(not Model.new().restore(bad),"forged energy loss rejected")
	print("CLASH_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
