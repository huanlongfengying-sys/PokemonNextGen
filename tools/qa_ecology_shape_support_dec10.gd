extends "res://tools/qa_ecology_morph_dec10.gd"
func clone(w:Model)->Model:
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true;other.continuous_space_enabled=true
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run()->void:
	var w:=fixture()
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var recipe:Dictionary={"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":10,"parts":{"wing":[2,180]}}}
	var p:=P.compile(recipe)
	check(not p.is_empty() and P.compile(P.invention_graph(p))==p,"canonical actuator recipe")
	check(not w.Profiles.flies(a),"no lift before paid morph")
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	check(P.configure(w,a,p),"qualified actor configures")
	b.cell=w.xy(point(w)+Vector2i(2,0))
	var s:=start(w,a,b);check(not s.is_empty(),"actual spar")
	if s.is_empty():quit(1);return
	for i in range(350):
		w.advance_realtime(Motor.DT)
		if a.has("body_shape"):break
	check(a.has("body_shape") and w.Profiles.temporary_lift(a),"paid shape generates adequate lift")
	if not a.has("body_shape"):quit(1);return
	var weak:=a.duplicate(true);weak.body_shape.parts.wing=[1,70]
	check(not w.Profiles.flies(weak),"one weak actuator cannot lift")
	Combat.finish(w,s.id,"interrupted")
	w.continuous_ground_enabled=true;w.continuous_space_enabled=true
	var start_at:=Motor.point3(w,a);var e0:float=a.energy
	var flew:=true
	for i in range(12):
		flew=Motor.move_air(w,a,Motor.point3(w,a)+Vector3(0,0,3.0)) and flew
	check(flew and Motor.point3(w,a).z>=36.0 and a.energy<e0,"native swept takeoff pays ordinary movement energy")
	check(Motor.valid_air(w,a) and clone(w)!=null,"airborne paid shape restore")
	var copy:=clone(w)
	for i in range(6):
		Motor.move_air(w,a,Motor.point3(w,a)+Vector3(2,0,0))
		if copy!=null:
			var other:Dictionary=copy.animals[a.uid]
			Motor.move_air(copy,other,Motor.point3(copy,other)+Vector3(2,0,0))
	check(Motor.point3(w,a).x>start_at.x and copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"native horizontal flight replay")
	w.minute=int(a.body_shape.until)
	check(not RT.Morph.try_restore(w,a) and a.has("body_shape"),"expiry never removes support in air")
	check(not Motor.move_air(w,a,Motor.point3(w,a)+Vector3(0,0,3)),"expired shape cannot ascend")
	for i in range(300):
		if not a.has("rt_air"):break
		Motor.recover_air(w,a)
	check(not a.has("rt_air") and Motor.point3(w,a).z==0,"native safe landing")
	check(RT.Morph.try_restore(w,a) and not w.Profiles.flies(a),"landing removes temporary lift")
	check(clone(w)!=null,"reverted shape history restore")
	print("SHAPE_SUPPORT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
