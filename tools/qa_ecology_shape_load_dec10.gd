extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");u.learn_move("GUST");actor.merge(u.state,true)
	var raw:=recipe("free")
	raw.delivery.construct.width=24;raw.delivery.construct.support=true
	raw.delivery.interval=16
	var p:=P.compile(raw)
	check(not p.is_empty() and P.compile(P.graph_for(p))==p,"support is canonical paid construct")
	if p.is_empty():quit(1);return
	check(C.load_capacity(p)>w.Profiles.Size.mass_kg(w,a),"area supports actual load")
	check(Stamina.price(p.base,0,p)>Stamina.price(raw.base,0,recipe("free")),"support pays creation cost")
	check(P.configure(w,a,p),"native transport configuration")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"native opponent")
	var s:=start(w,a,b);check(not s.is_empty(),"native spar")
	if s.is_empty():quit(1);return
	var id:=wait_field(w,a,s);check(id!="","actual paid supporting carrier")
	if id=="":quit(1);return
	Combat.finish(w,s.id,"interrupted")
	var at:=Motor.point(a);var e0:float=a.energy
	var field_at:Vector3=F.visible_state(w.world_fields[id]).point
	check(field_at.distance_to(Motor.point3(w,a))<=24.0,"rider makes real support contact")
	var copy:=clone(w);check(copy!=null,"active supporting carrier restores")
	for i in range(12):
		w.advance_realtime(Motor.DT)
		if copy!=null:copy.advance_realtime(Motor.DT)
	check(Motor.point(a).distance_to(at)>0.1 and a.energy<e0,"actual field transport pays native movement")
	check(copy!=null and norm(w.snapshot())==norm(copy.snapshot()),"transport replay")
	if w.world_fields.has(id):
		var now:Vector3=F.visible_state(w.world_fields[id]).point
		check(now.distance_to(Motor.point3(w,a))<=24.0,"carried body follows physical support")
	var tiny:=p.duplicate(true);tiny.delivery.construct.width=3
	var here:=Motor.point3(w,a)
	check(not C.carry_contact(w,tiny,a,here+Vector3(100,0,0),here+Vector3(101,0,0)),"no transport at a distance")
	var heavy:=a.duplicate(true);heavy.size_value=1.0
	check(C.load_capacity(tiny)<w.Profiles.Size.mass_kg(w,heavy),"insufficient load capacity")
	check(clone(w)!=null,"movement history restores")
	print("SHAPE_LOAD_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
