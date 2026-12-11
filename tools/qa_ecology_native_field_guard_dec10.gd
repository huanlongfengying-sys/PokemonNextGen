extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["ELECTRICTERRAIN","SAFEGUARD","MIST"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"shared field recipe "+move)
	for c in [["CHANSEY","ELECTRICTERRAIN"],["DROWZEE","SAFEGUARD"],["MEWTWO","MIST"]]:
		test_field(c[0],c[1])
	print("NATIVE_FIELD_GUARD_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_field(species:String,move:String)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"real bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var target_level:int=30
		if actor.level<target_level:
			var exp_target:int=w.individual.Individual.exp_at(target_level,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"actual EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	var spec:Dictionary=w.individual.species(a)
	if not a.moves.any(func(slot):return slot.id==move):
		var lv:=0
		for row in spec.moves:
			if row[1]==move:lv=int(row[0]);break
		if lv>int(a.level):
			var exp_target:int=w.individual.Individual.exp_at(lv,str(spec.growth_rate));check(w.individual.add_experience(a,exp_target-int(a.exp)),"actual level "+move)
		elif move in spec.tutor_moves:
			var u=w.individual.unit(a);check(u.learn_move(move),"legal tutor "+move);a.merge(u.state,true)
		a.hp=Vitals.maximum(a);a.hp_residual=0.0
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned field "+move)
	if not P.knows(w,a,P.native_recipe(w,move)):return
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"actual spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var k:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(k):Stamina.ensure(b).cooldowns[k]=Stamina.COOLDOWNS[k]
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
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid field "+move)
	if row.is_empty():return
	var f:Dictionary=row.rt.get("field_condition",{})
	check(not f.is_empty() and P.EnvironmentSkill.valid_receipt(f,row),"native field receipt "+move)
	if f.is_empty():return
	var field_key:=P.EnvironmentSkill.key(f.scope,f.kind,f.source)
	check(P.EnvironmentSkill.active(s,field_key)==f,"real shared condition "+move)
	if f.kind=="sun" or f.kind=="rain":
		check(P.EnvironmentSkill.element_factor(w,a,b,"FIRE","EMBER")== (1.5 if f.kind=="sun" else 0.5) and P.EnvironmentSkill.element_factor(w,a,b,"WATER","WATERGUN")== (0.5 if f.kind=="sun" else 1.5),"opposed actual type modifiers")
		check(is_equal_approx(RT.Recovery.fraction({"base":"MOONLIGHT","mix":{"FAIRY":100}},f.kind),2.0/3.0 if f.kind=="sun" else 0.25),"weather dependent healing")
	elif f.kind=="physical" or f.kind=="special":
		check(P.EnvironmentSkill.screen(w,b,a,f.kind=="special")==0.5 and P.EnvironmentSkill.screen(w,a,b,f.kind=="special")==1.0,"side-specific damage reduction")
	elif f.kind=="wonder":
		check(P.EnvironmentSkill.stat_name(s,"DEFENSE")=="SPECIAL_DEFENSE" and P.EnvironmentSkill.stat_name(s,"SPECIAL_DEFENSE")=="DEFENSE","actual defense swap")
	elif f.kind=="snow":
		check(P.EnvironmentSkill.stat_factor(w,a,s,"DEFENSE")==1.0,"non-ice defense unchanged in snow")
	if f.kind=="tailwind":
		check(P.EnvironmentSkill.speed_factor(w,a)==2.0 and P.EnvironmentSkill.speed_factor(w,b)==1.0,"actual sided speed")
	elif f.kind=="focus_energy":
		check(P.EnvironmentSkill.critical_rate(s,a,0)==50 and P.EnvironmentSkill.critical_rate(s,a,13)==100 and P.EnvironmentSkill.critical_rate(s,b,0)==0,"actual crit chance")
	elif f.kind=="aqua_ring":
		Vitals.harm(w,a,20.0);Vitals.harm(w,b,20.0)
	if f.kind=="grass":
		Vitals.harm(w,b,20.0)
		check(P.EnvironmentSkill.element_factor(w,a,b,"GRASS","VINEWHIP")==1.3,"grounded grass damage modifier")
	if f.kind=="electric":
		check(P.EnvironmentSkill.element_factor(w,a,b,"ELECTRIC","THUNDERSHOCK")==1.3 and not P.EnvironmentSkill.status_guard(w,b,"SLEEP").is_empty() and P.EnvironmentSkill.status_guard(w,b,"POISON").is_empty(),"grounded electric power and sleep immunity")
	elif f.kind=="safeguard":
		check(not P.EnvironmentSkill.status_guard(w,a,"POISON").is_empty() and P.EnvironmentSkill.status_guard(w,b,"POISON").is_empty(),"sided status immunity")
	elif f.kind=="mist":
		check(not P.EnvironmentSkill.side_witness(w,s,a.uid,"mist").is_empty() and P.EnvironmentSkill.side_witness(w,s,b.uid,"mist").is_empty(),"sided stat protection")
	var copy:=restored(w)
	if copy!=null:RT.Command.bind_direct(copy,a.uid)
	for i in range(65):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		if copy!=null:copy.advance_realtime(Motor.DT)
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and restored(w)!=null,"exact active environment replay "+move)
	if f.kind=="aqua_ring":check(w.recent_events("skill_environment_pulse").any(func(e):return e.uid==a.uid and e.data.after>e.data.before) and not w.recent_events("skill_environment_pulse").any(func(e):return e.uid==b.uid),"self-only real periodic heal")
	if f.kind=="grass":check(w.recent_events("skill_environment_pulse").any(func(e):return e.uid==b.uid and e.data.after>e.data.before),"actual grassy healing")
	if f.kind in ["sand","hail"]:
		check(P.EnvironmentSkill.pulse_kind(f,["NORMAL"],true)==-6.25 and P.EnvironmentSkill.pulse_kind(f,["GROUND" if f.kind=="sand" else "ICE"],true)==0.0,"weather damage immunity")
	# A real paid opposing technique must be blocked by the field, not
	# merely return a true eligibility query.
	if f.kind in ["electric","safeguard","mist"]:
		var counter:="SING" if f.kind=="electric" else "TOXIC" if f.kind=="safeguard" else "SCARYFACE"
		if not b.moves.any(func(slot):return slot.id==counter):
			var u=w.individual.unit(b)
			check(counter in spec.tutor_moves and u.learn_move(counter),"legal opposing technique "+counter);b.merge(u.state,true)
		b.status="NONE";b.status_turns=0
		Stamina.ensure(b).cooldowns.clear()
		for slot in a.moves:
			if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(a).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
		for part in w.Profiles.get_profile(a).parts:
			var k:String="CAPABILITY_PART_"+str(part).to_upper()
			if Stamina.COOLDOWNS.has(k):Stamina.ensure(a).cooldowns[k]=Stamina.COOLDOWNS[k]
		while w.biology_pending():w.advance_realtime(Motor.DT)
		if f.kind=="mist":a.status="SLEEP";a.status_turns=3
		check(RT.Command.bind_direct(w,b.uid),"opposing direct control")
		var command:=RT.Command.issue_direct(w,b.uid,"move",counter,a.uid)
		check(command.ok,"actual opposing move "+counter)
		var counter_row:Dictionary={}
		for i in range(150):
			if not w.duels.has(s.id):break
			w.advance_realtime(Motor.DT)
			for e in results(w):
				if e.uid==b.uid and e.data.move==counter:counter_row=e.data;break
			if not counter_row.is_empty():break
		check(not counter_row.is_empty() and Stamina.valid_cost(counter_row,counter),"opposing paid contact "+counter)
		if not counter_row.is_empty():
			var effect:Dictionary=counter_row.rt.get("secondary" if f.kind=="mist" else "status_effect",{})
			check(not effect.is_empty() and not effect.applied and P.EnvironmentSkill.same(effect.get("field_guard",{}),f),"actual field blocks effect "+counter)
			check(restored(w)!=null,"blocked receipt restores "+counter)
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="battle_action" and e.uid==a.uid and e.data.move==move:e.data.rt.field_condition.until+=1;break
	var verifier:=restored(w)
	check(verifier!=null and not verifier.restore(JSON.parse_string(JSON.stringify(bad))),"forged field duration rejected "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	return o if o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
