extends "res://tools/qa_partner_growth_dec13.gd"
func trial(water_angle:int)->void:
	var w:=fresh();w.minute=60;var p:=point(w)
	var a:=make(w,p,"SLOWPOKE","OBLIVIOUS","WATERGUN")
	var b:=make(w,p+Vector2i.RIGHT*2,"PARAS","DRYSKIN","SCRATCH")
	if a.is_empty() or b.is_empty():check(false,"placement");return
	var P=RT.Program
	var raw={"carrier":"compound","mix":{"PSYCHIC":50,"WATER":50},"split":[{"carrier":"line","angle":0,"share":50,"mix":{"PSYCHIC":100}},{"carrier":"line","angle":water_angle,"share":50,"mix":{"WATER":100}}]}
	var recipe:=P.compile(raw)
	check(not recipe.is_empty() and P.configure(w,a,recipe),"legal mixed compound")
	if recipe.is_empty():return
	var s:=duel(w,a,b)
	check(not s.is_empty(),"accepted native bout")
	if s.is_empty():return
	RT.Command.bind_direct(w,b.uid)
	b.hp=maxi(1,floori(Vitals.maximum(b)*0.5));b.hp_residual=0.0
	var partials:Array=[];var final:Dictionary={}
	for i in range(650):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==recipe.base and e.data.rt.has("branch_rows"))
		if not found.is_empty():final=found[0].data;break
	for e in results(w):
		if e.uid==a.uid and e.data.rt.get("branch_partial",false):partials.append(e.data)
	var heals:=w.recent_events("ability_element_heal")
	print("BRANCH_ABSORB ",JSON.stringify({"angle":water_angle,"partials":partials,"heals":heals,"final":final}))
	var water_hits:=partials.filter(func(d):return P.Capability.compound_leaf(d.program,int(P.Branch.contact(d.rt).branch)).mix.has("WATER"))
	var psychic_hits:=partials.filter(func(d):return P.Capability.compound_leaf(d.program,int(P.Branch.contact(d.rt).branch)).mix.has("PSYCHIC"))
	check(not psychic_hits.is_empty() and psychic_hits[0].damage>0,"psychic branch real damage")
	check(heals.size()==mini(1,water_hits.size()),"absorption only on actual water lane")
	if water_angle==0:check(not water_hits.is_empty(),"water lane actual contact")
	else:check(water_hits.is_empty(),"missed water lane cannot heal")
	check(not final.is_empty() and Stamina.valid_cost(final,final.move),"one paid compound cast")
	check(clone(w)!=null,"compound absorption restore")
func run()->void:
	trial(90);trial(0)
	print("BRANCH_ABSORB_RESULT ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
