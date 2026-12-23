extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var reflect:bool="--magic-coat" in OS.get_cmdline_user_args()
	var w:=fixture();w.individual.load_kanto()
	for move in (["MAGICCOAT"] if reflect else ["FUTURESIGHT"]):
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native volatile graph "+move)
	for c in ([["PORYGON","MAGICCOAT",50]] if reflect else [["KADABRA","FUTURESIGHT",45]]):test_guard(c[0],c[1],c[2],reflect)
	print("NATIVE_REFLECT_DEC10 " if reflect else "NATIVE_FUTURE_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_guard(species:String,move:String,level:int,reflect:bool=false)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(1,0),"FEMALE",false,[],true)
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
	var hp:float=float(a.hp)+a.hp_residual
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid "+move)
	if row.is_empty():return
	var f:Dictionary=row.rt.get("field_condition",{})
	check(not f.is_empty() and P.EnvironmentSkill.valid_state(f),"valid volatile state")
	if f.is_empty():return
	if reflect:
		var u=w.individual.unit(b);check(u.learn_move("THUNDERWAVE"),"legal thunder wave");b.merge(u.state,true)
		a.status="SLEEP";a.status_turns=3
		b.status="NONE";b.status_turns=0;Stamina.ensure(b).cooldowns.clear()
		check(RT.Command.bind_direct(w,b.uid),"bind opposing caster")
		var strike:=cast_move(w,s,b,a,"THUNDERWAVE")
		print("STRIKE ",strike," TICK ",s.rt.ticks," FIELD ",f," STATUS ",a.status," ",b.status," REFLECT ",P.EnvironmentSkill.reflectable("THUNDERWAVE"))
		check(not strike.is_empty() and strike.rt.has("magic_coat") and strike.rt.status_effect.applied,"actual reflected contact")
		check(a.status=="SLEEP" and b.status=="PARALYSIS","reflected status changes original caster")
	else:
		check(b.hp==Vitals.maximum(b),"no early damage")
		var mid:=Model.new();mid.spatial_motion_enabled=true;mid.realtime_combat_enabled=true;mid.continuous_ground_enabled=true;mid.individual.load_kanto()
		check(mid.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"pending delayed restore")
		for i in range(119):w.advance_realtime(Motor.DT)
		check(w.recent_events("skill_delayed_impact").is_empty(),"not before due")
		w.advance_realtime(Motor.DT)
		var impacts:Array=w.recent_events("skill_delayed_impact")
		check(impacts.size()==1 and impacts[0].data.contact and impacts[0].data.amount>0 and b.hp<Vitals.maximum(b),"real delayed damage")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical volatile restore "+move)
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
