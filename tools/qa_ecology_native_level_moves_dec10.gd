extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture()
	check(w.individual.load_kanto(),"load actual 151 species catalog")
	var total:=0;var missing:Array=[];var rng:=RandomNumberGenerator.new();rng.seed=243
	for species in w.individual.catalog.tables.species:
		if species=="HUMAN":continue
		var u=w.individual.Individual.new(w.individual.catalog)
		if not u.create(species,1,"qa:"+species,rng):missing.append(species);continue
		var a:Dictionary=u.state;a.custody="wild";a.alive=true
		w.individual.remember_level_moves(a)
		var expected:Dictionary={}
		var source:Dictionary=w.individual.species(a)
		for row in source.moves:
			if int(row[0])<=1:expected[row[1]]=true
		if a.moves.size()!=expected.size() or not a.moves.all(func(m):return expected.has(m.id)):missing.append(species+":initial")
		for level in range(2,101):
			for row in source.moves:
				if int(row[0])==level:expected[row[1]]=true
			if not w.individual.update_level(a,level) or a.moves.size()!=expected.size() or not a.moves.all(func(m):return expected.has(m.id)):
				missing.append(species+":"+str(level));break
		total+=1
	check(total==151 and missing.is_empty(),"all 151 species retain exact cumulative learnsets, every level 1-100 "+str(missing))
	var level_moves:Dictionary={}
	for row in w.individual.catalog.tables.species.values():
		for entry in row.get("moves",[]):level_moves[entry[1]]=true
	var compiled:=0;var registered:=0;var invalid:Array=[]
	for id in level_moves:
		if not P.FORMS.has(id):continue
		registered+=1
		var p:=P.native_recipe(w,id)
		if p.is_empty() or not P.native_valid(w,p) or not P.valid_program(p) or P.compile(P.graph_for(p))!=p or Stamina.cost(id)>Stamina.MAX:invalid.append(id)
		else:compiled+=1
	check(invalid.is_empty(),"registered level moves compile and canonical graph roundtrip "+str(invalid))
	print("NATIVE_COVERAGE ",compiled,"/",level_moves.size()," registered=",registered)
	for case in [["CHARMANDER","FLAMETHROWER",24],["PIKACHU","THUNDERBOLT",36],["PIKACHU","THUNDERWAVE",4],["GEODUDE","ROCKPOLISH",6],["PIKACHU","CHARM",1],["EEVEE","SWIFT",20],["DROWZEE","HYPNOSIS",1]]:
		test_move(case[0],case[1],case[2])
	for case in [["ODDISH","MEGADRAIN",12],["EEVEE","DOUBLEEDGE",50],["MACHOP","DUALCHOP",32],["PIKACHU","ELECTROBALL",12],["MACHOP","SEISMICTOSS",40],["DRATINI","HYPERBEAM",60],["CHARMANDER","SLASH",20]]:
		test_move(case[0],case[1],case[2])
	for case in [["CHARMANDER","FIREFANG",17],["EKANS","ACIDSPRAY",28],["CUBONE","FALSESWIPE",8],["CUBONE","ENDEAVOR",36]]:
		test_move(case[0],case[1],case[2])
	print("NATIVE_LEVEL_MOVES_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_move(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true
	w.individual.load_kanto()
	if species in ["DROWZEE","ODDISH","EKANS"]:w.minute=1260
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"real actors "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		if actor.level<level:
			var target:int=w.individual.Individual.exp_at(level,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,target-int(actor.exp)),"actual EXP learn "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	if move=="HYPNOSIS":
		var legal:Array=w.individual.species(b).abilities
		check("FOREWARN" in legal and RT.StatusSkill.immune("SLEEP",move,w.individual.species(b).types,"INSOMNIA",""),"natural ability immunity and legal nonimmune alternative")
		if "FOREWARN" in legal:b.ability="FOREWARN"
	var p:=P.native_recipe(w,move)
	check(a.moves.any(func(m):return m.id==move) and P.knows(w,a,p),"actual level learned native recipe "+move)
	if p.is_empty():return
	check(RT.Command.bind_direct(w,a.uid),"native intent binding")
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	if P.Registry.VITAL_EXCHANGE.get(move,0)>0:Vitals.harm(w,a,10.0)
	if move=="FALSESWIPE":b.hp=2
	if move=="ENDEAVOR":Vitals.harm(w,a,40.0)
	# Separate contact-effect validation from the evasive-opponent scenario:
	# a sleeping target still has a real body and every release must pay.
	if move in ["FIREFANG","ENDEAVOR"]:
		b.status="SLEEP";b.status_turns=3
	if move in ["DOUBLEEDGE","SEISMICTOSS","DUALCHOP","FIREFANG","ACIDSPRAY","FALSESWIPE","ENDEAVOR"]:
		# An isolated swept-contact experiment: use a legal existing
		# opponent cooldown, not injected hit/damage or an invulnerable actor.
		for slot in b.moves:
			if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
		for part in w.Profiles.get_profile(b).parts:
			var id:String="CAPABILITY_PART_"+str(part).to_upper()
			if Stamina.COOLDOWNS.has(id):Stamina.ensure(b).cooldowns[id]=Stamina.COOLDOWNS[id]
	if move=="ELECTROBALL":
		var native:Dictionary=w.individual.catalog.get_record("moves",move)
		var slow:=RT.native_power(w,a,b,native,"speed_ratio")
		b.ev.SPEED=0;b.iv.SPEED=0;a.ev.SPEED=mini(252,w.individual.Individual.ev_stat_cap(int(a.level)));a.iv.SPEED=31
		check(RT.native_power(w,a,b,native,"speed_ratio")>=slow and slow>=40.0,"variable power uses live speed instead of sentinel 1")
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"known recipe command "+move)
	if not order.ok:return
	var row:Dictionary={}
	for i in range(500):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"paid native terminal "+move)
	if row.is_empty():return
	print("NATIVE_TERMINAL ",move," ",row.effect," ",row.rt.reason)
	check(row.rt.reason in ["contact","boost","combo"],"native actual contact/boost/combo "+move)
	if move=="ROCKPOLISH":check(row.get("rt",{}).get("boost",{}).get("stages",{}).get("SPEED",0)==200,"real boost stages")
	elif move=="THUNDERWAVE":check(row.get("rt",{}).has("status_effect") and row.damage==0,"status-only never damages")
	elif move=="HYPNOSIS":check(row.get("rt",{}).get("status_effect",{}).get("applied",false) and b.status=="SLEEP" and row.damage==0,"real sleep from learned technique")
	elif move=="CHARM":check(row.get("rt",{}).get("secondary",{}).get("after",0)==2 and RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==-2.0 and row.damage==0,"real two-stage debuff without HP damage")
	elif RT.Combo.count(move)>0:
		check(row.get("combo_damage",0)>0 and RT.Combo.actual_rows(w.events,row.rt.combo_hits,a.uid,b.uid,s.id,int(row.rt.attack),move),"actual paid independent combo strikes")
	elif P.Registry.VITAL_EXCHANGE.has(move):
		var events:Array=w.events.filter(func(e):return e.kind=="skill_vital_exchange" and e.uid==a.uid and e.data.move==move)
		check(events.size()==1 and row.damage>0 and (events[0].data.after>events[0].data.before if P.Registry.VITAL_EXCHANGE[move]>0 else events[0].data.after<events[0].data.before),"actual hit-funded vital exchange")
	elif move=="SEISMICTOSS":check(row.damage==mini(int(a.level),int(row.hp_before)),"fixed damage from actual level")
	elif move=="HYPERBEAM":
		check(row.damage>0 and Stamina.recharging(a) and not Stamina.available(a,"TACKLE"),"recharge blocks other releases")
	elif move=="FIREFANG":check(row.damage>0 and row.rt.get("secondary",{}).get("chance",0)==10 and row.rt.get("status_effect",{}).get("chance",0)==10,"two independent real hit secondary rolls")
	elif move=="ACIDSPRAY":check(row.damage>0 and row.rt.get("secondary",{}).get("after",0)==2,"actual two-stage special defense reduction")
	elif move=="FALSESWIPE":check(row.damage==1 and b.hp==1,"real hit preserves one HP")
	elif move=="ENDEAVOR":check(row.damage>0 and b.hp==a.hp,"real hit equalizes HP")
	else:check(row.damage>0,"actual HP damage "+move)
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true
	other.individual.load_kanto()
	check(other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native history restore "+move)
