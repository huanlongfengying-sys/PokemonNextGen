extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var yes:=0; var no:=0
	for seed in range(1,25):
		var outcome:=attempt(seed,yes==0)
		if outcome==1: yes+=1
		elif outcome==0: no+=1
		if yes>0 and no>0: break
	check(yes>0 and no>0,"actual paid Discharge shows both random outcomes")
	print("PARALYSIS060_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func attempt(seed:int,verify:bool)->int:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	w.rng.seed=seed
	for p in actors:
		p.contest.smart=255; p.iv.DEFENSE=31; p.ev.DEFENSE=252; p.iv.SPECIAL_DEFENSE=31; p.ev.SPECIAL_DEFENSE=252
	var u=w.individual.unit(a); u.learn_move("DISCHARGE"); a.merge(u.state,true)
	if not P.configure(w,a,{"base":"DISCHARGE","carrier":"area","mix":{"ELECTRIC":100}}): return -1
	var s:=start(w,a,b)
	if s.is_empty(): return -1
	for i in range(500):
		w.advance_realtime(Motor.DT)
		var rows:=w.events.filter(func(e):return e.kind=="skill_paralysis")
		if rows.is_empty():
			if not w.duels.has(s.id): break
			continue
		var d:Dictionary=rows[0].data
		if not d.applied: return 0
		if verify:
			var victim:Dictionary=w.animals[rows[0].uid]
			check(victim.status=="PARALYSIS" and victim.status_turns==6,"existing status owner receives six biological ticks")
			var normal:=victim.duplicate(true); normal.status="NONE"; normal.status_turns=0
			check(is_equal_approx(Motor.actor_speed(w,victim,2.0)*2.0,Motor.actor_speed(w,normal,2.0)) and is_equal_approx(Motor.locomotion_speed(w,victim,"crawl")*2.0,Motor.locomotion_speed(w,normal,"crawl")),"actual combat and life motor speed halved")
			var saved:=clone(w)
			check(saved!=null,"status and real hit receipt restore")
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="skill_paralysis": e.data.hit+=100; break
			var verified:=clone(w)
			check(verified!=null and not verified.restore(bad),"forged hit link rejected")
			for j in range(320):
				w.advance_realtime(Motor.DT)
				if saved!=null: saved.advance_realtime(Motor.DT)
			check(saved!=null and norm(saved.snapshot())==norm(w.snapshot()),"canonical status expiry and battle replay deterministic")
			check(w.events.any(func(e):return e.kind=="skill_paralysis_recovered" and e.uid==victim.uid) or victim.hp==0,"actual biological countdown or KO clears status")
			check(clone(w)!=null,"post-status state restores")
		return 1
	return -1