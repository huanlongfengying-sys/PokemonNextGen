extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var confuse:bool="--stage-confusion" in OS.get_cmdline_user_args()
	var w:=fixture();w.individual.load_kanto()
	for move in (["SWAGGER","FLATTER"] if confuse else ["EXPLOSION","SELFDESTRUCT","FINALGAMBIT","MEMENTO","AXEKICK","HIGHJUMPKICK"]):
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,("native compound stage graph " if confuse else "native vital cost graph ")+move)
	for c in ([["MANKEY","SWAGGER",17],["NIDOQUEEN","FLATTER",25]] if confuse else [["GEODUDE","EXPLOSION",36],["GEODUDE","SELFDESTRUCT",24],["MANKEY","FINALGAMBIT",48],["KOFFING","MEMENTO",48]]):
		test_stage(c[0],c[1],c[2],confuse)
	print("NATIVE_STAGE_CONFUSION_DEC10 " if confuse else "NATIVE_COSTS_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_stage(species:String,move:String,level:int,confuse:bool=false)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),"FEMALE",false,[],true)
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
	if confuse:
		check(not row.is_empty() and Stamina.valid_cost(row,move) and row.damage==0,"actual paid stage "+move)
		if row.is_empty():return
		var mb:Dictionary=s.rt.motors[b.uid]
		var stat:="ATTACK" if move=="SWAGGER" else "SPECIAL_ATTACK"
		var expected:=2.0 if move=="SWAGGER" else 1.0
		check(RT.Secondary.stage(s,mb,stat)==expected,"actual target positive stage "+move)
		check(mb.get("confusion_remaining",0)>0 and row.rt.secondary.confusion.after==mb.confusion_remaining,"actual compound confusion "+move)
		var copy:=restored(w)
		check(copy!=null,"compound canonical restore "+move)
		if copy!=null:
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.move==move:e.data.rt.secondary.confusion.after=999;break
			check(not copy.restore(JSON.parse_string(JSON.stringify(bad))),"forged compound confusion rejected "+move)
	else:
		check(not row.is_empty() and Stamina.valid_cost(row,move),"actual paid stage "+move)
		if row.is_empty():return
		check(a.hp==0 and w.recent_events("skill_self_cost").any(func(e):return e.uid==a.uid and e.data.move==move and e.data.after==0),"actual paid self knockout "+move)
		if move=="MEMENTO":check(row.effect=="debuff" and RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==-2.0 and RT.Secondary.stage(s,s.rt.motors[b.uid],"SPECIAL_ATTACK")==-2.0,"actual two stat reductions")
		elif move=="FINALGAMBIT":check(row.damage>0 and row.damage==mini(Vitals.maximum(a),row.hp_before),"real fixed HP damage")
		else:check(row.damage>0,"actual finite explosive damage")
		var copy:=restored(w)
		check(copy!=null,"canonical self cost restore "+move)
		if copy!=null:
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="skill_self_cost" and e.uid==a.uid:e.data.after=1;break
			check(not copy.restore(JSON.parse_string(JSON.stringify(bad))),"forged self cost rejected "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
