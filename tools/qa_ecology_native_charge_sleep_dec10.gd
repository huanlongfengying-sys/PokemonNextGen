extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var phaze:bool="--phaze" in OS.get_cmdline_user_args()
	var w:=fixture();w.individual.load_kanto()
	for move in (["ROAR","WHIRLWIND","CIRCLETHROW","DRAGONTAIL"] if phaze else ["SNORE","SKULLBASH","RAGINGBULL"]):
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,("native volatile graph " if phaze else "native graph ")+move)
	for c in ([["GROWLITHE","ROAR",30],["PIDGEOT","WHIRLWIND",40],["POLIWRATH","CIRCLETHROW",40],["DRAGONAIR","DRAGONTAIL",40]] if phaze else [["SNORLAX","SNORE",30],["SQUIRTLE","SKULLBASH",36],["TAUROS","RAGINGBULL",35]]):test_guard(c[0],c[1],c[2],phaze)
	print("NATIVE_PHAZE_DEC10 " if phaze else "NATIVE_CHARGE_SLEEP_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_guard(species:String,move:String,level:int,phaze:bool=false)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"MALE" if species=="TAUROS" else "FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(1,0),"MALE" if species=="TAUROS" else "FEMALE",false,[],true)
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
	if move=="SNORE":
		check(not RT.native_action_allowed(w,s,a,move),"awake cannot snore")
		a.status="SLEEP";a.status_turns=3
	var row:=cast_move(w,s,a,b,move)
	if phaze:
		check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid forced exit")
		if row.is_empty():return
		check(row.rt.get("secondary",{}).get("applied",false) and row.rt.secondary.kind=="force_exit","actual contact effect")
		for i in range(180):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
		check(not w.duels.has(s.id) and b.hp>0,"actual wild disengagement")
	else:
		check(not row.is_empty() and Stamina.valid_cost(row,move) and row.damage>0,"real paid contact "+move)
		if row.is_empty():return
		if move=="SNORE":check(row.rt.get("sleep_cast")==true,"actual sleep cast")
		if move=="SKULLBASH":check(row.rt.has("release_stages") and RT.Secondary.stage(s,s.rt.motors[a.uid],"DEFENSE")==1.0,"real charge defense before contact")
		if move=="RAGINGBULL":check(row.rt.has("screens_broken"),"real screen breaker")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical retreat restore" if phaze else "canonical restore "+move)
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
