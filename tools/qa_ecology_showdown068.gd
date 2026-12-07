extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const S=preload("res://runtime/ecology/ecology_skill_secondary.gd")
func run()->void:
	check(S.NATIVE.size()==165 and S.rule("CONFUSION").chance==10 and S.rule("PSYBEAM").chance==10,"pinned upstream data imported")
	check(S.rule("ELECTROWEB").is_empty(),"existing net not double-debuffed")
	check(S.confusion_damage(50,100,100,100)==19 and S.confusion_damage(50,100,100,85)==16,"native confusion damage scalar port")
	var applied:=false; var self_hit:=false; var replay:=false; var forged:=false
	for seed in range(1,65):
		var w:=fixture(); var actors:=pair(w); w.rng.seed=seed
		for a in actors:
			a.contest.smart=255; a.iv.SPECIAL_DEFENSE=31; a.ev.SPECIAL_DEFENSE=252; a.iv.DEFENSE=31; a.ev.DEFENSE=252
			var u=w.individual.unit(a); u.learn_move("CONFUSION"); a.merge(u.state,true)
			if not P.configure(w,a,{"base":"CONFUSION","carrier":"ball","mix":{"PSYCHIC":100}}): continue
		var s:=start(w,actors[0],actors[1])
		if s.is_empty(): continue
		var copy:Model=null; var saw:=false; var checked:=false
		for i in range(1200):
			w.advance_realtime(Motor.DT)
			if copy!=null: copy.advance_realtime(Motor.DT)
			elif not saw and w.duels.has(s.id) and s.rt.motors.values().any(func(m):return m.has("confusion_remaining")):
				saw=true; applied=true; copy=clone(w)
			var attempts:=w.events.filter(func(e):return e.kind=="skill_confusion_attempt" and e.data.has("amount"))
			if not checked and not attempts.is_empty():
				checked=true; self_hit=true
				var e:Dictionary=attempts[0]
				var no_release:bool=not releases(w).any(func(r):return r.uid==e.uid and r.data.tick==e.data.tick and r.data.session==s.id)
				check(no_release and e.data.hp_after<e.data.hp_before and S.valid_attempt(e.data),"self-hit changes canonical HP without paying or releasing move")
				var bad:=w.snapshot()
				for row in bad.events:
					if row.kind=="skill_confusion_attempt" and row.data.has("amount"): row.data.amount+=1; break
				var verify:=clone(w); forged=verify!=null and not verify.restore(bad)
			if not w.duels.has(s.id): break
		if copy!=null: replay=replay or norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null
		if applied and self_hit and replay and forged: break
	check(applied,"native 10% confusion applied by actual projectile")
	check(self_hit,"actual confused release attempt")
	check(replay,"active confusion exact replay")
	check(forged,"forged self-hit amount refused")
	print("SHOWDOWN068_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
