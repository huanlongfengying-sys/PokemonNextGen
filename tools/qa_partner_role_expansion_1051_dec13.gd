extends "res://tools/qa_partner_growth_dec13.gd"

# Controlled native encounter, never written into the natural Abra journal.
func rescue_case(trained:bool)->Dictionary:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","IMMUNITY","TACKLE")
	var c:=make(w,p+Vector2i(3,1),"CATERPIE","SHIELDDUST","TACKLE")
	if [a,b,c].any(func(x):return x.is_empty()):return {}
	learn(a,w,"STRINGSHOT")
	prepare(w,a,"rescue" if trained else "company",3)
	var owner:String=w.Trainer.PLAYER
	w.Trainer.bind(w,c,owner,"POKEBALL",false)
	c.hp=maxi(1,floori(Vitals.maximum(c)*0.35))
	a.direction=6;b.direction=2;c.direction=6
	var s:=native_group(w,a,b,c)
	if s.is_empty():return {}
	RT.Command.bind_direct(w,b.uid)
	RT.Command.issue(w,owner,w.pos(a.cell),a.uid,"tactic","defend")
	RT.Command.issue(w,owner,w.pos(c.cell),c.uid,"tactic","defend")
	var requested:=RT.Command.issue_direct(w,b.uid,"move","TACKLE",c.uid)
	var P=RT.Program
	var sample:Dictionary={};var choice:Dictionary={}
	for i in range(240):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		if s.rt.motors[b.uid].phase in ["windup","dash"] and s.rt.motors[b.uid].opponent==c.uid:
			sample=P.Operations.decision_sample(w,s,a,P,Partner.combat_specialties(w,a))
			choice=P.autonomous_native(w,s,a)
			if s.rt.motors[a.uid].phase=="ready":break
	var started:=RT.Command.issue(w,owner,w.pos(a.cell),a.uid,"tactic","auto")
	var proof:Dictionary={}
	for i in range(480):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.target==b.uid and e.data.rt.reason=="contact":proof=e.data;break
		if not proof.is_empty():break
	var out:Dictionary={"trained":trained,"request":requested,"auto":started,"sample":sample,"choice":choice,"proof":proof,"releases":releases(w).map(func(e):return [e.uid,e.data.move,e.data.get("target","")]),"restore":clone(w)!=null}
	print("RESCUE_ROLE ",JSON.stringify(out))
	return out

func research_case()->void:
	var w:=fresh();var p:=point(w)
	var a:=make(w,p,"GROWLITHE","INTIMIDATE","BITE")
	var b:=make(w,p+Vector2i.RIGHT*2,"SNORLAX","IMMUNITY","TACKLE")
	if a.is_empty() or b.is_empty():check(false,"research fixture placement");return
	learn(a,w,"EMBER")
	var P=RT.Program
	var raw:Dictionary={"base":"CAPABILITY_CAST","carrier":"line","mix":{"FIRE":100},"payload":[{"kind":"damage","share":100}]}
	check(P.configure(w,a,raw,"grammar"),"legal independent fire recipe")
	if not a.has("skill_research"):return
	w.individual.update_level(b,40);b.hp=Vitals.maximum(b)
	var s:=duel(w,a,b)
	check(not s.is_empty(),"actual research spar")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	for i in range(1800):
		if not w.duels.has(s.id) or a.skill_research.hits>=P.MASTERY_HITS:break
		w.advance_realtime(Motor.DT)
	var row:Dictionary=a.skill_research
	print("RESEARCH_TRIAL ",JSON.stringify(row))
	check(row.hits>=P.MASTERY_HITS,"mastery from actual paid opponent contacts")
	if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
	if row.hits<P.MASTERY_HITS:return
	check(P.equip(w,a,true),"equip earned capability")
	var c:=make(w,w.pos(a.cell)+Vector2i.DOWN*2,"GROWLITHE","FLASHFIRE","EMBER")
	if c.is_empty():check(false,"immune opponent placement");return
	# Explicit controlled post-rest initial conditions for the comparison.
	# The acquired mastery and its receipts are not altered.
	w.minute=maxi(w.minute,int(a.get("spar_retry",0)))
	Stamina.advance_clock(a,600)
	a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0
	s=duel(w,a,c)
	check(not s.is_empty(),"actual immune-target bout")
	if s.is_empty():return
	RT.Command.bind_direct(w,c.uid)
	var choice:=P.selected(w,s,a)
	print("MASTERY_CHOICE ",JSON.stringify({"choice":choice,"custom":row.recipe,"utility":P.decision_damage(w,a,c,row.recipe)}))
	check(choice.get("base","")=="BITE","mastered fire does not override legal nonimmune action")
	var receipt:=result_for(w,s,a,"BITE",900)
	check(not receipt.is_empty() and receipt.damage>0 and Stamina.valid_cost(receipt,receipt.move),"autonomous selected action physically hits and pays")
	check(clone(w)!=null,"combined research and native combat save")

func run()->void:
	research_case()
	var learned:=rescue_case(true);var ordinary:=rescue_case(false)
	check(not learned.is_empty() and learned.get("sample",{}).get("ally_danger",0)==1,"actual threatening foe and wounded ally sensed")
	check(learned.get("choice",{}).get("base","")=="STRINGSHOT" and ordinary.get("choice",{}).get("base","")!="STRINGSHOT","earned rescue role changes independent action choice")
	check(learned.get("proof",{}).get("move","")=="STRINGSHOT" and Stamina.valid_cost(learned.proof,"STRINGSHOT"),"autonomous rescue binding contact paid")
	check(learned.get("restore",false) and ordinary.get("restore",false),"both group histories restore")
	print("ROLE_EXPANSION ",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
