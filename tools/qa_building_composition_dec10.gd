extends "res://tools/qa_building_components_dec10.gd"
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func complete_space(g,a:Dictionary)->void:
	for i in range(6000):
		if not a.has("rt_space"):break
		g.ecology.Motor.advance_space(g.ecology,a)
		if i%120==0:await process_frame
	g.native_avatar.sync_view(g)
func hoist_test(g)->void:
	var w=g.ecology
	for recipe in ["build_stairs","build_platform","build_chest","build_chest","build_pulley"]:
		g.player_survival.energy=100.0
		check(E.complete(w,g.player_equipment,g.player_survival,recipe).ok,"paid hoist "+recipe)
	var p:=site(g)
	check(p.x>=0,"clear upper cargo site")
	if p.x<0:return
	var stairs:=install(g,"STAIRS",p,p+Vector2i.DOWN)
	var deck:=install(g,"PLATFORM",p+Vector2i.RIGHT,p+Vector2i(1,-1))
	var pulley:=install(g,"PULLEY",p+Vector2i(1,1),p+Vector2i(0,1))
	var lower:=install(g,"CHEST",p+Vector2i(2,1),p+Vector2i(3,1))
	check([stairs,deck,pulley,lower].all(func(r):return not r.is_empty()),"ground and raised cargo endpoints installed")
	if [stairs,deck,pulley,lower].any(func(r):return r.is_empty()):return
	check(stand(g,p+Vector2i.LEFT),"legal stair approach")
	var a:Dictionary=g.native_avatar.body(g)
	check(menu(g,stairs,"resource_build_deck") and a.has("rt_space"),"actual body queues climb to attachment")
	if not a.has("rt_space"):return
	await complete_space(g,a)
	check(a.attached==stairs.id and stairs.occupants.has(a.uid),"original motor owns upper attachment")
	g.player_survival.energy=100.0
	check(B.place(w,g.player_survival,"ECO_BUILD_CHEST",p+Vector2i.RIGHT,g.cell),"place storage from physically attached upper level")
	var higher:=B.upper_at(p+Vector2i.RIGHT,w.resources)
	check(not higher.is_empty(),"upper storage has separate canonical owner")
	if higher.is_empty():return
	# Same finite decay law on every level, and no repeated debit in one day.
	var food_bag=T.bag(w,T.PLAYER);food_bag.add("ORANBERRY",10);w.trainers[T.PLAYER].bag=food_bag.snapshot()
	check(B.transfer(w,higher,g.cell,"ORANBERRY",10,true),"store finite food on upper level")
	var old_min:int=w.minute;w.minute=ceili(float(old_min+1)/1440.0)*1440
	B.storage_hourly(w,higher);B.storage_hourly(w,higher)
	check(higher.building.storage.get("ORANBERRY",0)==9,"upper food spoils once per day")
	check(B.transfer(w,higher,g.cell,"ORANBERRY",9,false),"retrieve remaining upper food")
	# Keep the fixture clock monotonic so the canonical spoilage receipt remains valid.
	check(g.native_avatar.step_input(g,Vector2i.LEFT),"native body leaves stair attachment")
	await complete_space(g,a)
	check(a.attached=="" and not stairs.occupants.has(a.uid),"attachment released on actual descent")
	check(stand(g,p+Vector2i(3,1)) and B.transfer(w,lower,g.cell,"ECO_WOOD",2,true),"funded two cargo units")
	check(stand(g,p+Vector2i(0,1)) and menu(g,pulley,"resource_build_configure:2"),"select vertical haul")
	check(menu(g,pulley,"resource_build_crank") and lower.building.storage.get("ECO_WOOD",0)==1 and higher.building.storage.get("ECO_WOOD",0)==1,"paid hoist moves one actual unit upward")
	check(menu(g,pulley,"resource_build_configure:3") and menu(g,pulley,"resource_build_crank") and lower.building.storage.get("ECO_WOOD",0)==2 and higher.building.storage.is_empty(),"same attachment and transfer lowers cargo without duplication")
	check(clone(w)!=null,"upper hoist and attachment ledger restore")
	await capture_day(g,"building_hoist_dec10")
## Actual paid carrier to existing water, then the same ambient capture used
## by weather. Only the isolated fixture chooses starting actor positions.
func skill_charge(g)->void:
	var w=g.ecology
	var wet:=Vector2i(-1,-1);var origin:=Vector2i.ZERO;var target:=Vector2i.ZERO;var bank:=Vector2i.ZERO;var stand_at:=Vector2i.ZERO
	for key in w.water_cells:
		var p:Vector2i=w.pos(w.water_cells[key])
		if not w.Entities.liquid_at(w,p) or w.AmbientTransport.amount(w,p,"charge")!=0:continue
		for d in w.DIRS:
			var a:Vector2i=p-d;var b:Vector2i=p+d
			if not w.inside(a) or not w.inside(b) or not w.walkable(a) or not w.walkable(b) or w.resource_at(a)!="" or w.resource_at(b)!="":continue
			if w.region_id(a)!=g.map_id or w.region_id(b)!=g.map_id:continue
			for side in [Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]:
				var c:Vector2i=p+side;var s:Vector2i=a+side
				if not B.safe_cell(w,c,"ECO_BUILD_BATTERY") or not w.walkable(s) or w.resource_at(s)!="" or not w.SpatialMotion.player_clear(w,a,a) or not w.SpatialMotion.player_clear(w,b,b):continue
				if not stand(g,s):continue
				wet=p;origin=a;target=b;bank=c;stand_at=s;break
			if wet.x>=0:break
		if wet.x>=0:break
	check(wet.x>=0,"real narrow water and clear bank for paid skill capture")
	if wet.x<0:return
	g.player_survival.energy=100.0
	check(E.complete(w,g.player_equipment,g.player_survival,"build_battery").ok,"paid skill capture battery")
	var battery:=install(g,"BATTERY",bank,stand_at)
	check(not battery.is_empty(),"battery physically placed beside water contact")
	if battery.is_empty():return
	var starting_target:=Vector2i(-1,-1)
	for d in w.DIRS:
		var candidate:Vector2i=origin+d
		if w.walkable(candidate) and w.resource_at(candidate)=="" and candidate!=g.cell and w.SpatialMotion.player_clear(w,candidate,candidate):starting_target=candidate;break
	check(starting_target.x>=0,"legal initial sparring site on bank")
	if starting_target.x<0:return
	var a:=actor(w,origin,40,"THUNDERSHOCK")
	var b:=actor(w,starting_target,40,"THUNDERSHOCK")
	check(not a.is_empty() and not b.is_empty(),"real Pikachu and target")
	if a.is_empty() or b.is_empty():return
	var unit=w.individual.unit(a);unit.learn_move("SHADOWBALL",0);a.merge(unit.state,true)
	var other=w.individual.unit(b);other.learn_move("TACKLE",0);b.merge(other.state,true)
	b.moves=[w.Realtime.pp_entry(b,"TACKLE").duplicate(true)]
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"ELECTRIC":100}}
	check(w.Realtime.Program.configure(w,a,recipe),"real elemental skill configuration")
	var accepted:bool=w.Combat.start(w,a.uid,b.uid)
	check(accepted,"native paid combat begins")
	if not accepted:return
	var session_id:String=w.duel_of(a.uid)
	for i in range(10):
		if not w.duels.has(session_id):break
		if w.duels[session_id].phase=="realtime":break
		w.advance_realtime(0.8)
	if not w.duels.has(session_id) or w.duels[session_id].phase!="realtime":
		check(false,"native combat enters real time");return
	var s:Dictionary=w.duels[session_id]
	for body in [a,b]:
		body.erase("rt_position");body.cell=w.xy(origin if body.uid==a.uid else target)
	var direction:=Vector2(target-origin).normalized()
	var motor:Dictionary=s.rt.motors[a.uid]
	motor.phase="windup";motor.heading=[direction.x,direction.y];motor.age=17;motor.intent_tick=int(s.rt.ticks)
	var events:Array=[]
	for i in range(160):
		w.advance_realtime(w.Motor.DT)
		events=w.events.filter(func(e):return e.kind=="skill_material_contact" and e.uid==a.uid and e.data.kind=="ground_charge")
		if not events.is_empty():break
	check(not events.is_empty(),"actual paid carrier contacts existing water")
	if events.is_empty():return
	var receipt:Dictionary=events.back().data
	check(receipt.energy>0 and w.events.any(func(e):return e.kind=="rt_move_released" and e.uid==a.uid and w.Realtime.Stamina.valid_cost(e.data,e.data.move)),"skill source debited actual stamina")
	w.Combat.finish(w,session_id,"interrupted")
	var contact:Vector2i=w.pos(receipt.cell)
	var before:int=w.AmbientTransport.amount(w,contact,"charge")
	var sink:int=w.totals.get("ambient_charge_sink",0)
	var gain:=B.capture_ambient(w,battery)
	check(gain>0 and before-w.AmbientTransport.amount(w,contact,"charge")==gain*12 and int(w.totals.ambient_charge_sink)-sink==gain*12,"paid electric skill charges real battery with conserved residual")
	check(clone(w)!=null,"skill-energy-to-building canonical restore")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_STONE","ECO_CORD","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_QUARTZ","ECO_WOOD","ECO_CHARCOAL","ECO_CANTEEN_FULL"]:bag.add(id,100)
	var original:Dictionary=bag.snapshot()
	check(not bag.exchange({"ECO_WOOD":1},{"ECO_STONE":999}) and bag.snapshot()==original,"failed conversion rolls back all inputs")
	var receiver=NextGenPokemonBag.new(w.individual.catalog)
	check(not bag.transfer_to(receiver,"ECO_WOOD",1,0) and bag.snapshot()==original and receiver.counts.is_empty(),"capacity rejection conserves both inventories")
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for recipe in ["build_chest","build_conveyor","build_conveyor","build_chest","build_sensor","build_actuator","build_door","build_generator","build_tank","build_pipe","build_barrel","build_battery","build_motor","build_shaft","build_gear","build_pulley","build_generator","build_door","build_door","build_wire","build_wire"]:
		g.player_survival.energy=100.0
		check(E.complete(w,g.player_equipment,g.player_survival,recipe).ok,"paid "+recipe)
	var p:=site(g)
	check(p.x>=0,"clear composition site")
	if p.x<0:result();return
	var source:=install(g,"CHEST",p,p+Vector2i.DOWN)
	var first:=install(g,"CONVEYOR",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var corner:=install(g,"CONVEYOR",p+Vector2i(2,0),p+Vector2i(2,-1))
	# Configure through the visible face before placing the foreground obstruction.
	if corner.is_empty():check(false,"missing corner");result();return
	check(stand(g,p+Vector2i(2,-1)) and menu(g,corner,"resource_build_configure:1") and B.setting(corner).direction==Vector2i.DOWN,"right-click config routes same belt south")
	var dest:=install(g,"CHEST",p+Vector2i(2,1),p+Vector2i(3,1))
	check([source,first,corner,dest].all(func(r):return not r.is_empty()),"real corner logistics placement")
	if [source,first,corner,dest].any(func(r):return r.is_empty()):result();return
	check(B.setting(first).direction==Vector2i.RIGHT,"legacy default east")
	check(stand(g,p+Vector2i.DOWN) and B.transfer(w,source,g.cell,"ECO_WOOD",2,true),"funded logistics")
	w.minute+=60;B.facility_hourly(w)
	check(source.building.storage.get("ECO_WOOD",0)==1 and first.building.storage.get("ECO_WOOD",0)==1 and corner.building.storage.is_empty() and dest.building.storage.is_empty(),"one hop first interval")
	w.minute+=60;B.facility_hourly(w)
	check(corner.building.storage.get("ECO_WOOD",0)==1 and dest.building.storage.is_empty(),"no second hop after corner receives")
	for i in range(4):w.minute+=60;B.facility_hourly(w)
	check(dest.building.storage.get("ECO_WOOD",0)==2 and source.building.storage.is_empty() and first.building.storage.is_empty() and corner.building.storage.is_empty(),"all stock delivered around corner")
	var q:=site(g)
	check(q.x>=0,"clear control site")
	if q.x<0:result();return
	var sensor:=install(g,"SENSOR",q,q+Vector2i.DOWN)
	var wire:=install(g,"WIRE",q+Vector2i.RIGHT,q+Vector2i(1,1))
	var actuator:=install(g,"ACTUATOR",q+Vector2i(2,0),q+Vector2i(2,1))
	var door:=install(g,"DOOR",q+Vector2i(3,0),q+Vector2i(3,1))
	# Configure through the visible face before placing the foreground obstruction.
	if sensor.is_empty():check(false,"missing sensor");result();return
	check(stand(g,q+Vector2i(-1,0)) and menu(g,sensor,"resource_build_configure:1") and int(sensor.building.setting)==1,"sensor changes measurement through actual menu")
	var generator:=install(g,"GENERATOR",q+Vector2i(0,1),q+Vector2i(0,2))
	check([sensor,wire,actuator,door,generator].all(func(r):return not r.is_empty()),"actual wired control composition")
	if [sensor,wire,actuator,door,generator].any(func(r):return r.is_empty()):result();return
	var soil:Dictionary=w.Entities.soil_at(w,q+Vector2i.UP)
	soil.moisture=10
	check(B.condition(w,q,B.setting(sensor)),"dry soil condition true")
	B.automate(w,actuator)
	check(not door.building.open,"unpowered actuator does nothing")
	check(stand(g,q+Vector2i(0,2)) and B.operate(w,g.player_survival,generator,g.cell,"fuel"),"paid generator")
	w.minute+=60;B.power_hourly(w)
	check(door.building.open and w.walkable(q+Vector2i(3,0)),"moisture sensor sends real signal through wire")
	check(stand(g,q+Vector2i(2,1)) and menu(g,actuator,"resource_build_configure:1") and int(actuator.building.setting)==1,"same actuator changes command through menu")
	check(stand(g,q+Vector2i(3,0)),"body occupies open gate")
	B.automate(w,actuator)
	check(door.building.open,"automatic close obeys actual occupied gate")
	check(stand(g,q+Vector2i(3,1)),"body leaves gate")
	B.automate(w,actuator)
	check(not door.building.open and not w.walkable(q+Vector2i(3,0)),"same configured actuator closes empty gate")
	var m:=site(g)
	check(m.x>=0,"clear mechanical assembly site")
	if m.x<0:result();return
	var drive:=install(g,"MOTOR",m,m+Vector2i.DOWN)
	var shaft:=install(g,"SHAFT",m+Vector2i.RIGHT,m+Vector2i(1,1))
	var gear:=install(g,"GEAR",m+Vector2i(2,0),m+Vector2i(2,1))
	var pulley:=install(g,"PULLEY",m+Vector2i(3,0),m+Vector2i(3,1))
	var load_gate:=install(g,"DOOR",m+Vector2i(3,-1),m+Vector2i(2,-1))
	var competing:=install(g,"DOOR",m+Vector2i(4,0),m+Vector2i(4,1))
	var engine:=install(g,"GENERATOR",m+Vector2i(0,1),m+Vector2i(0,2))
	check([drive,shaft,gear,pulley,load_gate,competing,engine].all(func(r):return not r.is_empty()),"real mechanical components and competing loads placed")
	if [drive,shaft,gear,pulley,load_gate,competing,engine].any(func(r):return r.is_empty()):result();return
	for typ in ["ECO_BUILD_SHAFT","ECO_BUILD_GEAR","ECO_BUILD_PULLEY"]:
		check(B.texture(B.TYPES[typ].art)!=null and g.PlayerUI.item_icon(typ)!=null,"existing donor art "+typ)
	check(B.connected(w,drive,B.mechanical_node,B.mechanical_relay).get(pulley.id,-1)==3,"transmission path crosses three real components")
	w.minute+=60;B.power_hourly(w)
	check(not load_gate.building.open and not competing.building.open,"unpowered transmission produces no work")
	check(stand(g,m+Vector2i(0,2)) and B.operate(w,g.player_survival,engine,g.cell,"fuel"),"mechanical drive fueled")
	w.minute+=60;B.power_hourly(w)
	check(int(load_gate.building.open)+int(competing.building.open)==1,"one finite motor budget cannot operate both gates")
	var before_open:int=int(load_gate.building.open)+int(competing.building.open)
	B.power_hourly(w)
	check(int(load_gate.building.open)+int(competing.building.open)==before_open,"repeated timestamp cannot duplicate mechanical work")
	check(stand(g,m+Vector2i(1,1)) and menu(g,shaft,"resource_build_crank"),"manual mechanical input uses existing operation menu")
	check(load_gate.building.open and competing.building.open,"human mechanical input completes second load")
	check(stand(g,m+Vector2i(3,1)) and menu(g,pulley,"resource_build_configure:1") and int(pulley.building.setting)==1,"pulley reversal configured through menu")
	check(stand(g,m+Vector2i(1,1)) and menu(g,shaft,"resource_build_crank"),"manual reversal paid")
	check(int(load_gate.building.open)+int(competing.building.open)==1,"same pulley closes one load with same finite work budget")
	check(B.Dynamics.work_required(4.0,0.5,2.0,1.0,1.0)<0 and B.Dynamics.work_required(4.0,0.5,2.0,2.0,0.9)==3,"ratio trades motion for force and efficiency costs work")
	await capture_day(g,"building_mechanical_dec10")
	check(stand(g,m+Vector2i(3,1)) and menu(g,pulley,"resource_build_configure:0"),"configure disconnected load to reopen")
	check(stand(g,m+Vector2i(1,1)) and B.operate(w,g.player_survival,shaft,g.cell,"pack"),"real shaft removal")
	check(not B.connected(w,drive,B.mechanical_node,B.mechanical_relay).has(pulley.id),"removed shaft disconnects mechanical graph")
	w.minute+=60;B.power_hourly(w)
	check(int(load_gate.building.open)+int(competing.building.open)==1,"disconnected load receives no mechanical work")
	await hoist_test(g)
	var tank_site:=site(g)
	check(tank_site.x>=0,"clear water site")
	if tank_site.x<0:result();return
	var tank:=install(g,"TANK",tank_site,tank_site+Vector2i.DOWN)
	var pipe:=install(g,"PIPE",tank_site+Vector2i.RIGHT,tank_site+Vector2i(1,1))
	var barrel:=install(g,"BARREL",tank_site+Vector2i(2,0),tank_site+Vector2i(2,1))
	check([tank,pipe,barrel].all(func(r):return not r.is_empty()),"native water network")
	if [tank,pipe,barrel].any(func(r):return r.is_empty()):result();return
	check(B.connected(w,tank,B.hydraulic_pass).get(barrel.id,-1)==2 and B.connected(w,tank,B.power_connected).is_empty(),"single topology traversal, independent channels")
	check(B.stock_delta([tank,barrel],"water",205,B.water_capacity)==5 and tank.building.water==160 and barrel.building.water==40,"bounded deposit returns overflow")
	check(B.stock_delta([tank,barrel],"water",-205,B.water_capacity)==-5 and tank.building.water==0 and barrel.building.water==0,"bounded withdrawal returns shortage")
	check(clone(w)!=null,"configured buildings survive canonical restore")
	var invalid:Dictionary=corner.duplicate(true);invalid.building.setting=999
	check(not B.valid(w,invalid,w.minute),"invalid setting rejected")
	# Use the real weather producer and its canonical receipt, not an injected
	# electrical inventory or fabricated paid combat event.
	for day in range(1,61):
		w.minute=day*1440+720
		if w.Climate.daily(w).weather=="storm":break
	w.AmbientTransport.storm(w)
	var battery:Dictionary={};var charged:=Vector2i(-1,-1)
	for key in w.ambient_energy.keys():
		if "|" in str(key):continue
		var wet:Vector2i=w.AmbientTransport.point(key)
		if w.AmbientTransport.amount(w,wet,"charge")<12:continue
		for d in w.DIRS:
			var target:Vector2i=wet+d
			if not B.safe_cell(w,target,"ECO_BUILD_BATTERY"):continue
			for dd in w.DIRS:
				var at:Vector2i=target+dd
				if not stand(g,at):continue
				battery=install(g,"BATTERY",target,at)
				if not battery.is_empty():charged=wet;break
			if not battery.is_empty():break
		if not battery.is_empty():break
	check(not battery.is_empty(),"real weather residual and battery site")
	if not battery.is_empty():
		var before:int=w.AmbientTransport.amount(w,charged,"charge")
		var sink:int=w.totals.get("ambient_charge_sink",0)
		check(menu(g,battery,"resource_build_capture_energy"),"existing ambient channel charges battery through real UI")
		var gain:int=battery.building.charge
		check(gain>0 and gain<=12 and before-w.AmbientTransport.amount(w,charged,"charge")==gain*12 and int(w.totals.ambient_charge_sink)-sink==gain*12,"capture conserves finite input")
		check(clone(w)!=null,"weather-to-electricity canonical restore")
	await skill_charge(g)
	await capture_day(g,"building_composition_dec10")
	root.remove_child(g);g.free();result()

