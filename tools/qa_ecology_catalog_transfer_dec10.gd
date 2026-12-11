extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["POWERSPLIT","GUARDSPLIT","POWERSHIFT","POWERTRICK","SPEEDSWAP","SKILLSWAP","BESTOW","PAINSPLIT","STRENGTHSAP"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"catalog transfer graph "+move)
	for c in [["DROWZEE","POWERSPLIT",40],["KADABRA","GUARDSPLIT",40],["EEVEE","POWERSHIFT",40],["MACHOP","POWERTRICK",40],["RAICHU","SPEEDSWAP",40],["CLEFAIRY","SKILLSWAP",40],["CLEFAIRY","BESTOW",40],["MEOWTH","PAINSPLIT",40],["ODDISH","STRENGTHSAP",40]]:test_history(c[0],c[1],c[2])
	print("CATALOG_TRANSFER_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_history(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var sex:="MALE" if species=="TAUROS" else "FEMALE"
	var first:=w.spawn(species,point(w),sex,false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(1,0),sex,false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"actual bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var lv:int=maxi(25,level)
		if actor.level<lv:
			var exp_target:int=w.individual.Individual.exp_at(lv,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"actual EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	if not a.moves.any(func(x):return x.id==move):
		var spec:Dictionary=w.individual.species(a)
		if move in spec.tutor_moves or move in spec.egg_moves:
			var u=w.individual.unit(a);check(u.learn_move(move),"legal tutor "+move);a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	if not P.knows(w,a,P.native_recipe(w,move)):return
	check(RT.Command.bind_direct(w,a.uid),"native direct "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	var data:Dictionary=w.individual.catalog.get_record("moves",move)
	if move=="SKILLSWAP":
		var opts:Array=w.individual.species(b).abilities
		if opts.size()>1:b.ability=opts[1] if a.ability==opts[0] else opts[0]
	if move=="BESTOW":a.held_item="CHARCOAL";b.held_item=""
	if move in ["PAINSPLIT","STRENGTHSAP"]:Vitals.harm(w,a,40)
	var own:=RT.Secondary.base_vector(w,a);var other:=RT.Secondary.base_vector(w,b)
	var ability_a:=RT.TransformSkill.ability(a);var ability_b:=RT.TransformSkill.ability(b)
	var old_hp:float=float(a.hp)+a.hp_residual
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var key:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(key):Stamina.ensure(b).cooldowns[key]=Stamina.COOLDOWNS[key]
	b.status="SLEEP";b.status_turns=3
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
	check(not row.is_empty() and Stamina.valid_cost(row,move) and (row.damage>0 or row.rt.has("field_condition") or row.rt.get("secondary",{}).get("applied",false)),"actual catalog contact "+move)
	if row.is_empty():return
	match move:
		"POWERSPLIT","GUARDSPLIT","SPEEDSWAP":
			var spec:=RT.Secondary.rule(move)
			var expected:=RT.Secondary.base_result(spec,own,other)
			check(RT.Secondary.base_vector(w,a)==expected[0] and RT.Secondary.base_vector(w,b)==expected[1],"actual base stat transfer")
		"POWERSHIFT","POWERTRICK":check(RT.Secondary.base_vector(w,a).ATTACK==own.DEFENSE and RT.Secondary.base_vector(w,a).DEFENSE==own.ATTACK,"actual own base swap")
		"SKILLSWAP":check(ability_a!=ability_b and RT.TransformSkill.ability(a)==ability_b and RT.TransformSkill.ability(b)==ability_a,"actual two way trait swap")
		"BESTOW":check(a.held_item=="" and b.held_item=="CHARCOAL","actual gift")
		"PAINSPLIT":check(float(a.hp)+a.hp_residual>old_hp and RT.Secondary.valid_hp_share(row.rt.secondary.vital),"actual two body HP average")
		"STRENGTHSAP":check(float(a.hp)+a.hp_residual>old_hp and RT.Secondary.stage_vector(s,s.rt.motors[b.uid]).ATTACK==-1.0,"actual heal and attack reduction")
	var copy:=Model.new();copy.spatial_motion_enabled=true;copy.realtime_combat_enabled=true;copy.continuous_ground_enabled=true;copy.individual.load_kanto()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"history move restore "+move)
