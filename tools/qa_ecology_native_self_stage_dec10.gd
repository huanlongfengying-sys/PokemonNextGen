extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	var count:=0
	for move in P.Registry.EXTRA_SECONDARIES:
		var spec:Dictionary=P.Registry.EXTRA_SECONDARIES[move]
		if spec.get("recipient")!="self":continue
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"shared signed stage recipe "+move)
		count+=1
	check(count==18 and P.Registry.EXTRA_SECONDARIES.get("RAPIDSPIN",{}).get("recipient")=="self","all native self-stage damage function entries")
	# Exercise both directions against the same per-stat owner.
	var s:Dictionary={"rt":{"ticks":100}};var m:Dictionary={}
	check(RT.Secondary.adjust(s,m,"attack",3).after==-3 and RT.Secondary.stage(s,m,"ATTACK")==3.0,"positive stage")
	check(RT.Secondary.adjust(s,m,"attack",-2).after==-1 and RT.Secondary.stage(s,m,"ATTACK")==1.0,"opposite delta accumulates")
	check(RT.Secondary.adjust(s,m,"attack",-1).after==0 and not m.has("secondary_attack"),"net zero clears")
	check(RT.Secondary.adjust(s,m,"attack",-10).after==6 and RT.Secondary.stage(s,m,"ATTACK")==-6.0,"bounded stage")
	for c in [["MANKEY","CLOSECOMBAT",33],["PONYTA","FLAMECHARGE",15],["HITMONCHAN","POWERUPPUNCH",8],["PINSIR","SUPERPOWER",52],["EXEGGUTOR","LEAFSTORM",1],["CLEFAIRY","METEORMASH",32],["TANGELA","ANCIENTPOWER",24],["VOLTORB","CHARGEBEAM",16]]:
		test_stage(c[0],c[1],c[2])
	test_stage("BEEDRILL","FELLSTINGER",44,true)
	test_stage("BEEDRILL","FELLSTINGER",44,false)
	print("NATIVE_SELF_STAGE_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_stage(species:String,move:String,level:int,force_ko:bool=false)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var gender:String="MALE" if species=="HITMONCHAN" else "FEMALE"
	var first:=w.spawn(species,point(w),gender,false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),gender,false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"actual bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var target_level:int=level if actor.uid==first else maxi(25,level)
		if actor.level<target_level:
			var exp_target:int=w.individual.Individual.exp_at(target_level,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"actual EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var p:=P.native_recipe(w,move)
	check(a.moves.any(func(slot):return slot.id==move) and not p.is_empty() and P.knows(w,a,p),"actual learned native recipe "+move)
	if p.is_empty():return
	check(RT.Command.bind_direct(w,a.uid),"native intent "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var id:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(id):Stamina.ensure(b).cooldowns[id]=Stamina.COOLDOWNS[id]
	if force_ko:b.hp=1;b.hp_residual=0.0
	b.status="SLEEP";b.status_turns=3
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"ordered learned move "+move)
	if not order.ok:return
	var row:Dictionary={}
	for i in range(500):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"paid terminal "+move)
	if row.is_empty():return
	print("SELF_STAGE_TERMINAL ",move," ",row.effect," ",row.rt.reason)
	var spec:Dictionary=RT.Secondary.rule(move)
	var sec:Dictionary=row.rt.get("secondary",{})
	check(row.damage>0 and row.rt.reason=="contact" and RT.Secondary.valid(sec,p,int(row.rt.tick)),"actual contact and native chance "+move)
	if sec.get("applied",false):
		for stat in spec.deltas:
			check(RT.Secondary.stage(s,s.rt.motors[a.uid],stat.to_upper())==float(spec.deltas[stat]) and RT.Secondary.stage(s,s.rt.motors[b.uid],stat.to_upper())==0.0,"correct recipient "+move+" "+stat)
	else:
		check(spec.chance<100 or spec.get("trigger","")=="ko" and row.hp_after>0 and sec.get("triggered")==false,"legitimate chance or condition failure "+move)
	if move=="FELLSTINGER" and force_ko:check(row.hp_after==0 and sec.get("triggered",false) and sec.get("applied",false),"actual knockout triggers attack increase")
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true;other.individual.load_kanto()
	check(other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native restore "+move)
	if sec.get("applied",false):
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.move==move:
				e.data.rt.secondary.changes[spec.deltas.keys()[0]].after=99
		check(not other.restore(JSON.parse_string(JSON.stringify(bad))),"forged stage rejected "+move)
