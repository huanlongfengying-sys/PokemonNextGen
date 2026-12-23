extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var mode:="conditions"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="):mode=arg.trim_prefix("--case=")
	if mode not in ["conditions","remaining","dynamic","history"]:quit(2);return
	var cases:Dictionary={
		"conditions":{"moves":["EMBARGO","NIGHTMARE","QUASH","MAGICROOM","CELEBRATE","HOLDHANDS","HEALBLOCK","PSYCHICNOISE","SMELLINGSALTS","WAKEUPSLAP","SPARKLINGARIA"],"rows":[["DROWZEE","NIGHTMARE",40],["KADABRA","EMBARGO",40],["MEW","QUASH",40],["DROWZEE","PSYCHICNOISE",40],["MACHOP","SMELLINGSALTS",40],["CLEFAIRY","WAKEUPSLAP",40],["MEW","MAGICROOM",40],["CLEFAIRY","HEALBLOCK",40]],"label":"catalog condition graph ","marker":"CATALOG_CONDITIONS_DEC10 "},
		"remaining":{"moves":["DEFOG","CORROSIVEGAS","GRUDGE","HAPPYHOUR","RAZORWIND","TRUMPCARD","PURSUIT","BURNINGJEALOUSY"],"rows":[["MEW","DEFOG",40],["MEW","CORROSIVEGAS",40],["VULPIX","GRUDGE",40],["MEOWTH","HAPPYHOUR",40],["BULBASAUR","RAZORWIND",40],["EEVEE","TRUMPCARD",40],["PIDGEY","PURSUIT",40],["VULPIX","BURNINGJEALOUSY",40],["GROWLITHE","BURNUP",40],["BULBASAUR","NATURALGIFT",40],["KADABRA","PSYCHOSHIFT",40],["DROWZEE","EXPANDINGFORCE",40]],"label":"catalog remaining graph ","marker":"CATALOG_REMAINING_A "},
		"dynamic":{"moves":["WEATHERBALL","TERRAINPULSE","HIDDENPOWER","IONDELUGE","TRICKROOM","METALBURST","GRASSYGLIDE","UPPERHAND","SHELLSIDEARM","TERABLAST","FORESIGHT","ODORSLEUTH","MIRACLEEYE","ICESPINNER","STEELROLLER"],"rows":[["MEW","WEATHERBALL",40],["MEW","TERRAINPULSE",40],["CLEFAIRY","HIDDENPOWER",40],["DROWZEE","TRICKROOM",40],["SQUIRTLE","FORESIGHT",40],["MEW","TERABLAST",40],["MEW","ICESPINNER",40]],"label":"catalog dynamic graph ","marker":"CATALOG_DYNAMIC_DEC10 "},
		"history":{"moves":["ASSURANCE","PAYBACK","REVENGE","STOMPINGTANTRUM","RAGEFIST","FURYCUTTER","ECHOEDVOICE"],"rows":[["MEOWTH","ASSURANCE",24],["TAUROS","PAYBACK",10],["MACHOP","REVENGE",8],["CUBONE","STOMPINGTANTRUM",24],["PRIMEAPE","RAGEFIST",35],["SANDSHREW","FURYCUTTER",12],["JIGGLYPUFF","ECHOEDVOICE",4]],"label":"history recipe ","marker":"NATIVE_HISTORY_DEC10 "},
	}
	var spec:Dictionary=cases[mode]
	var w:=fixture();w.individual.load_kanto()
	for move in spec.moves:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,spec.label+move)
	for row in spec.rows:test_history(row[0],row[1],row[2],mode)
	print(spec.marker,checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_history(species:String,move:String,level:int,mode:String="conditions")->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var sex:="MALE" if species=="TAUROS" and mode=="history" else "GENDERLESS" if species=="MEW" else "FEMALE"
	var first:=w.spawn(species,point(w),sex,false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2 if mode=="history" else 1,0),sex,false,[],true)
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
		if move in spec.tutor_moves or (mode!="history" and move in spec.egg_moves):
			var u=w.individual.unit(a);check(u.learn_move(move),"legal tutor "+move);a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	if not P.knows(w,a,P.native_recipe(w,move)):return
	check(RT.Command.bind_direct(w,a.uid),"native direct "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	var data:Dictionary=w.individual.catalog.get_record("moves",move)
	if move in ["EMBARGO","MAGICROOM","CORROSIVEGAS"]:b.held_item="CHARCOAL"
	if move=="NATURALGIFT":a.held_item="CHERIBERRY"
	if move=="PSYCHOSHIFT":a.status="BURN";a.status_turns=12
	if move=="HIDDENPOWER":check(P.resolved_mix(w,a,P.native_recipe(w,move)).size()==1 and not P.resolved_mix(w,a,P.native_recipe(w,move)).has("NORMAL"),"actual IV type")
	var rule:String=""
	if mode=="history":
		rule=P.Registry.POWER_RULES[move]
		check(RT.native_power(w,a,b,data,rule)==float(data.base_damage),"untriggered baseline "+move)
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var key:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(key):Stamina.ensure(b).cooldowns[key]=Stamina.COOLDOWNS[key]
	b.status="NONE" if move=="PSYCHOSHIFT" else "PARALYSIS" if move=="SMELLINGSALTS" else "SLEEP";b.status_turns=0 if move=="PSYCHOSHIFT" else 3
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
	check(not row.is_empty() and Stamina.valid_cost(row,move) and (row.damage>0 or (mode!="history" and (row.rt.has("field_condition") or row.rt.get("secondary",{}).get("applied",false)))),("actual history contact " if mode=="history" else "actual catalog contact ")+move)
	if row.is_empty():return
	if move=="NATURALGIFT":check(a.held_item=="" and row.rt.natural_gift.type=="FIRE","actual berry spent and type resolved")
	if move=="PSYCHOSHIFT":check(a.status=="NONE" and b.status=="BURN","actual status moved")
	if move=="BURNUP":check(not "FIRE" in RT.TransformSkill.types(w,a),"actual fire type lost")
	if move=="CORROSIVEGAS":check(RT.Items.active_item(w,b)=="" and b.held_item=="CHARCOAL","actual item corrosion")
	if move=="FORESIGHT":check(not P.EnvironmentSkill.active(s,"target:identified_ghost:"+b.uid).is_empty(),"actual revealed target")
	if move=="TRICKROOM":check(not P.EnvironmentSkill.active(s,"tempo").is_empty(),"actual reversed tempo")
	if move in ["FURYCUTTER","ECHOEDVOICE"]:check(RT.native_power(w,a,b,data,rule)==float(data.base_damage)*2.0,"actual consecutive power escalation "+move)
	if move in ["EMBARGO","MAGICROOM"]:check(RT.Items.active_item(w,b)=="" and b.held_item=="CHARCOAL","actual item suppression")
	if move in ["HEALBLOCK","PSYCHICNOISE"]:check(RT.Secondary.heal_blocked(w,b),"actual heal block")
	if move in ["SMELLINGSALTS","WAKEUPSLAP"]:check(b.status=="NONE","actual contact cure")
	if move=="NIGHTMARE":
		var hp:float=b.hp
		for i in range(61):w.advance_realtime(Motor.DT)
		check(b.hp<hp,"real nightmare HP debit")
	var copy:=Model.new();copy.spatial_motion_enabled=true;copy.realtime_combat_enabled=true;copy.continuous_ground_enabled=true;copy.individual.load_kanto()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"history move restore "+move)
