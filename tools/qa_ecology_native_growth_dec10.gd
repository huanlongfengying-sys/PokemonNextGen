extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	if "--rain" in OS.get_cmdline_user_args():
		test_effect("PIKACHU","THUNDER",44,false,true)
		test_effect("PIDGEY","HURRICANE",53,false,true)
		print("NATIVE_RAIN_DEC10 ",checks," failures=",failures)
	else:
		var w:=fixture();w.individual.load_kanto()
		var p:=P.native_recipe(w,"GROWTH")
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native weather boost graph")
		test_effect("BULBASAUR","GROWTH",20,false)
		test_effect("BULBASAUR","GROWTH",20,true)
		print("NATIVE_GROWTH_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_effect(species:String,move:String,level:int,sunny:bool,rain:bool=false)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(1 if move=="FAKEOUT" else 2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"real bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var lv:int=level
		if actor.level<lv:
			var exp_target:int=w.individual.Individual.exp_at(lv,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"actual EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	if not a.moves.any(func(x):return x.id==move):
		var spec:Dictionary=w.individual.species(a)
		if move in spec.tutor_moves:
			var u=w.individual.unit(a);check(u.learn_move(move),"legal tutor "+move);a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var k:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(k):Stamina.ensure(b).cooldowns[k]=Stamina.COOLDOWNS[k]
	b.status="SLEEP";b.status_turns=3
	if rain:
		check(RT.Secondary.aim_spread(w,s,a,b,move)>0.0,"dry aim dispersion "+move)
		var u=w.individual.unit(a);check(u.learn_move("RAINDANCE"),"legal rain dance tutor");a.merge(u.state,true)
		var weather:=cast_move(w,s,a,b,"RAINDANCE")
		check(not weather.is_empty() and P.EnvironmentSkill.weather(s)=="rain","actual paid rain")
		check(RT.Secondary.aim_spread(w,s,a,b,move)==0.0,"rain eliminates aim dispersion "+move)
		for i in range(45):w.advance_realtime(Motor.DT)
		b.status="SLEEP";b.status_turns=3
		var row:=cast_move(w,s,a,b,move)
		check(not row.is_empty() and Stamina.valid_cost(row,move) and row.damage>0,"actual paid weather attack "+move)
		if row.is_empty():return
		if move=="THUNDER":check(row.rt.get("status_effect",{}).get("chance")==30,"native paralysis roll")
		else:check(row.rt.get("secondary",{}).get("chance")==30,"native confusion roll")
	else:
		if sunny:
			var u=w.individual.unit(a);check(u.learn_move("SUNNYDAY"),"legal sunny day tutor");a.merge(u.state,true)
			var weather:=cast_move(w,s,a,b,"SUNNYDAY")
			check(not weather.is_empty() and P.EnvironmentSkill.weather(s)=="sun","actual paid weather")
			for i in range(45):w.advance_realtime(Motor.DT)
			b.status="SLEEP";b.status_turns=3
		var row:=cast_move(w,s,a,b,move)
		check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid growth "+move)
		if row.is_empty():return
		var expected:float=2.0 if sunny else 1.0
		check(RT.Boost.stage(s,s.rt.motors[a.uid],"ATTACK")==expected and RT.Boost.stage(s,s.rt.motors[a.uid],"SPECIAL_ATTACK")==expected,"actual weather-scaled growth")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical restore "+move)
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
