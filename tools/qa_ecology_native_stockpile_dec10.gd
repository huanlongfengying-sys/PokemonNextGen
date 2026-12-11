extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["STOCKPILE","SPITUP","SWALLOW"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native stockpile graph "+move)
	test_stock("SPITUP")
	test_stock("SWALLOW")
	print("NATIVE_STOCKPILE_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_stock(move:String)->void:
	var species:="JIGGLYPUFF";var level:=25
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
	check(not RT.native_action_allowed(w,s,a,move),"no storage no release "+move)
	var first_cast:=cast_move(w,s,a,b,"STOCKPILE")
	check(not first_cast.is_empty() and P.EnvironmentSkill.count_stock(P.EnvironmentSkill.stock(w,s,a))==1,"first actual charge")
	if first_cast.is_empty():return
	for i in range(45):w.advance_realtime(Motor.DT)
	b.status="SLEEP";b.status_turns=3
	# The field lasts 240 ticks; normal cooldown is 180.
	for i in range(140):w.advance_realtime(Motor.DT)
	b.status="SLEEP";b.status_turns=3
	var second_cast:Dictionary={}
	var prior:=int(first_cast.serial)
	check(RT.Command.issue_direct(w,a.uid,"move","STOCKPILE",b.uid).ok,"second actual stock order")
	for i in range(120):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move=="STOCKPILE" and int(e.data.serial)>prior:second_cast=e.data;break
		if not second_cast.is_empty():break
	check(not second_cast.is_empty() and P.EnvironmentSkill.count_stock(P.EnvironmentSkill.stock(w,s,a))==2,"second real charge")
	if second_cast.is_empty():return
	check(RT.Secondary.stage(s,s.rt.motors[a.uid],"DEFENSE")==2.0,"actual accumulated defense")
	for i in range(40):w.advance_realtime(Motor.DT)
	b.status="SLEEP";b.status_turns=3
	if move=="SWALLOW":Vitals.harm(w,a,70.0)
	var hp:float=float(a.hp)+a.hp_residual
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid use "+move)
	if row.is_empty():return
	check(P.EnvironmentSkill.stock(w,s,a).is_empty() and RT.Secondary.stage(s,s.rt.motors[a.uid],"DEFENSE")==0.0,"stored charges and stages consumed")
	if move=="SWALLOW":check(absf(float(a.hp)+a.hp_residual-hp-float(Vitals.maximum(a))*0.5)<0.00001,"two charge half heal")
	else:check(row.damage>0,"actual spit-up contact")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical stockpile restore "+move)
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
