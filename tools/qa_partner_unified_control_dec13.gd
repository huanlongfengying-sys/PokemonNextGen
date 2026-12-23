extends "res://tools/qa_partner_growth_dec13.gd"
# Controlled history contrast; the actual net, movement, contact, payment
# and settlement are native, never injected. Separate from natural QA.
func run()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"CATERPIE","SHIELDDUST","STRINGSHOT")
	var b:=make(w,p+Vector2i.RIGHT*3,"SNORLAX","THICKFAT","TACKLE")
	if a.is_empty() or b.is_empty():quit(2);return
	learn(a,w,"TACKLE")
	prepare(w,a,"training",10)
	var s:=duel(w,a,b)
	check(not s.is_empty(),"native controlled encounter")
	if s.is_empty():quit(1);return
	RT.Command.bind_direct(w,b.uid)
	var P=RT.Program
	var history:Dictionary=a.partner_story.duplicate(true)
	var trained:=P.autonomous_native(w,s,a)
	a.partner_story={}
	var ordinary:=P.autonomous_native(w,s,a)
	a.partner_story=history
	print("UNIFIED_CHOICE ",JSON.stringify({"trained":trained,"ordinary":ordinary,"sample":P.Operations.decision_sample(w,s,a,P,Partner.combat_specialties(w,a)),"traits":Partner.combat_specialties(w,a)}))
	check(trained.get("base")=="STRINGSHOT" and ordinary.get("base")!="STRINGSHOT","control selected by experience and legal available contact")
	var net:Dictionary={};var hit:Dictionary={}
	for i in range(1000):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid!=a.uid:continue
			if e.data.move=="STRINGSHOT" and e.data.rt.get("net_until",0)>e.data.rt.tick:net=e.data
			if not net.is_empty() and e.data.move=="TACKLE" and e.data.damage>0 and e.data.serial>net.serial:hit=e.data;break
		if not hit.is_empty():break
	print("UNIFIED_EXECUTION ",JSON.stringify({"net":net,"hit":hit,"releases":releases(w).map(func(e):return [e.uid,e.data.move,e.data.tick])}))
	check(not net.is_empty() and not hit.is_empty(),"actual autonomous net then contact damage")
	if not hit.is_empty():check(Stamina.valid_cost(hit,hit.move) and hit.target==b.uid,"existing payment and target receipt")
	check(clone(w)!=null,"native battle snapshot restore")
	print("UNIFIED_RESULT ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
