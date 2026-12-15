extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var support:bool="--support-switch" in OS.get_cmdline_user_args()
	var w:=fixture();w.individual.load_kanto()
	for move in (["BATONPASS","HEALINGWISH"] if support else ["FLIPTURN","UTURN","VOLTSWITCH","PARTINGSHOT"]):
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native volatile graph "+move)
	for c in ([["EEVEE","BATONPASS",50],["CLEFAIRY","HEALINGWISH",50]] if support else [["SQUIRTLE","FLIPTURN",50],["MEOWTH","UTURN",50],["PIKACHU","VOLTSWITCH",50],["MEOWTH","PARTINGSHOT",50]]):test_guard(c[0],c[1],c[2],support)
	print("NATIVE_SWITCH_DEC10 " if support else "CATALOG_SWITCH_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_guard(species:String,move:String,level:int,support:bool=false)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.continuous_space_enabled=true;w.individual.load_kanto()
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
		if move in spec.tutor_moves or (not support and move in spec.egg_moves):
			var u=w.individual.unit(a);check(u.learn_move(move),"legal tutor "+move);a.merge(u.state,true)
	if move=="BATONPASS":
		var u=w.individual.unit(a);check(u.learn_move("DOUBLETEAM"),"learn real boost");a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	check(w.Trainer.register(w,"trainer:qa"),"trainer register")
	w.Trainer.bind(w,a,"trainer:qa","POKEBALL",false)
	var rid:=w.spawn(species,point(w)+Vector2i(3,0),"FEMALE",false,[],true)
	var r:Dictionary=w.animals[rid]
	for k in ["energy","hunger","thirst","entertainment","social","stress","size_value","nature"]:r[k]=a[k]
	r.relationships[b.uid]=a.relationships[b.uid].duplicate(true);b.relationships[r.uid]=a.relationships[b.uid].duplicate(true)
	w.Trainer.bind(w,r,"trainer:qa","POKEBALL",true)
	if move=="HEALINGWISH":r.hp=1;r.hp_residual=0.0;r.status="POISON";r.status_turns=3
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
	if move=="BATONPASS":
		var boost:=cast_move(w,s,a,b,"DOUBLETEAM");check(not boost.is_empty() and Stamina.valid_cost(boost,"DOUBLETEAM"),"actual paid boost before passing")
		for i in range(25):w.advance_realtime(Motor.DT)
		check(RT.Secondary.stage_vector(s,s.rt.motors[a.uid]).EVASION>0.01,"nonzero source stage")
	var hp:float=float(a.hp)+a.hp_residual
	print("OFFER ",w.Trainer.switch_offer(w,s,a,move)," READY ",RT.native_ready(r)," MOBILE ",w.Profiles.mobile(r)," CONTACT ",w.Trainer.contact(w,"trainer:qa",w.pos(a.trainer_anchor),a,6))
	var row:=cast_move(w,s,a,b,move)
	if row.is_empty():print("SWITCH EVENTS ",w.events.slice(-8))
	check(not row.is_empty() and Stamina.valid_cost(row,move) and (support or row.damage>0 or row.rt.get("secondary",{}).get("applied",false)),"actual paid "+move)
	if row.is_empty():return
	var f:Dictionary=row.rt.get("field_condition",{})
	check(not f.is_empty() and P.EnvironmentSkill.valid_state(f),"valid volatile state")
	if f.is_empty():return
	for i in range(20):w.advance_realtime(Motor.DT)
	check(a.has("containment") and not r.has("containment"),"actual recall and replacement")
	check(w.duel_of(r.uid)!="" and w.duel_of(r.uid)==w.duel_of(b.uid),"continued spatial bout")
	if move=="BATONPASS" and w.duel_of(r.uid)!="":
		var ns:Dictionary=w.duels[w.duel_of(r.uid)];check(RT.Secondary.stage_vector(ns,ns.rt.motors[r.uid]).EVASION==1.0,"real replacement inherited nonzero stage")
	check(a.hp==0 and r.hp==Vitals.maximum(r) and r.status=="NONE" if move=="HEALINGWISH" else a.hp>0,"wish sacrifice and restoration or pass")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.continuous_space_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical volatile restore "+move)
func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	print("ORDER ",order," recipe ",P.native_recipe(w,move)," executable ",P.executable(w,s,a,P.native_recipe(w,move)))
	if not order.ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
