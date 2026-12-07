extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func rest_fixture(w,a:Dictionary,b:Dictionary)->void:
	w.minute=ceili(float(maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0))))/1440.0)*1440+480
	for p in [a,b]:
		p.activity="rest"; p.energy=98.0; p.hunger=5.0; p.thirst=5.0; p.sleep_pressure=0.0; p.stress=0.0; p.entertainment=25.0; p.age=3000
		p.activity_saturation.exercise=0.0
		p.erase("rt_position"); p.erase("rt_walk"); p.erase("skill_clock")
	a.cell=w.xy(point(w)); b.cell=w.xy(point(w)+Vector2i.RIGHT)
func complete(w,s:Dictionary,a:Dictionary)->void:
	for i in range(1600):
		if not w.duels.has(s.id): break
		w.advance_realtime(Motor.DT)
		if a.skill_research.hits>=P.MASTERY_HITS: break
	if w.duels.has(s.id): Combat.finish(w,s.id,"interrupted")
func run()->void:
	var w:=fixture(); var duo:=pair(w,0.0,0.0); var a:Dictionary=duo[0]; var b:Dictionary=duo[1]
	var parent:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	for p in duo:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); p.merge(u.state,true)
		p.age=3000; p.entertainment=25.0; p.activity_saturation.exercise=0.0
		check(P.configure(w,p,parent if p.uid==a.uid else hold),"learned seed technique")
	check(P.configure_chain(w,b,{"mode":"sequence","steps":[{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")},{"when":"always","recipe":P.native_recipe(w,"STRINGSHOT")}]}),"opponent uses real non-damaging native chain")
	for round in range(3):
		if a.skill_research.hits>=P.MASTERY_HITS: break
		if round>0: rest_fixture(w,a,b)
		var s:=start(w,a,b); check(not s.is_empty(),"actual seed practice")
		if s.is_empty(): break
		complete(w,s,a)
	check(a.skill_research.hits>=P.MASTERY_HITS and P.equip(w,a,true),"seed mastered by actual paid effects")
	if not a.skill_research.equipped: quit(1); return
	rest_fixture(w,a,b)
	print("INVITE_GATE ",w.minute," eligibility=",Combat.eligible(w,a),"/",Combat.eligible(w,b)," courage=",RT.Traits.traits(a).courage,"/",RT.Traits.traits(b).courage," curiosity=",RT.Traits.curiosity(a),"/",RT.Traits.curiosity(b)," wants=",P.wants_research(w,a),"/",P.wants_research(w,b)," hp=",a.hp,"/",b.hp," status=",a.status,"/",b.status," relation=",a.relationships.get(b.uid,{}),"/",b.relationships.get(a.uid,{})," venue=",Combat.venue(w,a,b))
	var expected:=P.next_candidate(w,a)
	check(expected.get("delivery",{}).get("mode")=="attach" and P.knows(w,a,expected),"structural next candidate uses learned components")
	Combat.tick(w)
	var id:=w.duel_of(a.uid)
	check(id!="" and P.same_recipe(a.skill_research.recipe,expected) and a.skill_research.hits==0 and not a.skill_research.equipped,"ordinary invitation selects novel delivery with zero inherited mastery")
	if id=="": quit(1); return
	var s:Dictionary=w.duels[id]
	complete(w,s,a)
	for round in range(3):
		if a.skill_research.hits>=P.MASTERY_HITS: break
		rest_fixture(w,a,b); Combat.tick(w)
		id=w.duel_of(a.uid)
		if id=="": break
		complete(w,w.duels[id],a)
	print("AUTONOMOUS ",a.skill_research)
	check(a.skill_research.hits>=P.MASTERY_HITS and a.skill_research.trials>=P.MASTERY_HITS,"new delivery earns mastery through real autonomous bouts")
	var actual:=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.get("rt",{}).get("carrier",{}).has("attachment") and e.data.get("effect")=="speed")
	check(not actual.is_empty(),"actual repeated attachment applies binding")
	if a.skill_research.hits>=P.MASTERY_HITS:
		rest_fixture(w,a,b); Combat.tick(w)
		check(a.skill_research.equipped,"ordinary scheduler equips only after mastery")
	check(clone(w)!=null,"discovery, journal and mastery restore")
	print("SKILL108_AUTONOMOUS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
