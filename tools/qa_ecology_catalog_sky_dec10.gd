extends "res://tools/qa_ecology_native_level_moves_dec10.gd"
func run()->void:
	var below:bool="--subsurface" in OS.get_cmdline_user_args()
	var w:=fixture();w.individual.load_kanto()
	for move in (["DIG","DIVE"] if below else ["FLY","BOUNCE"]):
		var p:=P.native_recipe(w,move)
		check(not p.is_empty() and P.native_valid(w,p) and P.compile(P.graph_for(p))==p,"native volatile graph "+move)
	for c in ([["SANDSHREW","DIG",50],["SEEL","DIVE",50]] if below else [["PIDGEY","FLY",50],["CLEFAIRY","BOUNCE",50]]):test_guard(c[0],c[1],c[2],below)
	print("NATIVE_MEDIUM_DEC10 " if below else "CATALOG_SKY_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_guard(species:String,move:String,level:int,below:bool=false)->void:
	var w:=Model.new();w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;w.environment_enabled=true;w.setup();w.animals.clear();w.tribes.clear();w.activities.clear();w.minute=420;w.individual.load_kanto()
	for r in w.resources.values():r.occupants.clear()
	var p:=point(w);var q:=p+Vector2i.RIGHT
	if move=="DIVE":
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
	var second:=w.spawn("HORSEA" if move=="DIVE" else species,q,"FEMALE",false,[],true)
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
	check(not RT.SpaceSkill.medium_offer(w,s,a,move).is_empty(),"legal physical medium route")
	while w.biology_pending():w.advance_realtime(Motor.DT)
	var order:=RT.Command.issue_direct(w,a.uid,"move",move,b.uid)
	check(order.ok,"actual ordered "+move+" "+str(order))
	var depth:=0.0;var attempted:=false;var row:Dictionary={}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		depth=minf(depth,Motor.point3(w,a).z) if below else maxf(depth,Motor.point3(w,a).z)
		if move=="DIVE" and a.has("rt_space") and i%15==0:print("DIVE DEBUG ",i," ",a.rt_space)
		if (depth<=-0.5 if below else depth>=0.5) and not attempted:
			attempted=true
			var mid:=Model.new();mid.size_variation_enabled=true;mid.spatial_motion_enabled=true;mid.realtime_combat_enabled=true;mid.continuous_ground_enabled=true;mid.continuous_space_enabled=true;mid.environment_enabled=true;mid.individual.load_kanto()
			check(mid.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"real subsurface restore "+move)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:row=e.data;break
		if not row.is_empty():break
	check(depth<=-0.5 if below else depth>=0.5,"real subsurface travel "+move)
	check(not row.is_empty() and Stamina.valid_cost(row,move),"paid native action "+move)
	if not row.is_empty():print("RESULT ",move," ",row);check(row.damage>0 and row.rt.medium.completed and Motor.point3(w,a).z==0,"actual emergence then hit "+move)
	var o:=Model.new();o.size_variation_enabled=true;o.spatial_motion_enabled=true;o.realtime_combat_enabled=true;o.continuous_ground_enabled=true;o.continuous_space_enabled=true;o.environment_enabled=true;o.individual.load_kanto()
	check(o.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"canonical medium restore "+move)

func cast_move(w:Model,s:Dictionary,a:Dictionary,b:Dictionary,move:String)->Dictionary:
	while w.biology_pending():w.advance_realtime(Motor.DT)
	if not RT.Command.issue_direct(w,a.uid,"move",move,b.uid).ok:return {}
	for i in range(350):
		if not w.duels.has(s.id):break
		w.advance_realtime(Motor.DT)
		for e in results(w):
			if e.uid==a.uid and e.data.move==move:return e.data
	return {}
