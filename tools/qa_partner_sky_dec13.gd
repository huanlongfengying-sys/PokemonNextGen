extends "res://tools/qa_partner_growth_dec13.gd"
func case_run(trained:bool)->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"SNORLAX","THICKFAT","HYPERBEAM")
	var b:=make(w,p+Vector2i.RIGHT*2,"RHYDON","ROCKHEAD","MUDSLAP")
	if a.is_empty() or b.is_empty():check(false,"placement");return
	learn(a,w,"TACKLE")
	prepare(w,a,"resolve" if trained else "company",3)
	w.individual.update_level(b,35);b.hp=Vitals.maximum(b)
	var s:=duel(w,a,b)
	check(not s.is_empty(),"native recovery bout "+str(trained))
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"tactic","defend")
	check(RT.Command.issue(w,w.Trainer.PLAYER,w.pos(a.cell),a.uid,"move","HYPERBEAM",b.uid).ok,"paid beam order")
	var d:=result_for(w,s,a,"HYPERBEAM")
	check(not d.is_empty() and d.damage>0 and b.hp>0 and Stamina.recharging(a),"actual beam contact and recharge")
	if d.is_empty() or b.hp<=0:return
	var order:=RT.Command.issue_direct(w,b.uid,"move","MUDSLAP",a.uid)
	print("SKY_ORDER ",order)
	check(order.ok,"paid ground move order")
	for i in range(240):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.uid==b.uid and e.data.move=="MUDSLAP"):break
	var rows:Array=results(w).filter(func(e):return e.uid==b.uid and e.data.move=="MUDSLAP")
	print("SKY_RESULT ",trained," ",JSON.stringify(rows))
	check(not rows.is_empty() and (rows.back().data.rt.get("partner_guard",{}).get("kind")=="sky" and rows.back().data.damage==0 if trained else rows.back().data.damage>0),"actual recovery guard contrast")
	var c:=clone(w)
	if c==null:
		diagnostics(w)
		print("GUARD_VALID ",Partner.valid_soft_guard(w,rows.back().data)," TACTICS ",Partner.valid_tactics(s,s.rt.motors[a.uid])," MOTOR ",JSON.stringify(s.rt.motors[a.uid].get("partner_tactics_used",{})))
	check(c!=null,"recovery guard restore")
func run()->void:
	case_run(true);case_run(false)
	print("SKY_QA ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
