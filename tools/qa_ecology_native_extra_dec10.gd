extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["TICKLE","SHELLSMASH","DREAMEATER","FLAREBLITZ","STOREDPOWER","FREEZEDRY"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native recipe "+move)
	check(Combat.effectiveness_types(["WATER","FLYING"],"ICE","","water_weakness")==4.0 and Combat.effectiveness_types(["WATER","FLYING"],"ICE")==1.0,"ice special effectiveness uses both real types")
	for c in [["TANGELA","TICKLE",32],["SQUIRTLE","SHELLSMASH",27],["PONYTA","FLAREBLITZ",55],["HYPNO","DREAMEATER",1],["CLEFAIRY","STOREDPOWER",20],["ARTICUNO","FREEZEDRY",35]]:
		test_extra(c[0],c[1],c[2])
	print("NATIVE_EXTRA_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_extra(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	if not w.Profiles.supports_species(species):check(false,"unsupported actor "+move);return
	var sex:String="GENDERLESS" if species=="ARTICUNO" else "FEMALE"
	var first:=w.spawn(species,point(w),sex,false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),sex,false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"real bodies "+move)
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
	if not a.moves.any(func(slot):return slot.id==move):
		var spec:Dictionary=w.individual.species(a)
		var required:=0
		for row in spec.moves:
			if row[1]==move:required=int(row[0]);break
		if required>int(a.level):
			var exp_target:int=w.individual.Individual.exp_at(required,str(spec.growth_rate))
			check(w.individual.add_experience(a,exp_target-int(a.exp)),"native required level "+move)
		elif move in spec.tutor_moves:
			var u=w.individual.unit(a);check(u.learn_move(move),"catalog tutor "+move);a.merge(u.state,true)
		a.hp=Vitals.maximum(a)
	if move=="STOREDPOWER":
		var u=w.individual.unit(a);check("CALMMIND" in w.individual.species(a).tutor_moves and u.learn_move("CALMMIND"),"legal calm mind tutor");a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var p:=P.native_recipe(w,move)
	check(P.knows(w,a,p),"learned "+move)
	if not P.knows(w,a,p):return
	check(RT.Command.bind_direct(w,a.uid),"native intent "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var id:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(id):Stamina.ensure(b).cooldowns[id]=Stamina.COOLDOWNS[id]
	if move=="DREAMEATER":
		check(RT.damage(w,a,b,p)==0,"awake target immune to dream eater")
		Vitals.harm(w,a,10.0)
		b.status="SLEEP";b.status_turns=3
	else:
		b.status="SLEEP";b.status_turns=3
	if move=="STOREDPOWER":
		var data:Dictionary=w.individual.catalog.get_record("moves",move)
		check(RT.native_power(w,a,b,data,"positive_stages")==20.0,"unboosted stored power")
		var prep:=RT.Command.issue_direct(w,a.uid,"move","CALMMIND",b.uid)
		check(prep.ok,"actual preparatory command")
		for i in range(180):
			w.advance_realtime(Motor.DT)
			if results(w).any(func(e):return e.uid==a.uid and e.data.move=="CALMMIND"):break
		check(RT.native_power(w,a,b,data,"positive_stages")==60.0,"actual boost increases power by two positive stages")
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"ordered "+move)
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
	print("EXTRA_TERMINAL ",move," ",row.effect," ",row.rt.reason)
	if move=="TICKLE":
		check(row.damage==0 and RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==-1.0 and RT.Secondary.stage(s,s.rt.motors[b.uid],"DEFENSE")==-1.0,"actual compound debuff")
	elif move=="SHELLSMASH":
		check(RT.Boost.stage(s,s.rt.motors[a.uid],"ATTACK")==2.0 and RT.Boost.stage(s,s.rt.motors[a.uid],"SPECIAL_ATTACK")==2.0 and RT.Boost.stage(s,s.rt.motors[a.uid],"SPEED")==2.0 and RT.Boost.stage(s,s.rt.motors[a.uid],"DEFENSE")==-1.0 and RT.Boost.stage(s,s.rt.motors[a.uid],"SPECIAL_DEFENSE")==-1.0,"actual mixed signed boost")
	elif move in ["DREAMEATER","FLAREBLITZ"]:
		var x:=w.recent_events("skill_vital_exchange").filter(func(e):return e.uid==a.uid and e.data.move==move)
		check(row.damage>0 and x.size()==1 and (x[0].data.after>x[0].data.before if move=="DREAMEATER" else x[0].data.after<x[0].data.before),"actual hit funded vital exchange "+move)
		if move=="FLAREBLITZ":check(row.rt.get("status_effect",{}).get("chance",0)==10,"burn chance plus recoil")
	elif move=="STOREDPOWER":
		check(row.damage>0 and RT.native_power(w,a,b,w.individual.catalog.get_record("moves",move),"positive_stages")==60.0,"boosted stored power actual contact")
	elif move=="FREEZEDRY":
		check(row.damage>0 and row.rt.get("status_effect",{}).get("chance",0)==10,"actual freeze chance")
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true;other.individual.load_kanto()
	check(other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native restore "+move)
