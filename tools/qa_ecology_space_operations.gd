extends "res://tools/qa_ecology_skill_capability112.gd"
const Shift=preload("res://runtime/ecology/ecology_skill_space.gd")
func new_model()->Model:
	var w:=super.new_model()
	w.configure_kanto_test_profile(false); w.environment_enabled=true
	return w
func setup_pair(species:String)->Array:
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var at:=point(w)
	var ids:Array=[w.spawn(species,at,"FEMALE",false,[],true),w.spawn(species,at+Vector2i.RIGHT,"FEMALE",false,[],true)]
	if ids.has(""): return []
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	for v in [a,b]:
		v.moves=[]; v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.nature="JOLLY"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	return [w,a,b]
func test_shift(species:String,element:String,ticks:int)->void:
	var cohort:=setup_pair(species)
	check(not cohort.is_empty(),"actual species "+species)
	if cohort.is_empty(): return
	var w:Model=cohort[0]; var a:Dictionary=cohort[1]; var b:Dictionary=cohort[2]
	var raw:Dictionary={"carrier":"self_space","mix":{element:100},"space":{"direction":"away","distance":64,"phase":ticks}}
	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p) and P.same_recipe(P.invention_graph(raw),p),"profile-only space graph "+species)
	if p.is_empty(): return
	var invalid:=raw.duplicate(true); invalid.space.distance=4096
	check(P.compile(invalid).is_empty(),"unbounded relocation refused")
	var wrong:=raw.duplicate(true); wrong.mix={"PSYCHIC":100}; wrong.space.phase=12
	check(P.compile(wrong).is_empty(),"psychic cannot claim phase immunity")
	var roots:=Cap.candidates(b).filter(func(x):return x.carrier in Cap.FORMS)
	var hold:Dictionary=roots[0].duplicate(true); hold.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	check(P.configure(w,a,p) and P.configure(w,b,hold),"actual generic configurations")
	var s:=start(w,a,b); check(not s.is_empty(),"native spar "+species)
	if s.is_empty(): return
	var copy:Model=null; var paid:Dictionary={}; var outcome:Dictionary={}
	var invisible:=false; var phase_hp:=int(a.hp)
	for i in range(150):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if paid.is_empty():
			var rows:=releases(w).filter(func(e):return e.uid==a.uid and e.data.move==Cap.SPACE)
			if not rows.is_empty():
				paid=rows[0].data; copy=clone(w)
				check(copy!=null,"active paid action restores")
		if Shift.phased(w,a):
			invisible=invisible or not RT.Cognition.visible(w,b,a)
			# Authoritative damage owner refuses ordinary contact even
			# before the geometry adapter. No HP mutation.
			check(not w.hit(b,a,1) and int(a.hp)==phase_hp,"phase prevents ordinary HP contact")
			phase_hp=int(a.hp)
		var rs:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==Cap.SPACE)
		if not rs.is_empty(): outcome=rs[0].data; break
	check(not paid.is_empty() and Stamina.valid_cost(paid,Cap.SPACE),"one native payment")
	check(not outcome.is_empty() and outcome.effect=="space" and outcome.rt.space.from!=outcome.rt.space.to,"real changed coordinates")
	if outcome.is_empty() or not outcome.rt.has("space"): print("SPACE_TRACE ",outcome); return
	check(not Shift.phased(w,a) and (ticks==0 or invisible),"finite phase and reappearance")
	check(int(a.skill_research.hits)==1 and int(a.skill_research.trials)==1,"measured research receipt")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact active/completed replay")
	var forged:=w.snapshot()
	for e in forged.events:
		if e.kind=="battle_action" and e.uid==a.uid and e.data.move==Cap.SPACE:
			e.data.rt.space.from[0]+=8; break
	var verifier:=clone(w)
	check(verifier!=null and not verifier.restore(forged),"forged relocation proof rejected")
	print("SPACE_RESULT ",species," ",outcome.rt.space)
func run()->void:
	test_shift("ABRA","PSYCHIC",0)
	test_shift("GASTLY","GHOST",18)
	print("SPACE_OPERATIONS ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
