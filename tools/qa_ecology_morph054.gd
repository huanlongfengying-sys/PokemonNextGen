extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var recipe={"base":"MINIMIZE","carrier":"self_morph","mix":{"NORMAL":100}}
	for actor in actors:
		var u=w.individual.unit(actor); u.learn_move("MINIMIZE"); actor.merge(u.state,true)
		check(P.configure(w,actor,recipe),"learned morph program")
	var original=Body.collision_volume(a); var mass:=Size.mass_ratio(a); var q:float=a.size_value
	var s:=start(w,a,b); check(not s.is_empty(),"real spar")
	if s.is_empty(): quit(1); return
	for i in range(180):
		w.advance_realtime(Motor.DT)
		if a.has("body_shape") and b.has("body_shape"): break
	check(a.has("body_shape") and b.has("body_shape"),"paid physical morph")
	if not a.has("body_shape"): quit(1); return
	check(is_equal_approx(Body.collision_volume(a).length(),original.length()*0.7) and is_equal_approx(Size.mass_ratio(a),mass) and a.size_value==q,"physical geometry changes, mass and heredity remain")
	check(clone(w)!=null,"morph state and receipt restore")
	var bad:=w.snapshot(); bad.animals[a.uid].body_shape.factor=80
	check(not Model.new().restore(bad),"forged geometry refused")
	Combat.finish(w,s.id,"interrupted")
	w.minute=int(a.body_shape.until)
	var old:=Motor.point(a)
	check(RT.Morph.try_restore(w,a) and not a.has("body_shape") and Motor.point(a)==old,"legal regrowth without teleport")
	check(clone(w)!=null,"regrowth history reload")
	print("MORPH054_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
