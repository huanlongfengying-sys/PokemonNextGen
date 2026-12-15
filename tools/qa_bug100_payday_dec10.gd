extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["PAYDAY"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native volatile graph "+move)
	for c in [["MEOWTH","PAYDAY",20]]:test_guard(c[0],c[1],c[2])
	print("NATIVE_PAYDAY_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_guard(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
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
		if move in spec.tutor_moves:
			var u=w.individual.unit(a);check(u.learn_move(move),"legal tutor "+move);a.merge(u.state,true)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	check(w.Trainer.register(w,"trainer:qa"),"real trainer register")
	w.Trainer.bind(w,a,"trainer:qa","POKEBALL",false)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var k:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(k):Stamina.ensure(b).cooldowns[k]=Stamina.COOLDOWNS[k]
	b.status="SLEEP";b.status_turns=3
	var row:=cast_move(w,s,a,b,move)
	check(not row.is_empty() and Stamina.valid_cost(row,move) and row.damage>0 and b.hp>0,"actual payday hit")
	check(w.Trainer.money(w,"trainer:qa")==0,"no payout before settlement")
	for i in range(40):w.advance_realtime(Motor.DT)
	b.hp=1;b.hp_residual=0.0
	var final_hit:=cast_move(w,s,a,b,"SCRATCH")
	check(not final_hit.is_empty() and final_hit.damage==1,"actual finishing hit")
	for i in range(120):w.advance_realtime(Motor.DT)
	check(b.hp==0 and w.Trainer.money(w,"trainer:qa")==100,"real winning battle funds")
	check(w.recent_events("skill_payday_settled").size()==1,"one settlement")
	w.Trainer.settle_payday(w,s,"knockout")
	check(w.Trainer.money(w,"trainer:qa")==100 and w.recent_events("skill_payday_settled").size()==1,"BUG052 repeated settlement cannot mint funds")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical volatile restore "+move)
	if "--tail" in OS.get_cmdline_user_args():
		var index:int=w.events.find_custom(func(e):return e.kind=="skill_payday")
		check(index>=0,"real historical payout funding")
		while w.biology_pending():w.advance_realtime(Motor.DT)
		if index>=0:
			var count:=500-w.events.size()+index
			for i in range(count):w.Trainer.set_mode(w,"trainer:qa",a.uid,"stay" if i%2==0 else "free")
			check(w.events.size()==500 and w.events[0].kind=="skill_payday","actual event tail retains funding but prunes earlier hit")
			var partial:=Model.new();partial.spatial_motion_enabled=true;partial.realtime_combat_enabled=true;partial.continuous_ground_enabled=true;partial.individual.load_kanto()
			var hit_trim_ok:=partial.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
			w.Trainer.set_mode(w,"trainer:qa",a.uid,"follow")
			check(w.recent_events("skill_payday").is_empty() and w.recent_events("skill_payday_settled").size()==1,"actual event tail retains settlement after funding pruned")
			var tail:=Model.new();tail.spatial_motion_enabled=true;tail.realtime_combat_enabled=true;tail.continuous_ground_enabled=true;tail.individual.load_kanto()
			var fund_trim_ok:=tail.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
			check(hit_trim_ok and fund_trim_ok and tail.Trainer.money(tail,"trainer:qa")==100,"BUG053 bounded history cannot invalidate legitimate earned money")

func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
