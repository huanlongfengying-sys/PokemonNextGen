extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["REFRESH","WISH","COACHING","AROMATICMIST","ROTOTILLER","DRAGONCHEER","TORMENT","ENTRAINMENT","SIMPLEBEAM","THROATCHOP","EERIESPELL","METEORBEAM"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"catalog support graph "+move)
	for c in [["SQUIRTLE","REFRESH",40],["CLEFAIRY","WISH",40],["MEOWTH","TORMENT",40],["SANDSHREW","THROATCHOP",40],["PSYDUCK","SIMPLEBEAM",40],["CLEFAIRY","METEORBEAM",40]]:test_history(c[0],c[1],c[2])
	test_water_trait()
	print("CATALOG_SUPPORT_DEC10 ",checks," failures=",failures)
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
	if move=="REFRESH":a.status="BURN";a.status_turns=3
	if move=="WISH":Vitals.harm(w,a,35)
	if move=="ENTRAINMENT":
		var opts:Array=w.individual.species(b).abilities
		if opts.size()>1:b.ability=opts[1] if a.ability==opts[0] else opts[0]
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
	if move=="REFRESH":check(a.status=="NONE","burn actually cured")
	if move=="WISH":
		var hp:float=float(a.hp)+a.hp_residual
		for i in range(121):w.advance_realtime(Motor.DT)
		check(float(a.hp)+a.hp_residual>hp and w.recent_events("skill_wish_healed").size()==1,"actual delayed vitality")
	if move in ["TORMENT","THROATCHOP"]:
		var mode:="torment" if move=="TORMENT" else "silence"
		check(RT.Secondary.restricted(s,b.uid,mode),"actual target restriction "+mode)
	if move=="METEORBEAM":check(RT.Secondary.stage_vector(s,s.rt.motors[a.uid]).SPECIAL_ATTACK==1.0,"actual charge special stage")
	var copy:=Model.new();copy.spatial_motion_enabled=true;copy.realtime_combat_enabled=true;copy.continuous_ground_enabled=true;copy.individual.load_kanto()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"history move restore "+move)

func test_water_trait()->void:
	var species:="SEEL";var move:="ENTRAINMENT";var level:=40
	var w:=Model.new();w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;w.environment_enabled=true;w.setup();w.animals.clear();w.tribes.clear();w.activities.clear();w.minute=420;w.individual.load_kanto()
	for r in w.resources.values():r.occupants.clear()
	var p:=point(w);var q:=p+Vector2i.RIGHT
	if move=="ENTRAINMENT":
		var found:=false
		for wet in w.water_cells.values():
			var at:Vector2i=w.pos(wet)
			if w.Entities.water_depth(w,at)<2 or not w.Entities.liquid_at(w,at):continue
			for dir in [Vector2i.RIGHT,Vector2i.LEFT]:
				var dest:Vector2i=at+dir
				if w.Entities.water_depth(w,dest)>=2 and w.Entities.liquid_at(w,dest):p=at;q=dest;found=true;break
			if found:break
		check(found,"actual deep liquid")
		if not found:return
	var first:=w.spawn(species,p,"FEMALE",false,[],true)
	var second:=w.spawn("HORSEA",q,"FEMALE",false,[],true)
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
		if move in spec.tutor_moves or move in spec.egg_moves:
			var u=w.individual.unit(a);check(u.learn_move(move),"legal tutor "+move);a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	check(w.Trainer.register(w,"trainer:qa"),"trainer register")
	w.Trainer.bind(w,a,"trainer:qa","POKEBALL",false)
	var s:Dictionary={}
	if Combat.start_spatial(w,a,b,"trainer:qa"):s=w.duels[w.duel_of(a.uid)]
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var k:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(k):Stamina.ensure(b).cooldowns[k]=Stamina.COOLDOWNS[k]
	b.status="SLEEP";b.status_turns=3
	var prior:String=RT.TransformSkill.ability(b)
	check(prior!=RT.TransformSkill.ability(a),"distinct real abilities")
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and Stamina.valid_cost(row,move) and row.rt.get("secondary",{}).get("applied",false),"real paid aquatic trait")
	check(RT.TransformSkill.ability(b)==RT.TransformSkill.ability(a),"actual ability projection")
	var o:=Model.new();o.size_variation_enabled=true;o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.continuous_space_enabled=true;o.environment_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"aquatic trait canonical restore")
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
