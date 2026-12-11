extends "res://tools/qa_ecology_morph_dec10.gd"
func run()->void:
	var w:=fixture();var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var raw:Dictionary={"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":10,"parts":{"hand":[2,160],"mouth":[1,140]}}}
	var p:=P.compile(raw)
	check(not p.is_empty() and P.compile(P.invention_graph(p))==p,"part declaration graph")
	check(P.Morph.compile({"factor":100,"duration":10,"parts":{"hand":[5,100]}}).is_empty(),"reject unbounded parts")
	if p.is_empty():quit(1);return
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	var attack:=P.compile({"carrier":"part_contact","part":"hand","mix":{"NORMAL":100}})
	check(not w.Profiles.has_part(a,"hand") and not P.knows(w,a,attack),"no fabricated limb before morph")
	var initial:=P.BodySkill.point(a,"CAPABILITY_PART_MOUTH",Vector2.ZERO,Vector2.RIGHT,6.0).length()
	check(P.configure(w,a,p),"native morph configured")
	b.cell=w.xy(point(w)+Vector2i(2,0))
	var s:=start(w,a,b);check(not s.is_empty(),"actual spar")
	if s.is_empty():quit(1);return
	for i in range(350):
		w.advance_realtime(Motor.DT)
		if a.has("body_shape"):break
	check(a.has("body_shape"),"actual paid parts")
	if not a.has("body_shape"):quit(1);return
	check(w.Profiles.has_part(a,"hand") and P.knows(w,a,attack) and w.Profiles.get_profile(a).part_counts.hand==2,"new physical actuators permitted")
	check(P.BodySkill.point(a,"CAPABILITY_PART_MOUTH",Vector2.ZERO,Vector2.RIGHT,6.0).length()>initial,"local extension changes native sweep")
	check(not w.Profiles.flies(a),"no unearned locomotion")
	check(clone(w)!=null,"active parts restore")
	var bad:=w.snapshot();bad.animals[a.uid].body_shape.parts.hand[0]=4
	check(not Model.new().restore(bad),"forged part count rejected")
	Combat.finish(w,s.id,"interrupted")
	# New bout in the same temporary shape; fixture replenishes ordinary
	# readiness only, not paid receipts, hits, or the morph descriptor.
	for actor in actors:
		actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.activity="rest";actor.spar_retry=w.minute
		actor.erase("rt_position")
	a.cell=w.xy(point(w));b.cell=w.xy(point(w)+Vector2i.RIGHT)
	check(P.configure(w,a,attack),"configure temporary limb strike")
	var second:=start(w,a,b)
	check(not second.is_empty(),"second real bout while morphed")
	if not second.is_empty():
		for i in range(350):
			if not w.duels.has(second.id):break
			w.advance_realtime(Motor.DT)
			if results(w).any(func(e):return e.uid==a.uid and e.data.move==attack.base):break
		check(releases(w).any(func(e):return e.uid==a.uid and e.data.move==attack.base and Stamina.valid_cost(e.data,attack.base)),"new limb actually releases paid attack")
		check(results(w).any(func(e):return e.uid==a.uid and e.data.move==attack.base),"new limb attack settles")
		check(clone(w)!=null,"temporary limb strike history restores")
		if w.duels.has(second.id):Combat.finish(w,second.id,"interrupted")
	w.minute=int(a.body_shape.until)
	check(RT.Morph.try_restore(w,a) and not w.Profiles.has_part(a,"hand") and not P.knows(w,a,attack),"expiry removes temporary actuator")
	check(clone(w)!=null,"reverted parts restore")
	print("PARTS_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
