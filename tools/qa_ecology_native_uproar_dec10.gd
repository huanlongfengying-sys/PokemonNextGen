extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["UPROAR"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native volatile graph "+move)
	for c in [["MANKEY","UPROAR",30]]:test_guard(c[0],c[1],c[2])
	print("NATIVE_UPROAR_DEC10 ",checks," failures=",failures)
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
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var k:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(k):Stamina.ensure(b).cooldowns[k]=Stamina.COOLDOWNS[k]
	b.status="SLEEP";b.status_turns=3
	check(RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok,"actual uproar order")
	var paid:Dictionary={}
	for i in range(100):
		w.advance_realtime(Motor.DT)
		for e in releases(w):
			if e.uid==a.uid and e.data.move==move:paid=e.data;break
		if not paid.is_empty():break
	check(not paid.is_empty() and Stamina.valid_cost(paid,move),"actual paid uproar")
	if paid.is_empty():return
	check(b.status=="NONE" and b.status_turns==0,"actual wake on paid release")
	check(P.EnvironmentSkill.status_guard(w,b,"SLEEP").get("kind")=="uproar","active sleep blocking")
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical active restore")
	for i in range(220):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.uid==a.uid and e.data.move==move):break
	var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==move)
	check(rows.size()==1 and rows[0].data.rt.combo_hits.size()>0,"actual repeated attack")
	check(P.EnvironmentSkill.status_guard(w,b,"SLEEP").is_empty(),"sleep guard ends")
	var z:=Model.new();z.spatial_motion_enabled=true;z.realtime_combat_enabled=true;z.continuous_ground_enabled=true;z.individual.load_kanto()
	check(z.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical completed restore")
