extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	for suppressed in [false,true]:test_stage("MEW","STEALTHROCK",40,suppressed)
	print("ITEM_HAZARD_RESULT ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_stage(species:String,move:String,level:int,suppressed:bool)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"GENDERLESS",false,[],true)
	var second:=w.spawn("MEW",point(w)+Vector2i(2,0),"GENDERLESS",false,[],true)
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
	var s:Dictionary={}
	if move=="TOXICSPIKES":
		var edge={"source":a.uid,"target":b.uid,"self_intent":true}
		w.event("actor_engagement_intent",a.uid,{"edge":edge.duplicate(true)})
		if RT.Group.start(w,[a.uid,b.uid],true,[edge]):s=w.duels[w.duel_of(a.uid)]
	else:s=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var k:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(k):Stamina.ensure(b).cooldowns[k]=Stamina.COOLDOWNS[k]
	b.status="SLEEP";b.status_turns=3
	b.held_item="HEAVYDUTYBOOTS"
	if suppressed:
		var u=w.individual.unit(a);check(u.learn_move("MAGICROOM"),"legal magic room tutor");a.merge(u.state,true)
		var magic:=cast_move(w,s,a,b,"MAGICROOM")
		check(not magic.is_empty() and Stamina.valid_cost(magic,"MAGICROOM") and RT.Items.active_item(w,b)=="","paid magic room suppresses retained boots")
		if magic.is_empty():return
		for i in range(80):w.advance_realtime(Motor.DT)
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid hazard "+move)
	if row.is_empty():return
	var p:Dictionary=row.rt.get("field_condition",{})
	check(not p.is_empty() and P.EnvironmentSkill.valid_state(p),"actual field deployed")
	if p.is_empty():return
	check(w.recent_events("skill_hazard_transition").is_empty(),"no fake immediate entry")
	a.status="SLEEP";a.status_turns=3;b.status="NONE";b.status_turns=0
	while w.biology_pending():w.advance_realtime(Motor.DT)
	check(RT.Command.bind_direct(w,b.uid),"actual crossing actor")
	for i in range(35):w.advance_realtime(Motor.DT)
	check(RT.Command.direct_step(w,b.uid,Vector2i(0,1)),"paid ordinary exit motion")
	for i in range(240):
		w.advance_realtime(Motor.DT)
		if not s.rt.motors[b.uid].has("direct_motion"):break
	check(w.recent_events("skill_hazard_transition").any(func(e):return e.uid==b.uid and not e.data.inside),"actual exit")
	var old:float=float(b.hp)+b.hp_residual
	while w.biology_pending():w.advance_realtime(Motor.DT)
	print("CROSS_DIAG ",move," tick=",s.rt.ticks," phase=",s.rt.motors[b.uid].phase," motion=",s.rt.motors[b.uid].get("direct_motion",{})," at=",Motor.point(b)," status=",b.status)
	check(RT.Command.direct_step(w,b.uid,Vector2i(0,-1)),"paid ordinary entry motion")
	for i in range(240):
		w.advance_realtime(Motor.DT)
		if not s.rt.motors[b.uid].has("direct_motion"):break
	var hits:=w.recent_events("skill_hazard_transition").filter(func(e):return e.uid==b.uid and e.data.inside)
	check(hits.size()==1,"one actual crossing")
	if move=="TOXICSPIKES":check(b.status=="POISON","actual poison applied")
	else:
		check((float(b.hp)+b.hp_residual<old)==suppressed and b.held_item=="HEAVYDUTYBOOTS","actual crossing respects effective not stored item")
		print("BOOT_CROSSING ",suppressed," ",JSON.stringify(hits))
	check(restored(w)!=null,"canonical hazard restore")
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
