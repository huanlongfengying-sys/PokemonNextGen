extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["TAUNT","DISABLE","ENCORE"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native restriction recipe "+move)
	for c in [["MEOWTH","TAUNT",25,"SCRATCH","GROWL"],["VULPIX","DISABLE",20,"EMBER","QUICKATTACK"],["CLEFAIRY","ENCORE",20,"DISARMINGVOICE","GROWL"]]:
		test_restrict(c[0],c[1],c[2],c[3],c[4])
	print("NATIVE_RESTRICT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_restrict(species:String,move:String,level:int,prior:String,other:String)->void:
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
	if move!="TAUNT":
		# Isolate the actual prior release: the receiver is asleep, rather than fabricating a historical action.
		a.status="SLEEP";a.status_turns=2
		check(P.knows(w,b,P.native_recipe(w,prior)),"target knows previous move "+prior)
		check(RT.Command.bind_direct(w,b.uid),"control target")
		check(RT.Command.issue_direct(w,b.uid,"move",prior,a.uid).ok,"real prior command")
		var earlier:Dictionary={}
		for i in range(350):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			for e in results(w):
				if e.uid==b.uid and e.data.move==prior:earlier=e.data;break
			if not earlier.is_empty():break
		check(not earlier.is_empty() and Stamina.valid_cost(earlier,prior),"real prior paid action "+prior)
		if earlier.is_empty():return
		while w.biology_pending():w.advance_realtime(Motor.DT)
		check(RT.Command.bind_direct(w,a.uid),"restore source control")
		b.status="SLEEP";b.status_turns=3
		# Wake the receiver by advancing the existing status clock, while the direct owner holds.
		for j in range(220):
			if a.status=="NONE" and s.rt.motors[a.uid].phase=="ready" and not w.biology_pending():break
			w.advance_realtime(Motor.DT)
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
	check(not row.is_empty() and Stamina.valid_cost(row,move) and row.effect=="debuff" and row.damage==0,"actual restriction contact "+move)
	if row.is_empty() or row.effect!="debuff":return
	if move!="TAUNT":check(row.rt.secondary.locked==prior,"exact previous paid move locked "+move)
	var blocked:String=prior if move=="DISABLE" else other
	var allowed:String=other if move=="DISABLE" else prior
	check(not RT.Secondary.allows(w,s,b,blocked) and RT.Secondary.allows(w,s,b,allowed),"actual release permission "+move)
	check(not P.executable(w,s,b,P.native_recipe(w,blocked)),"actual program restriction "+move)
	var copy:=restored(w)
	check(copy!=null,"real restriction restore "+move)
	if copy!=null:
		var bad:=w.snapshot()
		var mode:String=RT.Secondary.rule(move).mode
		bad.duels[s.id].rt.motors[b.uid].restrictions[mode].until+=1
		check(not copy.restore(JSON.parse_string(JSON.stringify(bad))),"forged restriction rejected "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
