extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var duo:=pair(w,0.0,0.0); var a:Dictionary=duo[0]; var b:Dictionary=duo[1]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"multi":true,"split":[{"angle":0,"share":50,"vm":[{"op":"track","rate":5}]},{"angle":5,"share":50,"vm":[{"op":"track","rate":10}]}],"payload":[{"kind":"damage","share":50},{"kind":"bind","share":50,"technique":"STRINGSHOT"}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in duo:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); u.learn_move("STRINGSHOT"); p.merge(u.state,true)
		check(P.configure(w,p,recipe if p.uid==a.uid else hold),"known practice recipe")
	# Every mastery receipt comes from a real paid legal cast.
	for round in range(3):
		if a.skill_research.hits>=P.MASTERY_HITS: break
		if round>0:
			# Between isolated test bouts, advance fixture to legal rest and
			# placement. No mastery, damage, or skill receipts are injected.
			w.minute=maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0)))+5
			for p in duo:
				p.activity="rest"; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.sleep_pressure=0.0; p.stress=0.0
				p.hp=RT.Vitals.maximum(p); p.hp_residual=0.0
				p.erase("rt_position"); p.erase("rt_walk"); p.erase("skill_clock"); p.erase("wound"); p.erase("bleeding")
			a.cell=w.xy(point(w)); b.cell=w.xy(point(w)+Vector2i.RIGHT)
		var s:=start(w,a,b)
		check(not s.is_empty(),"actual eligible practice bout")
		if s.is_empty(): break
		for i in range(1600):
			w.advance_realtime(Motor.DT)
			if not w.duels.has(s.id) or a.skill_research.hits>=P.MASTERY_HITS: break
		if w.duels.has(s.id): Combat.finish(w,s.id,"interrupted")
		print("PRACTICE ",a.skill_research)
	check(a.skill_research.hits>=P.MASTERY_HITS and P.equip(w,a,true),"three actual successful cast receipts enable mastery")
	if not a.skill_research.equipped: quit(1); return
	# Isolated hostile fixture: legal placement, needs and already elapsed
	# practice cooldown; the actual hostile contact journal admits it.
	w.minute=maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0)))+5
	for p in duo:
		p.activity="rest"; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.sleep_pressure=0.0; p.stress=0.0; p.hp=RT.Vitals.maximum(p); p.hp_residual=0.0
		p.erase("rt_position"); p.erase("rt_walk"); p.erase("skill_clock"); p.erase("wound"); p.erase("bleeding")
	a.cell=w.xy(point(w)); b.cell=w.xy(point(w)+Vector2i.RIGHT)
	var c:=add_actor(w,point(w)+Vector2i.RIGHT+Vector2i.DOWN,0.0)
	var ids:Array=[a.uid,b.uid,c.uid]
	check(not RT.Group.start_hostile(w,ids),"no unsupported group admission")
	check(w.hit(b,a,1,false,{"hostile":true}) and w.hit(c,b,1,false,{"hostile":true}),"real hostility evidence")
	check(RT.Group.start_hostile(w,ids),"actual hostile connected group")
	var id:=w.duel_of(a.uid)
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	check(not RT.Group.opposing(s,a.uid,c.uid) and P.composite_intent(w,s,a,recipe) and not P.composite_intent(w,s,b,hold),"mastered allowed, neutral and trial-only excluded")
	var target:Dictionary=w.animals[s.rt.motors[a.uid].opponent]
	RT.face(a,Motor.point(target)-Motor.point(a))
	check(RT.arm(w,s,a,target),"mastered composite in real hostile motor")
	var entertainment:float=a.entertainment
	var copy:Model=null; var terminal:Dictionary={}
	for i in range(600):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if copy==null and not m.attack.is_empty():
			copy=clone(w); check(copy!=null,"actual mastered hostile pending restores")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.session==id and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(not terminal.is_empty() and not terminal.get("rt",{}).get("branch_rows",[]).is_empty(),"hostile actual composite contact")
	if not terminal.is_empty():
		print("HOSTILE_COMPOSITE ",terminal)
		check(terminal.rt.branch_rows.all(func(x):return x.target==b.uid and x.target!=c.uid),"all effects confined to verified opponent")
		check(a.entertainment<=entertainment and w.totals.get("spar_completed",0)>=0,"hostile cast gives no spar entertainment")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"hostile composite exact replay")
	print("SKILL107_HOSTILE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
