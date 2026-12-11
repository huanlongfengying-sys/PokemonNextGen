extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["LOCKON","MINDREADER","QUICKGUARD","WIDEGUARD","FEINT"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native guard/lock graph "+move)
	for c in [["PORYGON","LOCKON",60],["HITMONLEE","MINDREADER",35],["HITMONCHAN","QUICKGUARD",25],["HITMONLEE","WIDEGUARD",25]]:
		test_guard(c[0],c[1],c[2])
	print("NATIVE_GUARD_LOCK_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_guard(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(1 if move in ["MINDREADER","QUICKGUARD","WIDEGUARD"] else 2,0),"FEMALE",false,[],true)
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
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid guard/lock "+move)
	if row.is_empty():return
	if move in ["LOCKON","MINDREADER"]:
		check(not P.EnvironmentSkill.lock_grant(s,a.uid,b.uid).is_empty(),"actual target lock")
		var next:="PSYBEAM" if move=="LOCKON" else "ROCKSLIDE"
		if not a.moves.any(func(slot):return slot.id==next):
			var u=w.individual.unit(a);check(u.learn_move(next),"legal lock followup");a.merge(u.state,true)
		for i in range(45):w.advance_realtime(Motor.DT)
		b.status="SLEEP";b.status_turns=3
		var strike:=cast_move(w,s,a,b,next)
		check(not strike.is_empty() and strike.damage>0,"actual next attack")
		check(P.EnvironmentSkill.lock_grant(s,a.uid,b.uid).is_empty(),"lock consumed once")
	else:
		var expected:="quick_guard" if move=="QUICKGUARD" else "wide_guard"
		var witness:=P.EnvironmentSkill.side_witness(w,s,a.uid,expected)
		check(not witness.is_empty(),"actual side guard")
		check(P.EnvironmentSkill.contact_guard(w,s,b,a,"QUICKATTACK" if expected=="quick_guard" else "ROCKSLIDE").get("kind")==expected,"guard filters matching attack")
		check(P.EnvironmentSkill.contact_guard(w,s,b,a,"TACKLE").is_empty() and P.EnvironmentSkill.contact_guard(w,s,b,a,"FEINT").is_empty(),"normal and feint not blocked")
		var incoming:="MACHPUNCH" if move=="QUICKGUARD" else "ROCKSLIDE"
		if not b.moves.any(func(slot):return slot.id==incoming):
			var u=w.individual.unit(b);check(u.learn_move(incoming),"actual legal guard attack");b.merge(u.state,true)
		a.status="SLEEP";a.status_turns=3;b.status="NONE";b.status_turns=0;Stamina.ensure(b).cooldowns.clear()
		while w.biology_pending():w.advance_realtime(Motor.DT)
		check(RT.Command.bind_direct(w,b.uid),"actual opposing owner")
		var strike:=cast_move(w,s,b,a,incoming)
		check(not strike.is_empty() and strike.damage==0 and strike.rt.get("field_block",{}).get("kind")==expected,"actual contact protection "+move)
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical guard restore "+move)
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
