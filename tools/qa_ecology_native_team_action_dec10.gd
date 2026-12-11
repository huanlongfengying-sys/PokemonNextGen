extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["FOLLOWME","RAGEPOWDER","HELPINGHAND"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native team graph "+move)
	for c in [["CLEFAIRY","FOLLOWME",30],["BUTTERFREE","RAGEPOWDER",30],["EEVEE","HELPINGHAND",30]]:test_group(c[0],c[1],c[2])
	print("NATIVE_TEAM_ACTION_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_group(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var ids:Array=[]
	for offset in [Vector2i.ZERO,Vector2i(2,0),Vector2i(0,2)]:
		var uid:=w.spawn(species,point(w)+offset,"FEMALE",false,[],true)
		if not w.animals.has(uid):check(false,"group bodies "+move);return
		ids.append(uid)
		var a:Dictionary=w.animals[uid]
		a.activity="rest";a.energy=98.0;a.hunger=5.0;a.thirst=5.0;a.entertainment=45.0;a.social=25.0;a.stress=0.0;a.size_value=0.0;a.nature="JOLLY"
		if a.level<level:
			var exp_target:int=w.individual.Individual.exp_at(level,str(w.individual.species(a).growth_rate))
			check(w.individual.add_experience(a,exp_target-int(a.exp)),"group EXP "+move)
		a.hp=Vitals.maximum(a);a.hp_residual=0.0
	var a:Dictionary=w.animals[ids[0]];var b:Dictionary=w.animals[ids[1]];var c:Dictionary=w.animals[ids[2]]
	if not a.moves.any(func(slot):return slot.id==move):
		var u=w.individual.unit(a);check(u.learn_move(move),"legal team move");a.merge(u.state,true)
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t) and Combat.Climate.active(w,c,t):w.minute=t;break
	var edges:Array=[]
	for uid in [a.uid,c.uid]:
		var edge={"source":uid,"target":b.uid,"self_intent":true};edges.append(edge);w.event("actor_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(RT.Command.bind_direct(w,a.uid) and RT.Group.start(w,ids,true,edges),"actual group admission "+move)
	var sid:String=w.duel_of(a.uid)
	if sid=="" or not w.duels.has(sid):return
	var s:Dictionary=w.duels[sid]
	for actor in [b,c]:
		for slot in actor.moves:
			if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(actor).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
		for part in w.Profiles.get_profile(actor).parts:
			var k:String="CAPABILITY_PART_"+str(part).to_upper()
			if Stamina.COOLDOWNS.has(k):Stamina.ensure(actor).cooldowns[k]=Stamina.COOLDOWNS[k]
		actor.status="SLEEP";actor.status_turns=3
	if move=="LIFEDEW":
		for actor in [a,b,c]:Vitals.harm(w,actor,40.0)
	elif move=="AROMATHERAPY":a.status="POISON";a.status_turns=12
	var old:Array=[a.hp,b.hp,c.hp]
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"group ordered "+move)
	if not order.ok:return
	var row:Dictionary={}
	for i in range(350):
		if not w.duels.has(sid):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"group paid "+move)
	if row.is_empty():return
	var f:Dictionary=row.rt.get("field_condition",{})
	check(not f.is_empty() and P.EnvironmentSkill.valid_state(f),"actual paid team field")
	if f.is_empty():return
	if move=="HELPINGHAND":
		check(f.support[0].uid==c.uid,"nearest legal ally selected")
		c.status="NONE";c.status_turns=0;Stamina.ensure(c).cooldowns.clear()
		check(RT.Command.bind_direct(w,c.uid),"ally direct control")
		var next:="SHADOWBALL"
		if not c.moves.any(func(x):return x.id==next):
			var u=w.individual.unit(c);check(u.learn_move(next),"legal ally attack");c.merge(u.state,true)
		check(RT.Command.issue_direct(w,c.uid,"move",next,b.uid).ok,"actual allied attack")
		for i in range(180):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			if releases(w).any(func(e):return e.uid==c.uid and e.data.move==next):break
		var casts:=releases(w).filter(func(e):return e.uid==c.uid and e.data.move==next)
		print("HELP_DIAG ",casts," phase=",s.rt.motors[c.uid].phase," target=",RT.Group.opponent(s,c.uid)," ending=",s.rt.ending," status=",c.status," tick=",s.rt.ticks," order=",s.rt.motors[c.uid].get("trainer_order",{}))
		check(casts.size()==1 and casts[0].data.get("field_grants",[]).any(func(p):return p.kind=="helping_hand"),"paid ally release consumes assist")
		check(P.EnvironmentSkill.active(s,P.EnvironmentSkill.condition_key(f)).is_empty(),"help spent once")
	else:
		check(P.EnvironmentSkill.lure_target(w,s,b,[a.uid,c.uid],c.uid)==a.uid,"actual opponent selection redirected")
		b.status="NONE";b.status_turns=0;Stamina.ensure(b).cooldowns.clear()
		check(RT.Command.bind_direct(w,b.uid),"attacker direct")
		var next:="SWIFT" if move=="FOLLOWME" else "GUST"
		if not b.moves.any(func(x):return x.id==next):
			var u=w.individual.unit(b);check(u.learn_move(next),"legal redirected attack");b.merge(u.state,true)
		check(RT.Command.issue_direct(w,b.uid,"move",next,c.uid).ok,"ordered original target")
		var strike:Dictionary={}
		for i in range(120):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			for e in results(w):
				if e.uid==b.uid and e.data.move==next:strike=e.data;break
			if not strike.is_empty():break
		check(not strike.is_empty() and strike.target==a.uid and Stamina.valid_cost(strike,next),"actual attack redirected to lure")
	check(restored(w)!=null,"canonical team restore "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null

