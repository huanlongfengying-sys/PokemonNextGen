extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["LIFEDEW","AROMATHERAPY","HOWL","MAGNETICFLUX","HEALPULSE"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"support graph "+move)
	for c in [["CHANSEY","LIFEDEW",28],["PARAS","AROMATHERAPY",43],["GROWLITHE","HOWL",20],["ELECTRODE","MAGNETICFLUX",30],["CHANSEY","HEALPULSE",28]]:
		test_stage(c[0],c[1],c[2])
	for c in [["CHANSEY","LIFEDEW",28],["PARAS","AROMATHERAPY",43],["GROWLITHE","HOWL",20]]:test_group(c[0],c[1],c[2])
	print("NATIVE_SUPPORT_DEC10 ",checks," failures=",failures)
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
	if move=="LIFEDEW":Vitals.harm(w,a,40.0);Vitals.harm(w,b,40.0)
	elif move=="AROMATHERAPY":a.status="POISON";a.status_turns=12
	elif move=="HEALPULSE":Vitals.harm(w,b,60.0)
	var prior:float=float(a.hp)+a.hp_residual
	var target_prior:float=float(b.hp)+b.hp_residual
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
	if move=="HEALPULSE":
		check(row.effect=="heal" and float(b.hp)+b.hp_residual>target_prior and RT.Secondary.valid_action(row),"actual target HP recovered")
	else:
		var f:Dictionary=row.rt.get("field_condition",{})
		check(not f.is_empty() and P.EnvironmentSkill.valid_support(f),"paid side support receipt "+move)
		if move=="LIFEDEW":check(float(a.hp)+a.hp_residual>prior and is_equal_approx(float(b.hp)+b.hp_residual,target_prior),"self-side heal not enemy")
		elif move=="AROMATHERAPY":check(a.status=="NONE" and b.status=="SLEEP","actual side status cure")
		elif move=="HOWL":check(RT.Secondary.stage(s,s.rt.motors[a.uid],"ATTACK")==1.0 and RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==0.0,"actual side attack boost")
		elif move=="MAGNETICFLUX":check(f.support.is_empty(),"no plus/minus no invented boost")
	check(restored(w)!=null,"canonical support restore "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null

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
	check(not f.is_empty() and P.EnvironmentSkill.valid_support(f) and f.support.size()==2 and f.support.any(func(r):return r.uid==c.uid) and not f.support.any(func(r):return r.uid==b.uid),"actual ally not opponent "+move)
	if move=="LIFEDEW":check(a.hp>old[0] and b.hp==old[1] and c.hp>old[2],"ally HP only")
	elif move=="AROMATHERAPY":check(a.status=="NONE" and c.status=="NONE" and b.status=="SLEEP","ally cure only")
	else:check(RT.Secondary.stage(s,s.rt.motors[a.uid],"ATTACK")==1.0 and RT.Secondary.stage(s,s.rt.motors[c.uid],"ATTACK")==1.0 and RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==0.0,"ally boost only")
	check(restored(w)!=null,"group support restore "+move)
