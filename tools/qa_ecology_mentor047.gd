extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0)
	var mentor:Dictionary=actors[0]; var student:Dictionary=actors[1]
	var recipe={"base":"ELECTROWEB","carrier":"net","mix":{"BUG":100}}
	var unit=w.individual.unit(mentor); unit.learn_move("ELECTROWEB"); mentor.merge(unit.state,true)
	check(P.configure(w,mentor,recipe),"teacher starts with actual known base")
	check(not P.learn_from_mentor(w,student),"no demonstration cannot transfer")
	check(P.can_learn_base(w,student,"ELECTROWEB") and not P.can_learn_base(w,student,"SHADOWBALL"),"native tutor compatibility gates learning")
	var sessions:=0
	for bout in range(12):
		# Explicit isolated fixture setup between bouts only; not a product
		# recovery path and not artificial experience or receipts.
		for a in actors:
			a.hp=w.individual.stats(a).HP; a.hp_residual=0.0; a.energy=100.0; a.hunger=5.0; a.thirst=5.0
			a.activity="rest"; a.stress=0.0; a.sleep_pressure=0.0; a.entertainment=25.0
			a.bleeding=0.0; a.wound=0.0; a.impact_pain=0.0; a.infection_load=0.0
			a.spar_retry=w.minute; a.erase("ko_recover_at"); a.erase("skill_clock"); a.erase("rt_position")
			a.cell=w.xy(point(w)+(Vector2i.RIGHT if a.uid==student.uid else Vector2i.ZERO))
			a.direction=6 if a.uid==mentor.uid else 4
		if mentor.skill_research.hits>=P.MASTERY_HITS: P.equip(w,mentor,true)
		if not P.mentor_offer(w,student).is_empty(): break
		var s:=start(w,mentor,student)
		if s.is_empty(): continue
		for i in range(1600):
			w.advance_realtime(Motor.DT)
			if not w.duels.has(s.id): break
		if not w.duels.has(s.id): sessions+=1
		w.minute+=720
	check(sessions>=2 and mentor.skill_research.hits>=P.MASTERY_HITS,"teacher mastery from actual practice across bouts")
	var offer:=P.mentor_offer(w,student)
	check(not offer.is_empty() and offer.sessions.size()>=2,"actual student demonstrations across distinct sessions")
	if not offer.is_empty():
		check(P.learn_from_mentor(w,student),"student learns compatible base and recipe")
		check(student.moves.any(func(m):return m.id=="ELECTROWEB") and student.skill_research.hits==0 and not student.skill_research.equipped,"no mastery or equip copied")
		check(clone(w)!=null,"mentored recipe and move persist")
	print("MENTOR047_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)