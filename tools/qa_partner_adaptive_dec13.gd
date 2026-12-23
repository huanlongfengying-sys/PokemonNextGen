extends "res://tools/qa_partner_growth_dec13.gd"
func crisis_case()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"CHANSEY","NATURALCURE","SOFTBOILED")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","THICKFAT","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"placement");return
	learn(a,w,"TACKLE")
	a.nature="TIMID"
	prepare(w,a,"care",3);prepare(w,a,"resolve",1)
	var s:=duel(w,a,b)
	check(not s.is_empty(),"native crisis encounter")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	var owner:String=w.Trainer.PLAYER
	var history:Dictionary=a.partner_story.duplicate(true)
	var before:float=Vitals.percent(a)
	Vitals.change(a,54.0-before)
	var trained:=RT.Program.autonomous_native(w,s,a)
	a.partner_story={}
	var ordinary:=RT.Program.autonomous_native(w,s,a)
	a.partner_story=history
	print("CRISIS_SELECTION ",JSON.stringify({"hp":Vitals.percent(a),"trained":trained,"ordinary":ordinary,"specialties":Partner.specialties(a,owner)}))
	check(trained.get("base","")=="SOFTBOILED" and ordinary.get("base","")!="SOFTBOILED","same body history changes actual AI selection")
	for i in range(360):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.uid==a.uid and e.data.move=="SOFTBOILED" and e.data.effect=="heal"):break
	check(Vitals.percent(a)>54.0 and results(w).any(func(e):return e.uid==a.uid and e.data.move=="SOFTBOILED" and e.data.effect=="heal"),"autonomous paid recovery")
	if w.duels.has(s.id):
		Vitals.change(a,10.0-Vitals.percent(a));a.energy=30.0
		var r:=RT.Command.issue(w,owner,w.pos(a.cell),a.uid,"move","TACKLE",b.uid)
		check(not r.ok and r.reason=="refused","high trust does not override severe risk")
	check(clone(w)!=null,"native recovery and experience restore")
func run()->void:
	crisis_case()
	print("PARTNER_ADAPTIVE ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
