extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var world:=fixture()
	check(world.individual.load_kanto(),"real species catalog")
	for case in [["FARFETCHD","AIRCUTTER",25],["BULBASAUR","RAZORLEAF",12],["CHARIZARD","HEATWAVE",1],["MACHOP","LEER",1],["PIKACHU","TAILWHIP",1],["DROWZEE","POISONGAS",17],["ODDISH","ACID",4],["JYNX","POWDERSNOW",1],["JYNX","ICYWIND",11],["AERODACTYL","ROCKSLIDE",20]]:
		test_area(case[0],case[1],case[2])
	print("NATIVE_AREA_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_area(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto();w.minute=1260 if species in ["DROWZEE","ODDISH","RATTATA"] else 420
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"actual bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var target_level:int=level if actor.uid==first else maxi(25,level)
		if actor.level<target_level:
			var exp_target:int=w.individual.Individual.exp_at(target_level,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"actual EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	if move=="ICYWIND":
		# Seel requires marine spawn habitat. Ground geometry uses a catalog-legal tutor learner.
		check(move in w.individual.species(a).tutor_moves and P.can_learn_base(w,a,move),"catalog-compatible tutor move")
		var u=w.individual.unit(a);check(u.learn_move(move),"fixture tutor acquisition");a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var p:=P.native_recipe(w,move)
	check(not p.is_empty() and P.knows(w,a,p) and P.compile(P.graph_for(p))==p,"learned area graph "+move)
	if p.is_empty():return
	check(RT.Group.permits(move),"group effect capability boundary "+move)
	check(RT.Command.bind_direct(w,a.uid),"native intent "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var id:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(id):Stamina.ensure(b).cooldowns[id]=Stamina.COOLDOWNS[id]
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"ordered learned move "+move)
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
	print("AREA_TERMINAL ",move," ",row.effect," ",row.rt.reason)
	check(row.rt.reason=="contact" and RT.Area.valid_contact(b,move,Motor.unpack(row.rt.source),Motor.unpack(row.rt.target),row.rt.get("area")),"real finite area contact "+move)
	if move in ["LEER","TAILWHIP"]:
		check(row.damage==0 and row.rt.get("secondary",{}).get("after",0)==1 and RT.Secondary.stage(s,s.rt.motors[b.uid],"DEFENSE")==-1.0,"actual defense debuff "+move)
	elif move=="POISONGAS":
		check(row.damage==0 and b.status=="POISON" and row.rt.get("status_effect",{}).get("applied",false),"actual poison without HP damage")
	elif move in ["HEATWAVE","POWDERSNOW"]:
		check(row.damage>0 and row.rt.get("status_effect",{}).get("chance",0)==10,"damage and native status roll "+move)
	elif move in ["ACID","ICYWIND","ROCKSLIDE"]:
		var expected:int=w.individual.catalog.get_record("moves",move).effect_chance
		check(row.damage>0 and row.rt.get("secondary",{}).get("chance",0)==expected,"damage and native secondary roll "+move)
	else:
		check(row.damage>0 and P.Registry.CRIT_RATES.get(move)==13,"damage and native critical rate "+move)
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true;other.individual.load_kanto()
	check(other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native restore "+move)
