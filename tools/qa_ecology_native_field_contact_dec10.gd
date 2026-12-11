extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["BLOCK","MEANLOOK","INGRAIN","BLIZZARD","SURF","TRIATTACK","BRICKBREAK"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native graph "+move)
	for c in [["SNORLAX","BLOCK",45],["JYNX","MEANLOOK",46],["TANGELA","INGRAIN",52],["JYNX","BLIZZARD",65],["SQUIRTLE","SURF",35],["PORYGON","TRIATTACK",45],["CLEFAIRY","BRICKBREAK",35]]:
		test_stage(c[0],c[1],c[2])
	print("NATIVE_FIELD_CONTACT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_stage(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),"FEMALE",false,[],true)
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
	if move=="BRICKBREAK":
		var u=w.individual.unit(b)
		check("REFLECT" in w.individual.species(b).tutor_moves and u.learn_move("REFLECT"),"legal shield preparation");b.merge(u.state,true)
		b.status="NONE";b.status_turns=0
		Stamina.ensure(b).cooldowns.clear()
		a.status="SLEEP";a.status_turns=3
		check(RT.Command.bind_direct(w,b.uid),"shield owner direct")
		check(RT.Command.issue_direct(w,b.uid,"move","REFLECT",a.uid).ok,"actual shield order")
		for i in range(100):
			w.advance_realtime(Motor.DT)
			if not P.EnvironmentSkill.active(s,P.EnvironmentSkill.key("screen","physical",b.uid)).is_empty():break
		check(P.EnvironmentSkill.screen(w,a,b,false)<1.0,"actual shield active")
		a.status="NONE";a.status_turns=0;b.status="SLEEP";b.status_turns=3
		while w.biology_pending():w.advance_realtime(Motor.DT)
		check(RT.Command.bind_direct(w,a.uid),"breaker control")
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"ordered "+move)
	if not order.ok:return
	var row:Dictionary={}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid stage "+move)
	if row.is_empty():return
	if move in ["BLOCK","MEANLOOK"]:
		check(row.effect=="debuff" and RT.Secondary.escape_locked(w,s,b.uid) and not RT.Secondary.trapped(s,s.rt.motors[b.uid]),"escape restriction without physical slow")
		check(w.recent_events("skill_trap_damage").is_empty(),"no fabricated binding damage")
	elif move=="INGRAIN":
		check(row.rt.get("field_condition",{}).get("kind")=="ingrain" and RT.Secondary.escape_locked(w,s,a.uid),"rooted self heal condition")
		Vitals.harm(w,a,20.0)
		for i in range(65):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
		check(w.recent_events("skill_environment_pulse").any(func(e):return e.uid==a.uid and e.data.field.kind=="ingrain" and e.data.after>e.data.before),"actual periodic root healing")
	elif move=="TRIATTACK":
		var status:Dictionary=row.rt.get("status_effect",{})
		check(row.damage>0 and status.get("choice",0) in [1,2,3] and status.get("chance")==20,"real triad chance")
	elif move=="BLIZZARD":
		check(row.damage>0 and row.rt.get("status_effect",{}).get("status")=="FROZEN","actual wave freeze attempt")
	elif move=="SURF":
		check(row.damage>0 and P.Registry.POWER_RULES.get(move)=="underwater","actual surf wave")
	else:
		check(row.damage>0 and row.rt.get("screens_broken",[]).size()==1 and P.EnvironmentSkill.screen(w,a,b,false)==1.0,"actual screen removed before damage")
	check(restored(w)!=null,"canonical restore "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
