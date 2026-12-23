extends "res://tools/qa_partner_growth_dec13.gd"
func next_result(w,s:Dictionary,a:Dictionary,serial:int)->Dictionary:
	for i in range(200):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.serial>serial and e.data.move=="TACKLE":return e.data
	return {}
func run()->void:
	var w:=fresh();var p:=point(w)
	var b:=make(w,p,"SNORLAX","THICKFAT","TACKLE")
	var a:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","IMMUNITY","TACKLE")
	if a.is_empty() or b.is_empty():quit(2);return
	prepare(w,b,"resolve",3);w.individual.update_level(b,35);b.hp=Vitals.maximum(b)
	var s:=duel(w,b,a)
	if s.is_empty():print("BOUT_REJECT ",w.events.slice(-4));quit(3);return
	RT.Command.bind_direct(w,a.uid)
	RT.Command.issue(w,w.Trainer.PLAYER,w.pos(b.cell),b.uid,"tactic","defend")
	var serial:=0
	for i in range(3):
		ready(w,s,a)
		var issued:=RT.Command.issue_direct(w,a.uid,"move","TACKLE",b.uid)
		print("ISSUE ",issued)
		var d:=next_result(w,s,a,serial)
		print("PROTECTION ",i," ",JSON.stringify(d))
		if d.is_empty():check(false,"native contact");break
		serial=int(d.serial)
		if i==0:check(d.damage>0,"initial physical strike")
		elif i==1:check(d.damage==0 and d.rt.has("partner_guard"),"same attacker repeated strike guarded")
		else:check(d.damage>0 and not d.rt.has("partner_guard"),"one use only")
	check(Partner.legacy_identity(w,b)=="","no exclusive identity granted")
	check(clone(w)!=null,"native protection receipt round trip")
	print("PROTECTION_RESULT ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
