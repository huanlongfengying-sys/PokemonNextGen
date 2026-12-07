extends "res://tools/qa_ecology_space_operations.gd"
func run()->void:
	var duo:=setup_pair("GASTLY"); var w:Model=duo[0]; var a:Dictionary=duo[1]; var b:Dictionary=duo[2]
	var p:=P.compile({"carrier":"self_space","mix":{"GHOST":100},"space":{"direction":"away","distance":64,"phase":48}})
	var projectile:Dictionary=Cap.candidates(b).filter(func(x):return x.carrier in Cap.FORMS)[0].duplicate(true)
	check(P.configure(w,a,p) and P.configure(w,b,projectile),"phase against actual offensive cast")
	var rng:=RandomNumberGenerator.new(); rng.seed=42421
	var generated:Dictionary={}; var before:=norm(w.snapshot())
	for i in range(100):
		var q:=P.GrammarResearch.build_any(rng,w,a,P,16,[])
		if q.get("carrier")=="self_space" and P.knows(w,a,q): generated[P.recipe_key(q)]=true
	check(generated.size()>=2 and norm(w.snapshot())==before,"random grammar generates distinct legal space operations without mutation")
	print("SPACE_GENERATED ",generated.size())
	var s:=start(w,a,b); check(not s.is_empty(),"real phase spar")
	if s.is_empty(): quit(1); return
	var crossed:=false; var paid:=false; var phase_seen:=false; var hp:=int(a.hp)
	for i in range(150):
		w.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if Shift.phased(w,a):
			phase_seen=true
			var m:Dictionary=s.rt.motors[b.uid]
			if m.phase=="dash" and m.attack.get("program",{}).get("carrier") in Cap.FORMS:
				paid=true
				var h:=Motor.unpack(m.heading)
				var f:=RT.Carrier.point(m.attack,h,maxi(0,int(m.age)-1)); var t:=RT.Carrier.point(m.attack,h,int(m.age))
				if RT.Carrier.fraction(a,f,t,Motor.point(a),m.attack.program.carrier)>=0: crossed=true
			check(int(a.hp)==hp,"paid offensive sweep cannot injure phased target")
		elif phase_seen: break
	check(paid and crossed and phase_seen,"actual projectile intersects phased body envelope")
	check(clone(w)!=null,"offensive phase battle restores")
	duo=setup_pair("ABRA"); w=duo[0]; a=duo[1]; b=duo[2]
	var unit=w.individual.unit(a); unit.learn_move("TELEPORT"); unit.learn_move("PSYBEAM"); a.merge(unit.state,true)
	var shift:=P.native_recipe(w,"TELEPORT"); var beam:=P.native_recipe(w,"PSYBEAM")
	check(not shift.is_empty() and not beam.is_empty(),"native technique adapters available")
	var hold:Dictionary=Cap.candidates(b).filter(func(x):return x.carrier in Cap.FORMS)[0].duplicate(true)
	hold.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	check(P.configure(w,b,hold) and P.configure_chain(w,a,{"mode":"sequence","steps":[{"when":"always","recipe":shift},{"when":{"op":"gte","metric":"last_shift","value":16},"recipe":beam}]}),"existing action tree accepts measured spatial condition")
	s=start(w,a,b); check(not s.is_empty(),"actual composition spar")
	var moved:=false; var hit:=false; var copy:Model=null
	if not s.is_empty():
		for i in range(600):
			w.advance_realtime(Motor.DT)
			if copy!=null: copy.advance_realtime(Motor.DT)
			var rows:=results(w).filter(func(e):return e.uid==a.uid)
			if not moved and rows.any(func(e):return e.data.move=="TELEPORT" and e.data.effect=="space"):
				moved=true; copy=clone(w)
			hit=rows.any(func(e):return e.data.move=="PSYBEAM" and e.data.damage>0)
			if hit or not w.duels.has(s.id): break
	check(moved and hit,"real teleport then paid psychic damage through conditional chain")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"composed action exact save replay")
	duo=setup_pair("GASTLY"); w=duo[0]; a=duo[1]; b=duo[2]
	unit=w.individual.unit(a); unit.learn_move("SHADOWBALL"); a.merge(unit.state,true)
	var ghost:=P.compile({"carrier":"self_space","mix":{"GHOST":100},"space":{"direction":"away","distance":32,"phase":18}})
	hold=Cap.candidates(b).filter(func(x):return x.carrier in Cap.FORMS)[0].duplicate(true)
	hold.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	check(P.configure(w,a,ghost) and P.configure(w,b,hold),"learnable ghost phase component")
	for round in range(3):
		if round>0: rest_pair(w,a,b)
		s=start(w,a,b)
		if s.is_empty(): break
		for i in range(120):
			w.advance_realtime(Motor.DT)
			if int(a.skill_research.hits)>round or not w.duels.has(s.id): break
		if w.duels.has(s.id): Combat.finish(w,s.id,"interrupted")
	check(int(a.skill_research.hits)>=P.MASTERY_HITS and P.equip(w,a,true),"ghost phase mastered only by paid practice")
	rest_pair(w,a,b)
	var shadow:=P.native_recipe(w,"SHADOWBALL")
	check(P.configure_chain(w,a,{"mode":"sequence","steps":[{"when":"always","recipe":ghost},{"when":{"op":"gte","metric":"last_shift","value":16},"recipe":shadow}]}),"ghost phase and damage are independent reusable chain leaves")
	s=start(w,a,b); check(not s.is_empty(),"actual ghost composition spar")
	moved=false; hit=false
	if not s.is_empty():
		for i in range(600):
			w.advance_realtime(Motor.DT)
			var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.session==s.id)
			moved=moved or rows.any(func(e):return e.data.move==Cap.SPACE and e.data.effect=="space")
			hit=rows.any(func(e):return e.data.move=="SHADOWBALL" and e.data.damage>0)
			if hit or not w.duels.has(s.id): break
	check(moved and hit,"paid phase, reappearance and ghost attack composition")
	check(clone(w)!=null,"trained composition journal restores")
	print("SPACE_COMPOSITION ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
func rest_pair(w,a:Dictionary,b:Dictionary)->void:
	w.minute=ceili(float(maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0))))/1440.0)*1440+480
	for actor in [a,b]:
		actor.activity="rest"; actor.energy=98.0; actor.hunger=5.0; actor.thirst=5.0; actor.sleep_pressure=0.0; actor.stress=0.0; actor.entertainment=25.0; actor.age=3000; actor.activity_saturation.exercise=0.0
		actor.erase("rt_position"); actor.erase("rt_walk"); actor.erase("skill_clock")
	a.cell=w.xy(point(w)); b.cell=w.xy(point(w)+Vector2i.RIGHT)
