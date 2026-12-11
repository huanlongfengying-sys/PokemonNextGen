extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	var p:=P.native_recipe(w,"MIRRORCOAT")
	check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"mirror coat uses native graph")
	test_counter("VOLTORB","MIRRORCOAT",50,"THUNDERSHOCK")
	print("NATIVE_MIRRORCOAT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_counter(species:String,move:String,level:int,prior:String)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"GENDERLESS",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(2,0),"GENDERLESS",false,[],true)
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
	check(RT.Counter.offer(w,s,a,move).is_empty(),"no actual damage cannot reflect")
	a.status="SLEEP";a.status_turns=2
	check(RT.Command.bind_direct(w,b.uid),"direct prior source")
	check(P.knows(w,b,P.native_recipe(w,prior)) and RT.Command.issue_direct(w,b.uid,"move",prior,a.uid).ok,"real special prior action")
	var earlier:Dictionary={}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==b.uid and e.data.move==prior:earlier=e.data;break
		if not earlier.is_empty():break
	check(not earlier.is_empty() and earlier.damage>0 and Stamina.valid_cost(earlier,prior),"actual preceding special hit")
	if earlier.is_empty() or earlier.damage<=0:return
	check(RT.Counter.offer(w,s,a,"COUNTER").is_empty() and RT.Counter.offer(w,s,a,move).amount==earlier.damage,"shared counter category distinguishes physical and special")
	while w.biology_pending():w.advance_realtime(Motor.DT)
	check(RT.Command.bind_direct(w,a.uid),"source control")
	b.status="SLEEP";b.status_turns=3
	for i in range(160):
		if a.status=="NONE" and s.rt.motors[a.uid].phase=="ready" and not w.biology_pending():break
		w.advance_realtime(Motor.DT)
	b.status="SLEEP";b.status_turns=3
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"actual mirror coat command")
	var row:Dictionary={}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not row.is_empty() and row.damage>0 and row.damage==2*earlier.damage and Stamina.valid_cost(row,move),"actual paid special reflection")
	if row.is_empty():return
	check(row.rt.counter.amount==earlier.damage and hits(w).any(func(e):return RT.Counter.matches(row.rt.counter,e,a.uid,s.id)),"prior real damage receipt")
	var copy:=restored(w)
	check(copy!=null,"special counter canonical restore")
	if copy!=null:
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="rt_move_released" and e.data.move==move:e.data.counter.amount+=3;break
		check(not copy.restore(JSON.parse_string(JSON.stringify(bad))),"forged special counter rejected")
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
