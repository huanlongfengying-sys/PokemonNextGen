extends "res://tools/qa_components24_dec10.gd"
func skill_sediment(g)->void:
	var w=g.ecology
	var wet:=Vector2i(-1,-1);var origin:=Vector2i.ZERO;var target:=Vector2i.ZERO;var bank:=Vector2i.ZERO;var stand_at:=Vector2i.ZERO
	for key in w.water_cells:
		var p:Vector2i=w.pos(w.water_cells[key])
		if w.region_id(p)!=g.map_id or not w.Entities.liquid_at(w,p) or w.AmbientTransport.amount(w,p,"solute")!=0:continue
		for d in w.DIRS:
			var a:Vector2i=p-d
			if not w.inside(a) or not w.walkable(a) or w.resource_at(a)!="" or not w.SpatialMotion.player_clear(w,a,a):continue
			for side in [Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]:
				var c:Vector2i=p+side;var approach:Vector2i=c-d
				if not B.safe_cell(w,c,"ECO_BUILD_SETTLING_TANK") or not w.inside(approach) or not w.walkable(approach) or w.resource_at(approach)!="" or not stand(g,approach):continue
				if not w.DIRS.any(func(v):return w.inside(a+v) and w.walkable(a+v) and w.resource_at(a+v)=="" and a+v!=approach and a+v!=c and w.SpatialMotion.player_clear(w,a+v,a+v)):continue
				wet=p;origin=a;target=p;bank=c;stand_at=approach;break
			if wet.x>=0:break
		if wet.x>=0:break
	check(wet.x>=0,"real water and clear bank for paid skill capture")
	if wet.x<0:return
	g.player_survival.energy=100.0
	check(E.complete(w,g.player_equipment,g.player_survival,"build_settling_tank").ok,"paid skill capture tank")
	var tank:=install(g,"SETTLING_TANK",bank,stand_at)
	check(not tank.is_empty(),"tank physically placed beside water contact")
	if tank.is_empty():return
	var starting_target:=Vector2i(-1,-1)
	for d in w.DIRS:
		var candidate:Vector2i=origin+d
		if w.walkable(candidate) and w.resource_at(candidate)=="" and candidate!=g.cell and w.SpatialMotion.player_clear(w,candidate,candidate):starting_target=candidate;break
	check(starting_target.x>=0,"legal initial sparring site on bank")
	if starting_target.x<0:return
	var venue:=site(g)
	check(venue.x>=0 and stand(g,venue+Vector2i.DOWN*2),"clear native sparring venue")
	w.minute=maxi(w.minute,720)
	var bodies:Array=[]
	for pose in [venue,venue+Vector2i.RIGHT]:
		var uid:String=w.spawn("NIDORANfE",pose,"FEMALE",false,[],true)
		if uid=="":check(false,"native poison resident");return
		var body:Dictionary=w.animals[uid]
		w.individual.update_level(body,40)
		body.size_value=0.0;body.nature="JOLLY";body.activity="rest";body.hunger=5.0;body.thirst=5.0;body.energy=98.0;body.entertainment=0.0;body.social=25.0;body.stress=0.0;body.sleep_pressure=0.0
		var unit=w.individual.unit(body);unit.learn_move("POISONSTING",0);unit.learn_move("TACKLE",1);body.merge(unit.state,true)
		body.hp=w.Realtime.Vitals.maximum(body);body.hp_residual=0.0
		bodies.append(body)
	var a:Dictionary=bodies[0];var b:Dictionary=bodies[1]
	check(not a.is_empty() and not b.is_empty(),"native poison pair")
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var recipe:Dictionary={"base":"POISONSTING","carrier":"line","mix":{"POISON":100}}
	check(w.Realtime.Program.configure(w,a,recipe),"real elemental skill configuration")
	check(clone(w)!=null,"canonical before combat")
	var accepted:bool=w.Combat.start(w,a.uid,b.uid,true)
	check(accepted,"native paid combat begins")
	if not accepted:return
	var session_id:String=w.duel_of(a.uid)
	for i in range(400):
		if not w.duels.has(session_id):break
		if w.duels[session_id].phase=="realtime":break
		w.Combat.tick(w)
		if w.duels.has(session_id) and w.duels[session_id].phase=="realtime":break
		w.advance_realtime(0.05)
	if not w.duels.has(session_id) or w.duels[session_id].phase!="realtime":
		check(false,"native combat enters real time");return
	var s:Dictionary=w.duels[session_id]
	for body in [a,b]:
		body.erase("rt_position");body.erase("rt_walk");body.erase("rt_space");body.cell=w.xy(origin if body.uid==a.uid else starting_target)
	var direction:=Vector2(target-origin).normalized()
	# Explicit aim is a controlled fixture, not AI accuracy. Use native release.
	var back:=origin-(target-origin)*2
	if w.walkable(back) and w.resource_at(back)=="" and w.SpatialMotion.player_clear(w,back,back):b.cell=w.xy(back)
	for body in [a,b]:
		body.erase("rt_space");body.erase("rt_walk");body.erase("rt_position")
	s.slots=[a.cell.duplicate(),b.cell.duplicate()]
	var motor:Dictionary=s.rt.motors[a.uid]
	motor.phase="windup";motor.heading=[direction.x,direction.y];motor.velocity=[0.0,0.0];motor.age=17;motor.intent_tick=int(s.rt.ticks)
	motor.erase("intent_program")
	var chosen:Dictionary=w.Realtime.Program.selected(w,s,a)
	check(chosen.get("mix",{}).get("POISON",0)==100,"actual chosen poison recipe")
	motor.age=maxi(0,w.Realtime.windup_ticks(w,s,a,chosen)-1)
	w.advance_realtime(w.Motor.DT)
	var launched:bool=not motor.attack.is_empty() and s.rt.ticks>=1
	check(launched and not motor.attack.is_empty(),"native paid release toward water on actual combat tick")
	if not launched:return
	print("CAST ",motor.attack.origin," heading ",motor.heading," origin ",origin," water ",target," target ",b.cell)
	var events:Array=[]
	for i in range(160):
		w.advance_realtime(w.Motor.DT)
		events=w.events.filter(func(e):return e.kind=="skill_material_contact" and e.uid==a.uid and e.data.kind=="contaminate_water")
		if not events.is_empty():break
	check(not events.is_empty(),"actual paid carrier contacts existing water")
	if events.is_empty():
		print("LAST ",w.events.filter(func(e):return e.uid==a.uid and e.kind in ["rt_move_released","battle_action","skill_material_contact"]).slice(-4))
		return
	var receipt:Dictionary=events.back().data
	check(receipt.energy>0 and w.events.any(func(e):return e.kind=="rt_move_released" and e.uid==a.uid and e.data.tick>=1 and w.Realtime.Stamina.valid_cost(e.data,e.data.move)),"skill source debited actual stamina")
	w.Combat.finish(w,session_id,"interrupted")
	check(clone(w)!=null,"canonical after real material contact before building settlement")
	var contact:Vector2i=w.pos(receipt.cell)
	var before:int=w.ambient_energy.values().reduce(func(total,row):return total+int(row.get("solute",0)),0)
	var sink:int=w.totals.get("ambient_solute_sink",0)
	# Actual process hourly executes only once at the world timestamp.
	check(int(tank.building.work_at)<w.minute,"existing settlement timestamp is due")
	B.process_hourly(w)
	var gain:int=tank.building.sediment
	check(gain>0 and before-w.ambient_energy.values().reduce(func(total,row):return total+int(row.get("solute",0)),0)==gain and int(w.totals.ambient_solute_sink)-sink==gain,"paid poison enters bounded sediment stock")
	B.process_hourly(w)
	check(tank.building.sediment==gain,"duplicate process rejected")
	check(clone(w)!=null,"stored sediment restores canonical source ledger")
	check(stand(g,stand_at) and g.building_action(tank,"flush_sediment"),"formal sediment release")
	check(tank.building.sediment==0 and int(w.totals.ambient_solute_sink)==sink and w.ambient_energy.values().reduce(func(total,row):return total+int(row.get("solute",0)),0)==before,"flush returns exactly captured solute")
	check(not B.operate(w,g.player_survival,tank,g.cell,"flush_sediment"),"duplicate flush rejected")
	check(clone(w)!=null,"released sediment restores")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	if not "autosave_enabled" in g:check(false,"formal scene load");result();return
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER);bag.add("ECO_PLANK",40);bag.add("ECO_RAW_METAL",40)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	await skill_sediment(g)
	result()
