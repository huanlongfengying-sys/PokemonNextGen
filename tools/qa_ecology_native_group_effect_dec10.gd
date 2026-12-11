extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	for case in [["MACHOP","LEER",1],["DROWZEE","POISONGAS",17],["JYNX","ICYWIND",11],["CHARIZARD","HEATWAVE",1]]:
		test_group(case[0],case[1],case[2])
	print("NATIVE_GROUP_EFFECT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func restored(w:Model)->Model:
	var other:=Model.new();other.spatial_motion_enabled=true;other.realtime_combat_enabled=true;other.continuous_ground_enabled=true;other.individual.load_kanto()
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func test_group(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	w.minute=1260 if species=="DROWZEE" else 420
	var ids:Array=[]
	for offset in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN]:
		var id:=w.spawn(species,point(w)+offset,"FEMALE",false,[],true)
		if id=="":check(false,"spawn "+move);return
		ids.append(id)
	for uid in ids:
		var actor:Dictionary=w.animals[uid]
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var target_level:int=level if uid==ids[0] else maxi(25,level)
		if actor.level<target_level:
			var exp_target:int=w.individual.Individual.exp_at(target_level,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"actual EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
		for other in ids:
			if other!=uid:actor.relationships[other]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	var a:Dictionary=w.animals[ids[0]]
	if move=="ICYWIND":
		var u=w.individual.unit(a);check(move in w.individual.species(a).tutor_moves and u.learn_move(move),"catalog tutor");a.merge(u.state,true)
	check(P.knows(w,a,P.native_recipe(w,move)) and RT.Group.permits(move),"learned group recipe "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct intent "+move)
	check(Combat.start_group(w,ids),"actual three body group "+move)
	var id:=w.duel_of(a.uid)
	if id=="":return
	var s:Dictionary=w.duels[id]
	for uid in ids.slice(1):
		var b:Dictionary=w.animals[uid]
		for slot in b.moves:
			if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
		for part in w.Profiles.get_profile(b).parts:
			var key:String="CAPABILITY_PART_"+str(part).to_upper()
			if Stamina.COOLDOWNS.has(key):Stamina.ensure(b).cooldowns[key]=Stamina.COOLDOWNS[key]
	var command:=RT.Command.issue_direct(w,a.uid,"move",move,ids[1])
	check(command.ok,"ordered group area "+move)
	if not command.ok:return
	var row:Dictionary={};var copy:Model=null
	for i in range(500):
		if not w.duels.has(id):break
		w.advance_realtime(Motor.DT)
		if copy!=null:copy.advance_realtime(Motor.DT)
		elif releases(w).any(func(e):return e.uid==a.uid and e.data.move==move):copy=restored(w)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and Stamina.valid_cost(row,move),"single paid terminal "+move)
	if row.is_empty():return
	var effects:=w.recent_events("skill_area_contact").filter(func(e):return e.uid==a.uid and e.data.move==move)
	print("GROUP_EFFECT ",move," ",JSON.stringify(effects))
	check(effects.size()==2 and effects[0].data.target!=effects[1].data.target,"two independently settled targets "+move)
	check(row.rt.area_effects.size()==2 and releases(w).filter(func(e):return e.uid==a.uid and e.data.move==move).size()==1,"one debit two contacts "+move)
	for e in effects:
		var b:Dictionary=w.animals[e.data.target]
		if move=="LEER" or move=="ICYWIND":
			var stat:String="DEFENSE" if move=="LEER" else "SPEED"
			check(RT.Secondary.stage(s,s.rt.motors[b.uid],stat)==-1.0,"real stat change "+move)
		elif move=="POISONGAS":
			check(b.status=="POISON" and e.data.damage==0,"real no-damage status "+move)
		else:
			check(e.data.damage>0 and e.data.rt.status_effect.chance==10,"real damage with independent status chance")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and restored(w)!=null,"midwave replay and final restore "+move)
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="skill_area_contact" and e.uid==a.uid and e.data.move==move:
			e.data.rt.area.radius+=999;break
	var verifier:=restored(w)
	check(verifier!=null and not verifier.restore(JSON.parse_string(JSON.stringify(bad))),"forged contact rejected "+move)
	if move=="HEATWAVE":
		var omitted:=w.snapshot()
		for e in omitted.events.duplicate():
			if e.kind=="skill_area_contact" and e.uid==a.uid and e.data.move==move:omitted.events.erase(e)
			elif e.kind=="battle_action" and e.uid==a.uid and e.data.move==move:e.data.rt.area_effects={}
		check(verifier!=null and not verifier.restore(JSON.parse_string(JSON.stringify(omitted))),"missing hit-funded effect record rejected")
