extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	test_toxic("ODDISH","TOXIC",24)
	test_toxic("VENONAT","POISONFANG",41)
	print("NATIVE_TOXIC_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_toxic(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	w.minute=1260
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn("CLEFAIRY",point(w)+Vector2i(2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"real bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		if actor.level<level:
			var exp_target:int=w.individual.Individual.exp_at(level,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"actual EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var p:=P.native_recipe(w,move)
	check(a.moves.any(func(slot):return slot.id==move) and P.knows(w,a,p),"actual level learned "+move)
	check(RT.StatusSkill.immune("TOXIC",move,["POISON"],"","") and RT.StatusSkill.immune("TOXIC",move,["STEEL"],"","") and not RT.StatusSkill.immune("TOXIC",move,["NORMAL"],"",""),"native toxic immunities")
	check(RT.Command.bind_direct(w,a.uid),"native intent "+move)
	check(Combat.start(w,a.uid,b.uid,true),"actual cross species research bout "+move)
	var id:=w.duel_of(a.uid)
	if id=="":return
	for i in range(10):
		w.advance_realtime(0.8)
		if not w.duels.has(id) or w.duels[id].phase=="realtime":break
	if not w.duels.has(id):check(false,"battle interrupted");return
	var s:Dictionary=w.duels[id]
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var key:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(key):Stamina.ensure(b).cooldowns[key]=Stamina.COOLDOWNS[key]
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"ordered "+move)
	if not order.ok:return
	var row:Dictionary={}
	for i in range(500):
		if not w.duels.has(id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"paid terminal "+move)
	if row.is_empty():return
	var state:Dictionary=row.rt.get("status_effect",{})
	check(not state.is_empty() and state.status=="TOXIC" and state.chance==(100 if move=="TOXIC" else 50) and (row.damage==0 if move=="TOXIC" else row.damage>0),"real contact toxic effect "+move)
	if state.get("applied",false):
		check(b.status=="TOXIC" and b.status_turns==12,"canonical status turns "+move)
	else:
		check(move=="POISONFANG" and state.roll>50,"legitimate miss of secondary")
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true;other.individual.load_kanto()
	check(other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native restore "+move)
	if not state.get("applied",false):return
	# Invoke the production biological status tick at actual five-minute
	# boundaries without altering either the HP debit or the status clock.
	var first_minute:int=w.minute
	for i in range(3):
		w.minute=first_minute+5*(i+1)
		RT.StatusSkill.tick(w,b)
	var rows:=w.recent_events("skill_status_damage").filter(func(e):return e.uid==b.uid and e.data.status=="TOXIC")
	check(rows.size()==3 and rows[0].data.stage==1 and rows[1].data.stage==2 and rows[2].data.stage==3,"actual increasing biological damage")
	check(RT.StatusSkill.valid_new_history(w,w.animals,w.events,w.minute),"status history accepts real progressive damage")
	var bad:=w.events.duplicate(true)
	for e in bad:
		if e.kind=="skill_status_damage" and e.uid==b.uid and e.data.status=="TOXIC":
			e.data.stage=12;break
	check(not RT.StatusSkill.valid_new_history(w,w.animals,bad,w.minute),"forged toxicity progression rejected")
