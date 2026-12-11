extends "res://tools/qa_components24_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	if not "autosave_enabled" in g:check(false,"formal scene load");result();return
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_CORD","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CLOTH","ECO_FIBER","ECO_QUARTZ","ECO_WOOD","ECO_CHARCOAL","ECO_CANTEEN_FULL","ECO_CLAY","ECO_RAW_STONE","ORANBERRY","PECHABERRY"]:bag.add(id,200)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["HAND_CRANK","RAIL_TURNOUT","GEARBOX","FLYWHEEL","BRAKE","UNIVERSAL_JOINT","COMPRESSOR","PRESSURE_PLATE","FLOAT_SWITCH","BARREL","LOGIC_GATE","LEVER","LEVER","RELAY","DOOR","GENERATOR","GENERATOR","RAIN_COLLECTOR","SOLAR_COLLECTOR","MOLD","GRINDING_ROLLER","CUTTER_MOUNT","REACTION_VAT","REGULATOR","VALVE","NOZZLE","TANK","ALARM","WIRE"]:
		check(craft(g,k),"paid "+k)
	var p:=site(g)
	var crank:=install(g,"HAND_CRANK",p,p+Vector2i.DOWN)
	var turn:=install(g,"RAIL_TURNOUT",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var box:=install(g,"GEARBOX",p+Vector2i(1,1),p+Vector2i(2,1))
	var fly:=install(g,"FLYWHEEL",p+Vector2i(1,2),p+Vector2i(2,2))
	if [crank,turn,box,fly].any(func(r):return r.is_empty()):check(false,"turnout setup")
	else:
		check(not B.connected(w,crank,B.mechanical_node,B.mechanical_relay,B.mechanical_edge).has(fly.id),"wrong turnout port blocks")
		check(stand(g,p+Vector2i(2,0)) and op(g,turn,"configure:1"),"turnout west to south")
		check(B.connected(w,crank,B.mechanical_node,B.mechanical_relay,B.mechanical_edge).has(fly.id),"turned graph connects")
		check(stand(g,p+Vector2i(2,1)) and op(g,box,"configure:1"),"gearbox ratio")
		var spent:=B.mechanical_run(w,crank,10,3.0)
		check(spent>0 and fly.building.work==floori(10.0*0.95*0.95*0.85*0.92) and fly.building.work<=spent,"turnout preserves upstream efficiency")
	p=site(g)
	var brake:=install(g,"BRAKE",p,p+Vector2i.DOWN)
	var joint:=install(g,"UNIVERSAL_JOINT",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var comp:=install(g,"COMPRESSOR",p+Vector2i(2,0),p+Vector2i(2,1))
	if [brake,joint,comp].any(func(r):return r.is_empty()):check(false,"brake setup")
	else:
		check(B.mechanical_run(w,joint,8,3.0)>0 and comp.building.work>0,"universal joint to finite compressor")
		check(stand(g,p+Vector2i.DOWN) and op(g,brake,"door"),"brake engaged")
		check(not B.mechanical_relay(brake),"brake stops relay")
	p=site(g)
	var plate:=install(g,"PRESSURE_PLATE",p,p+Vector2i.DOWN)
	var fl:=install(g,"FLOAT_SWITCH",p+Vector2i(2,0),p+Vector2i(2,1))
	var barrel:=install(g,"BARREL",p+Vector2i(3,0),p+Vector2i(3,1))
	if [plate,fl,barrel].any(func(r):return r.is_empty()):check(false,"sensor setup")
	else:
		check(B.measure(w,p,"pressure")==0.0,"empty plate")
		check(stand(g,p) and B.measure(w,p,"pressure")>=30.0,"actual player mass on plate")
		check(stand(g,p+Vector2i(3,1)) and op(g,barrel,"water_store"),"fund local liquid")
		check(is_equal_approx(B.measure(w,p+Vector2i(2,0),"liquid_level"),0.125),"float senses actual local volume")
	p=site(g)
	var gate:=install(g,"LOGIC_GATE",p,p+Vector2i.DOWN)
	var left:=install(g,"LEVER",p+Vector2i.LEFT,p+Vector2i(-1,1))
	var right:=install(g,"LEVER",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var gen:=install(g,"GENERATOR",p+Vector2i.UP,p+Vector2i(1,-1))
	var relay:=install(g,"RELAY",p+Vector2i.DOWN,p+Vector2i(0,2))
	var door:=install(g,"DOOR",p+Vector2i(0,2),p+Vector2i(1,2))
	if [gate,left,right,gen,relay,door].any(func(r):return r.is_empty()):check(false,"logic setup")
	else:
		check(stand(g,p+Vector2i(1,-1)) and op(g,gen,"fuel"),"logic source fuel")
		w.minute+=60;B.power_hourly(w)
		check(B.signal_value(w,gate) and door.building.open,"AND through relay opens actual door")
		check(stand(g,p+Vector2i(-1,1)) and op(g,left,"power_toggle"),"one input off")
		w.minute+=60;B.power_hourly(w)
		check(not B.signal_value(w,gate),"AND false")
		check(stand(g,p+Vector2i.LEFT) and op(g,gate,"configure:1"),"OR selected")
		check(B.signal_value(w,gate),"OR true")
	p=site(g)
	var rain:=install(g,"RAIN_COLLECTOR",p,p+Vector2i.DOWN)
	var sun:=install(g,"SOLAR_COLLECTOR",p+Vector2i(3,0),p+Vector2i(3,1))
	if [rain,sun].any(func(r):return r.is_empty()):check(false,"weather setup")
	else:
		var old:int=w.minute
		for day in range(int(old/1440)+1,int(old/1440)+121):
			var weather:Dictionary=w.Climate.daily(w,day*1440)
			if weather.rain>0 and weather.weather in ["rain","storm"]:
				w.minute=day*1440;break
		check(w.minute>old,"actual rainy day selected")
		if w.minute>old:
			var expected:int=mini(40,int(w.Climate.daily(w).rain))
			w.Entities.soil_hourly_one(w,w.key(p))
			check(rain.building.water==expected,"rain routed once at soil input")
			check(B.rain_capture(w,p,expected)==0,"duplicate rain rejected")
		w.minute+=720
		var outside:float=w.Climate.air_temperature(w)
		check(B.local_temperature(w,p+Vector2i(3,0),outside)>outside,"natural solar heat")
	p=site(g)
	for i in range(4):
		var k:String=["MOLD","GRINDING_ROLLER","CUTTER_MOUNT","REACTION_VAT"][i]
		var r:=install(g,k,p+Vector2i(i,0),p+Vector2i(i,1))
		if r.is_empty():check(false,"station "+k);continue
		var recipe:String=B.TYPES[B.type_of(r)].production_recipe
		var spec:Dictionary=E.RECIPES[recipe]
		g.player_survival.energy=100.0
		var before:Dictionary=E.counts(w).duplicate()
		var done:Dictionary=E.complete(w,g.player_equipment,g.player_survival,recipe,false,T.PLAYER,g.cell)
		check(done.ok and int(E.counts(w).get(spec.out,0))==int(before.get(spec.out,0))+int(spec.quantity),"actual material conversion "+k)
	check(clone(w)!=null,"canonical restore after weather and machinery")
	await capture_day(g,"building_closeout_dec10")
	result()
