extends "res://tools/qa_ecology_morph_dec10.gd"
func run()->void:
	var w:=fixture();var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var raw:Dictionary={"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":10,"axes":[145,80,120]}}
	var p:=P.compile(raw)
	check(not p.is_empty() and P.compile(P.invention_graph(p))==p,"axis morph canonical graph")
	check(P.Morph.compile({"factor":100,"duration":10,"axes":[145,100,999]}).is_empty(),"axis bound")
	if p.is_empty():quit(1);return
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	check(P.configure(w,a,p),"qualified native morph")
	var original:=Body.collision_volume(a);var mass:=Size.mass_ratio(a)
	b.cell=w.xy(point(w)+Vector2i(2,0))
	var s:=start(w,a,b);check(not s.is_empty(),"actual spar")
	if s.is_empty():quit(1);return
	for i in range(350):
		w.advance_realtime(Motor.DT)
		if a.has("body_shape"):break
	check(a.has("body_shape"),"actual axis morph")
	if not a.has("body_shape"):quit(1);return
	check(Body.collision_volume(a).is_equal_approx(original*Vector3(1.45,0.8,1.2)) and is_equal_approx(Size.mass_ratio(a),mass),"independent collision axes conserve mass")
	var receipt:Dictionary={}
	for e in releases(w):
		if e.uid==a.uid and e.data.move==P.Capability.MORPH:receipt=e.data;break
	check(not receipt.is_empty() and Stamina.valid_cost(receipt,p.base),"canonical paid axes")
	var copy:=clone(w);check(copy!=null,"axis morph restore")
	if copy!=null:
		for i in range(10):
			w.advance_realtime(Motor.DT);copy.advance_realtime(Motor.DT)
		check(norm(w.snapshot())==norm(copy.snapshot()),"axis morph replay")
	var bad:=w.snapshot();bad.animals[a.uid].body_shape.axes[0]=180
	check(not Model.new().restore(bad),"forged axis rejected")
	Combat.finish(w,s.id,"interrupted");w.minute=int(a.body_shape.until)
	check(RT.Morph.try_restore(w,a) and Body.collision_volume(a).is_equal_approx(original),"restore original shape")
	check(clone(w)!=null,"reverted history restore")
	print("AXES_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
