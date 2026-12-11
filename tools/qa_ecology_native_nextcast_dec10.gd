extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["CHARGE","LASERFOCUS","ENDURE","SPLASH"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native field graph "+move)
	for c in [["VOLTORB","CHARGE",25],["BEEDRILL","LASERFOCUS",25],["PIKACHU","ENDURE",40],["CLEFAIRY","SPLASH",20]]:
		test_stage(c[0],c[1],c[2])
	print("NATIVE_NEXTCAST_DEC10 ",checks," failures=",failures)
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
	check(not row.is_empty() and Stamina.valid_cost(row,move) and row.damage==0,"actual paid stage "+move)
	if row.is_empty():return
	if move=="SPLASH":
		check(row.effect=="miss" and not row.rt.has("field_condition") and row.damage==0,"paid no effect")
		check(restored(w)!=null,"noop restore")
		return
	var f:Dictionary=row.rt.get("field_condition",{})
	check(not f.is_empty() and P.EnvironmentSkill.valid_receipt(f,row),"actual field receipt "+move)
	if f.is_empty():return
	if move=="CHARGE":check(RT.Secondary.stage(s,s.rt.motors[a.uid],"SPECIAL_DEFENSE")==1.0,"actual charge defense")
	if move=="ENDURE":
		# Direct source survives an actual paid lethal contact in the finite window.
		check(f.until-f.start==60,"finite endure window")
		a.hp=2;a.hp_residual=0.0;a.status="SLEEP";a.status_turns=3
		b.status="NONE";b.status_turns=0;Stamina.ensure(b).cooldowns.clear()
		while w.biology_pending():w.advance_realtime(Motor.DT)
		check(RT.Command.bind_direct(w,b.uid),"bind actual attacker")
		check(RT.Command.issue_direct(w,b.uid,"move","QUICKATTACK",a.uid).ok,"ordered actual lethal attack")
		var hit:Dictionary={}
		for i in range(60):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			for e in w.recent_events("battle_damage"):
				if e.uid==a.uid and e.data.get("move")=="QUICKATTACK":hit=e.data;break
			if a.hp<2:break
		check(a.hp==1,"actual lethal damage leaves one HP")
		var proofs:=results(w).filter(func(e):return e.uid==b.uid and e.data.get("move")=="QUICKATTACK")
		check(proofs.size()==1 and proofs[0].data.rt.has("endure"),"lethal contact receipt")
	else:
		var next:="SPARK" if move=="CHARGE" else "POISONSTING"
		if not a.moves.any(func(slot):return slot.id==next):
			var u=w.individual.unit(a);check(next in w.individual.species(a).tutor_moves and u.learn_move(next),"legal next cast");a.merge(u.state,true)
		while w.biology_pending():w.advance_realtime(Motor.DT)
		check(RT.Command.issue_direct(w,a.uid,"move",next,b.uid).ok,"next actual attack "+move)
		for i in range(200):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			if releases(w).any(func(e):return e.uid==a.uid and e.data.move==next):break
		var casts:=releases(w).filter(func(e):return e.uid==a.uid and e.data.move==next)
		check(casts.size()==1 and casts[0].data.get("field_grants",[]).size()==1 and P.EnvironmentSkill.same(casts[0].data.field_grants[0],f),"actual next paid cast consumes "+move)
		check(P.EnvironmentSkill.active(s,P.EnvironmentSkill.condition_key(f)).is_empty(),"grant consumed "+move)
		check(P.EnvironmentSkill.cast_grant(s,a,f.kind),"active cast retains witness")
		if move=="LASERFOCUS":check(P.EnvironmentSkill.critical_rate(s,a,0)==100,"guaranteed next critical")
		else:check(P.EnvironmentSkill.element_factor(w,a,b,"ELECTRIC",next)==2.0,"next electric power doubled")
	check(restored(w)!=null,"canonical next cast restore "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
