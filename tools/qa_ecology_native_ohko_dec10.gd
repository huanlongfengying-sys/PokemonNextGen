extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["GUILLOTINE","HORNDRILL","FISSURE","SHEERCOLD"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native OHKO graph "+move)
	check(RT.ohko_chance(40,41,false,false,false,"NONE",false)==0,"higher level protection")
	check(RT.ohko_chance(40,20,false,false,false,"STURDY",false)==0,"sturdy protection")
	check(RT.ohko_chance(40,20,true,false,true,"NONE",false)==0,"ice immunity")
	check(RT.ohko_chance(40,20,true,false,false,"NONE",false)==40,"non-ice user chance")
	for c in [["PINSIR","GUILLOTINE",48],["RHYHORN","HORNDRILL",60],["DIGLETT","FISSURE",44]]:
		test_stage(c[0],c[1],c[2])
	print("NATIVE_OHKO_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_stage(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second_species:=species
	var second:=w.spawn(second_species,point(w)+Vector2i(2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"real bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var lv:int=level if actor.uid==first else 18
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
	if move=="ROLEPLAY":
		var abilities:Array=w.individual.species(b).abilities
		b.ability=abilities[1] if a.ability==abilities[0] else abilities[0]
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	var s:Dictionary={}
	if species==second_species:s=start(w,a,b)
	elif Combat.start(w,a.uid,b.uid,true):
		var id:=w.duel_of(a.uid)
		for i in range(10):
			w.advance_realtime(0.8)
			if not w.duels.has(id):break
			if w.duels[id].phase=="realtime":s=w.duels[id];break
	if s.is_empty():print("PAIR_DIAG ",move," active=",Combat.Climate.active(w,a,w.minute),",",Combat.Climate.active(w,b,w.minute)," pair=",Combat.research_pair(a,b)," eligible=",Combat.eligible(w,a,true),",",Combat.eligible(w,b,true))
	check(not s.is_empty(),"real spar "+move)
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
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid stage "+move)
	if row.is_empty():return
	var p:Dictionary=row.rt.get("ohko",{})
	check(not p.is_empty() and RT.valid_ohko(row),"actual paid contact OHKO outcome "+move)
	if p.is_empty():return
	check((row.damage==row.hp_before and b.hp==0) if p.applied else row.damage==0,"actual success or failure matches native chance "+move)
	var copy:=restored(w)
	check(copy!=null,"canonical OHKO restore "+move)
	if copy!=null:
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.move==move:e.data.rt.ohko.chance=999;break
		check(not copy.restore(JSON.parse_string(JSON.stringify(bad))),"forged OHKO chance rejected "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
