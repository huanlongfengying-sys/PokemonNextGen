extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	for move in ["COVET","THIEF","PLUCK","PLAYNICE"]:
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native item/debuff recipe "+move)
	for c in [["JIGGLYPUFF","COVET",15],["DODUO","PLUCK",25],["PIKACHU","PLAYNICE",20],["MEOWTH","THIEF",30]]:
		test_item(c[0],c[1],c[2])
	print("NATIVE_ITEM_CONTACT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_item(species:String,move:String,level:int)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(1 if move=="PLUCK" else 2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"real bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var lv:int=level if actor.uid==first else 65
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
	if move!="PLAYNICE":b.held_item="ORANBERRY" if move=="PLUCK" else "CHARCOAL"
	if move=="PLUCK":Vitals.harm(w,a,15.0)
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"real spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var key:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(key):Stamina.ensure(b).cooldowns[key]=Stamina.COOLDOWNS[key]
	if move!="PLAYNICE":b.status="SLEEP";b.status_turns=3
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
	check(not row.is_empty() and Stamina.valid_cost(row,move),"real paid terminal "+move)
	if row.is_empty():return
	if move=="PLAYNICE":
		check(row.damage==0 and RT.Secondary.stage(s,s.rt.motors[b.uid],"ATTACK")==-1.0,"actual non-damaging attack debuff")
	elif move=="PLUCK":
		var events:=w.recent_events("skill_item_consumed").filter(func(e):return e.uid==a.uid and e.data.owner==b.uid and e.data.reason=="bugbite")
		check(row.damage>0 and b.held_item=="" and events.size()==1 and events[0].data.after>events[0].data.before,"actual opponent berry consumed once and HP recovered")
	else:
		var events:=w.recent_events("skill_item_transfer").filter(func(e):return e.uid==a.uid and e.data.owner==b.uid and e.data.move==move)
		check(row.damage>0 and a.held_item=="CHARCOAL" and b.held_item=="" and events.size()==1,"real item ownership transferred once "+move)
	var copy:=restored(w)
	check(copy!=null,"canonical item restore "+move)
	if copy!=null and move in ["COVET","THIEF"]:
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_item_transfer" and e.uid==a.uid:e.data.hit+=999;break
		check(not copy.restore(JSON.parse_string(JSON.stringify(bad))),"forged item transfer rejected "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	return o if o.restore(snap) else null
