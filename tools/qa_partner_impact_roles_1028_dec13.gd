extends "res://tools/qa_partner_growth_dec13.gd"
func trial(angle:int)->void:
	var w:=fresh();w.minute=720;var p:=point(w)
	var a:=make(w,p,"GROWLITHE","INTIMIDATE","BITE")
	var b:=make(w,p+Vector2i.RIGHT*2,"GROWLITHE","JUSTIFIED","BITE")
	if a.is_empty() or b.is_empty():check(false,"placement");return
	var P=RT.Program
	var raw={"carrier":"compound","mix":{"FIRE":50,"DARK":50},"split":[{"carrier":"line","angle":0,"share":50,"mix":{"FIRE":100}},{"carrier":"line","angle":angle,"share":50,"mix":{"DARK":100}}]}
	var recipe:=P.compile(raw)
	if not check_recipe(w,a,recipe):return
	var s:=duel(w,a,b)
	check(not s.is_empty(),"accepted native bout")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	var final:Dictionary={}
	for i in range(650):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==recipe.base and e.data.rt.has("branch_rows"))
		if not found.is_empty():final=found[0].data;break
	var actual:=w.recent_events("hit").filter(func(e):return e.uid==b.uid and e.data.attacker==a.uid and e.data.get("program",{}).get("carrier")=="compound")
	var dark_hits:=actual.filter(func(e):return P.AbilityEffects.impact_recipe(w,e.data.program,e.data.rt).mix.has("DARK"))
	var normal_hits:=actual.filter(func(e):return P.AbilityEffects.impact_recipe(w,e.data.program,e.data.rt).mix.has("FIRE"))
	var gains:=w.recent_events("ability_stage").filter(func(e):return e.uid==b.uid and e.data.ability=="JUSTIFIED")
	print("IMPACT_ROLE ",JSON.stringify({"angle":angle,"normal":normal_hits.size(),"dark":dark_hits.size(),"stage_gains":gains,"final":final}))
	check(normal_hits.size()==1,"fire damage lane genuinely hits")
	check(dark_hits.size()==int(angle==0) and gains.size()==dark_hits.size(),"only delivered dark energy triggers Justified")
	check(not final.is_empty() and Stamina.valid_cost(final,final.move),"one paid cast")
	check(clone(w)!=null,"impact receipts survive load")
func check_recipe(w,a:Dictionary,p:Dictionary)->bool:
	var okay:=not p.is_empty() and RT.Program.knows(w,a,p) and RT.Program.configure(w,a,p)
	check(okay,"legal innate compound")
	return okay
func run()->void:
	trial(90);trial(0)
	print("IMPACT_ROLE_RESULT ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
