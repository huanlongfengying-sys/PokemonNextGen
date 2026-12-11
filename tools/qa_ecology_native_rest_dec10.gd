extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	var p:=P.native_recipe(w,"REST")
	check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native rest graph")
	test_effect("JIGGLYPUFF","REST",25)
	print("NATIVE_REST_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_effect(species:String,move:String,level:int)->void:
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
	var baseline:=Model.new();baseline.spatial_motion_enabled=true;baseline.realtime_combat_enabled=true;baseline.continuous_ground_enabled=true;baseline.individual.load_kanto()
	check(baseline.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"baseline before rest restore")
	Vitals.harm(w,a,35.0);a.status="POISON";a.status_turns=5
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid rest")
	if row.is_empty():return
	check(row.effect=="heal" and a.hp==Vitals.maximum(a) and a.status=="SLEEP" and row.rt.heal.status_before=="POISON","actual full restore and sleep replacing poison")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var saved_row:Dictionary=snap.events.filter(func(e):return e.kind=="battle_action" and e.data.move=="REST")[0].data
	print("REST_SAVED ",RT.Recovery.valid(saved_row.rt.heal,saved_row.program)," ",RT.valid_proof(w,saved_row,snap.animals[a.uid],snap.animals[b.uid],false))
	print("REST_DIAG ",JSON.stringify({"row":row,"actor_status":a.status,"status_turns":a.status_turns,"minute":w.minute,"recovery_valid":RT.Recovery.valid(row.rt.heal,row.program),"status_history":RT.StatusSkill.valid_new_history(w,snap.animals,snap.events,int(snap.minute)),"old_status_history":RT.StatusSkill.valid_history(w,snap.animals,snap.events,int(snap.minute)),"motor_valid":RT.valid(w,snap.duels[s.id],snap.animals),"receipts_valid":Combat.valid_receipts(w,snap.events,snap.animals,snap.totals,int(snap.minute))}))
	check(o.restore(snap),"canonical rest restore")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="battle_action" and e.uid==a.uid and e.data.move==move:e.data.rt.heal.sleep_ticks+=1;break
	check(not o.restore(JSON.parse_string(JSON.stringify(bad))),"forged rest sleep clock refused")
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
