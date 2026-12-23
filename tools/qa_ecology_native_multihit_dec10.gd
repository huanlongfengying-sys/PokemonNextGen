extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var repeated:bool="--repeat" in OS.get_cmdline_user_args()
	var w:=fixture();w.individual.load_kanto()
	for move in (["OUTRAGE","THRASH","PETALDANCE","ROLLOUT"] if repeated else ["BONEMERANG","BONERUSH","BULLETSEED","ICICLESPEAR","PINMISSILE","ROCKBLAST"]):
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.compile(P.graph_for(p))==p and P.native_valid(w,p),("native repeated graph " if repeated else "native ranged multihit ")+move)
		if not repeated and move!="BONEMERANG":
			var counts:Dictionary={}
			for seed in range(1,80):
				w.rng.seed=seed
				var n:=RT.Combo.choose(w,{"ability":"NONE"},move)
				counts[n]=true
			check(counts.size()==4 and RT.Combo.choose(w,{"ability":"SKILLLINK"},move)==5,"real two to five distribution "+move)
	for c in ([["MANKEY","OUTRAGE",44],["MANKEY","THRASH",29],["ODDISH","PETALDANCE",40],["LICKITUNG","ROLLOUT",25]] if repeated else [["CUBONE","BONEMERANG",40],["CUBONE","BONERUSH",29],["EXEGGCUTE","BULLETSEED",30],["JOLTEON","PINMISSILE",35],["GEODUDE","ROCKBLAST",30]]):
		test_combo(c[0],c[1],c[2],repeated)
	print("NATIVE_REPEAT_DEC10 " if repeated else "NATIVE_MULTIHIT_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_combo(species:String,move:String,level:int,repeated:bool=false)->void:
	var w:=fixture();w.continuous_ground_enabled=true;w.individual.load_kanto()
	var first:=w.spawn(species,point(w),"FEMALE",false,[],true)
	var second:=w.spawn(species,point(w)+Vector2i(1 if repeated else 2,0),"FEMALE",false,[],true)
	check(w.animals.has(first) and w.animals.has(second),"actual bodies "+move)
	if not w.animals.has(first) or not w.animals.has(second):return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[second]
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.entertainment=45.0;actor.social=25.0;actor.stress=0.0;actor.size_value=0.0;actor.nature="JOLLY"
		var lv:int=level if actor.uid==first else 75
		if actor.level<lv:
			var exp_target:int=w.individual.Individual.exp_at(lv,str(w.individual.species(actor).growth_rate))
			check(w.individual.add_experience(actor,exp_target-int(actor.exp)),"real EXP "+move)
		actor.hp=Vitals.maximum(actor);actor.hp_residual=0.0
	for t in [420,720,1260]:
		if Combat.Climate.active(w,a,t) and Combat.Climate.active(w,b,t):w.minute=t;break
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(P.knows(w,a,P.native_recipe(w,move)),"actual learned "+move)
	check(RT.Command.bind_direct(w,a.uid),"direct "+move)
	var s:=start(w,a,b)
	check(not s.is_empty(),"actual spar "+move)
	if s.is_empty():return
	for slot in b.moves:
		if Stamina.COOLDOWNS.has(slot.id):Stamina.ensure(b).cooldowns[slot.id]=Stamina.COOLDOWNS[slot.id]
	for part in w.Profiles.get_profile(b).parts:
		var key:String="CAPABILITY_PART_"+str(part).to_upper()
		if Stamina.COOLDOWNS.has(key):Stamina.ensure(b).cooldowns[key]=Stamina.COOLDOWNS[key]
	b.status="SLEEP";b.status_turns=3
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"ordered "+move)
	if not order.ok:return
	var paid:Dictionary={};var row:Dictionary={};var copy:Model=null
	for i in range(600):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		if copy!=null:copy.advance_realtime(Motor.DT)
		if paid.is_empty():
			for e in releases(w):
				if e.uid==a.uid and e.data.move==move:
					paid=e.data;copy=restored(w)
					if repeated and copy!=null:RT.Command.bind_direct(copy,a.uid)
					break
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(not paid.is_empty() and RT.Combo.valid_count(move,paid.get("combo_count")),"paid actual count "+move)
	check(not row.is_empty() and Stamina.valid_cost(row,move),"one terminal "+move)
	if row.is_empty():return
	print("MULTIHIT ",move," n=",paid.combo_count," rows=",row.rt.combo_hits)
	check(row.rt.combo_hits.size()>=2 and row.rt.combo_hits.size()<=int(paid.combo_count) and RT.Combo.actual_rows(w.events,row.rt.combo_hits,a.uid,b.uid,s.id,int(row.rt.attack),move),"independent swept hits "+move)
	if repeated and move in RT.Combo.RAMPAGE:
		print("RAMPAGE END ",move," ",row.rt.reason," ",row.rt.get("combo_confusion",{})," ",row.rt.tick," ability=",a.ability)
		check(row.rt.has("combo_confusion") and RT.Secondary.valid_confusion(row.rt.combo_confusion) if row.rt.reason=="combo" else not row.rt.has("combo_confusion"),"completion-only confusion, interruption does not fabricate it")
	if repeated and move=="ROLLOUT" and row.rt.combo_hits.size()>=2:check(row.rt.combo_hits[1].amount>row.rt.combo_hits[0].amount,"actual escalating power")
	check(releases(w).filter(func(e):return e.uid==a.uid and e.data.move==move).size()==1,"one SP debit "+move)
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and restored(w)!=null,"exact replay "+move)
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="rt_move_released" and e.uid==a.uid and e.data.move==move:e.data.combo_count=99;break
	var verifier:=restored(w)
	check(verifier!=null and not verifier.restore(JSON.parse_string(JSON.stringify(bad))),"forged count rejected "+move)
func restored(w:Model)->Model:
	var o:=Model.new();o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.individual.load_kanto()
	return o if o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
