extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
func run()->void:
	var w:=fixture(); var p:=point(w)
	var uid:=w.spawn("WEEDLE",p,"FEMALE",false,[],true)
	var bid:=w.spawn("WEEDLE",p+Vector2i.RIGHT,"MALE",false,[],true)
	check(uid!="" and bid!="","new species admitted from data")
	if uid=="" or bid=="": quit(1); return
	var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[bid]
	for v in [a,b]:
		v.size_value=0.5; v.activity="rest"; v.hunger=5.0; v.thirst=5.0; v.energy=98.0; v.entertainment=45.0; v.social=25.0; v.stress=0.0; v.nature="JOLLY"; v.contest.smart=255
	a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(Body.collision_volume(a)==Vector3(13,11,13) and Profiles.has_part(a,"mouth") and not Profiles.has_part(a,"wing"),"declared measured anatomy")
	check("BUG" in P.energy_types(w,a) and "POISON" in P.energy_types(w,a),"innate energy inherited")
	check(a.moves.any(func(m):return m.id=="POISONSTING") and a.moves.any(func(m):return m.id=="STRINGSHOT"),"actual imported learned slots")
	var recipe={"base":"POISONSTING","carrier":"net","mix":{"POISON":100}}
	check(P.compile(P.graph_for(recipe))==recipe and P.knows(w,a,recipe),"learned transferable net shape")
	check(not P.knows(w,a,{"base":"POISONSTING","carrier":"ball","mix":{"POISON":100}}),"unlearned carrier denied")
	check(not P.knows(w,a,{"base":"POISONSTING","carrier":"net","mix":{"FIRE":100}}),"undeclared energy denied")
	check(P.configure(w,a,recipe),"real composed skill configured")
	check(clone(w)!=null,"new native individual save restore")
	var s:=start(w,a,b); check(not s.is_empty(),"new species real duel")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false
	for i in range(1400):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not attempted and releases(w).any(func(e):return e.uid==uid and e.data.move=="POISONSTING"):
			attempted=true; copy=clone(w)
		if not w.duels.has(s.id): break
	var landed:=results(w).filter(func(e):return e.uid==uid and e.data.move=="POISONSTING" and e.data.damage>0 and e.data.rt.get("carrier",{}).get("shape")=="net")
	check(not landed.is_empty(),"composed poison net actually hits HP")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"composed release deterministic restore")
	var before:String=a.uid
	check(w.evolve(a,"KAKUNA",7) and a.uid==before and Profiles.stage(a,"pupa"),"native evolution same individual")
	check(w.evolve(a,"BEEDRILL",10) and a.uid==before and Profiles.flies(a) and Profiles.has_part(a,"wing"),"adult inherits flight anatomy")
	check(clone(w)!=null,"evolved new species save restore")
	print("CAP071_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
