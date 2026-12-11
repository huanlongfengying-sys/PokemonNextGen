extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["AFTERYOU","ALLYSWITCH","RAPIDSPIN"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native team graph "+move)
	for c in [["CLEFAIRY","AFTERYOU",30],["KADABRA","ALLYSWITCH",30]]:test_group(c[0],c[1],c[2])
	test_spin()
	print("NATIVE_SPIN_TEAM_DEC10 ",checks," failures=",failures)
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
	if move=="ALLYSWITCH":c.status="NONE";c.status_turns=0
	var cm:Dictionary=s.rt.motors[c.uid]
	var before_a:=Motor.point(a);var before_c:=Motor.point(c)
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"group ordered "+move)
	if not order.ok:return
	var row:Dictionary={}
	for i in range(200):
		if not w.duels.has(sid):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"group paid "+move)
	if row.is_empty():return
	var f:Dictionary=row.rt.get("field_condition",{})
	check(not f.is_empty() and P.EnvironmentSkill.valid_state(f),"actual group action "+move)
	if not f.is_empty() and move=="ALLYSWITCH":
		var r:Dictionary=f.support[0]
		check(Motor.point(a).distance_to(Motor.unpack(r.source_to))<0.01 and Motor.point(c).distance_to(Motor.unpack(r.ally_to))<=Motor.COMBAT_MAX_PX*Motor.DT+0.01 and r.source_to==r.ally_from and r.ally_to==r.source_from,"actual positions exchanged")
	if not f.is_empty() and move=="AFTERYOU":
		check(f.support[0].uid==c.uid,"actual ally grant")
		c.status="NONE";c.status_turns=0;Stamina.ensure(c).cooldowns.clear()
		check(RT.Command.bind_direct(w,c.uid),"ally direct")
		var next:="SHADOWBALL"
		if not c.moves.any(func(slot):return slot.id==next):
			var u=w.individual.unit(c);check(u.learn_move(next),"legal ally attack");c.merge(u.state,true)
		check(RT.windup_ticks(w,s,c,P.native_recipe(w,next))==1,"next normal attack accelerates")
		check(RT.Command.issue_direct(w,c.uid,"move",next,b.uid).ok,"actual accelerated attack")
		for i in range(180):
			if not w.duels.has(sid):break
			w.advance_realtime(Motor.DT)
			if releases(w).any(func(e):return e.uid==c.uid and e.data.move==next):break
		var casts:=releases(w).filter(func(e):return e.uid==c.uid and e.data.move==next)
		check(casts.size()==1 and casts[0].data.get("field_grants",[]).any(func(p):return p.kind=="accelerate_ally"),"actual paid accelerated release")
		check(not P.EnvironmentSkill.accelerated(s,c,P.native_recipe(w,next)),"grant consumed")
	check(restored(w)!=null,"canonical team restore "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null

func test_spin()->void:
	var species:="SANDSHREW";var move:="RAPIDSPIN";var level:=30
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
	b.status="NONE";b.status_turns=0;Stamina.ensure(b).cooldowns.clear();a.status="SLEEP";a.status_turns=3
	check(RT.Command.bind_direct(w,b.uid),"actual trap owner")
	if not b.moves.any(func(slot):return slot.id=="SANDTOMB"):
		var u=w.individual.unit(b);check(u.learn_move("SANDTOMB"),"legal trap move");b.merge(u.state,true)
	var trap:=cast_move(w,s,b,a,"SANDTOMB")
	check(not trap.is_empty() and trap.damage>0 and RT.Secondary.trapped(s,s.rt.motors[a.uid]),"actual prior trap")
	a.status="NONE";a.status_turns=0;b.status="SLEEP";b.status_turns=3
	check(RT.Command.bind_direct(w,a.uid),"spinner direct")
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and row.damage>0 and Stamina.valid_cost(row,move),"actual paid spin")
	if row.is_empty():return
	check(RT.Secondary.stage(s,s.rt.motors[a.uid],"SPEED")==1.0 and not s.rt.motors[a.uid].has("native_trap"),"real speed and trap removal")
	check(restored(w)!=null,"canonical spin restore")
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
