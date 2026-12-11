extends "res://tools/qa_components24_dec10.gd"
const Remote=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ECO_CHARCOAL","ECO_CANTEEN_FULL"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["HAND_CRANK","FLYWHEEL","BRAKE","CLUTCH","CONVEYOR","CHEST","CHEST","TANK","NOZZLE","PUMP","GENERATOR"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var crank:=install(g,"HAND_CRANK",p,p+Vector2i.DOWN)
	var fly:=install(g,"FLYWHEEL",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var clutch:=install(g,"CLUTCH",p+Vector2i(0,1),p+Vector2i(-1,1))
	var brake:=install(g,"BRAKE",p+Vector2i(0,2),p+Vector2i(-1,2))
	if [crank,fly,clutch,brake].any(func(r):return r.is_empty()):check(false,"brake layout")
	else:
		check(B.control(w,brake,"gate",true) and B.control(w,clutch,"gate",true),"engage remote brake")
		check(B.mechanical_run(w,crank,10,3.0)==10 and fly.building.work==0,"reachable brake holds all rigid shaft outputs even nearer flywheel")
		check(B.control(w,clutch,"gate",false),"isolate brake")
		check(B.mechanical_run(w,crank,10,3.0)>0 and fly.building.work>0,"disconnected brake does not stop independent work")
	p=site(g)
	var source:=install(g,"CHEST",p,p+Vector2i.DOWN)
	var belt:=install(g,"CONVEYOR",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var dest:=install(g,"CHEST",p+Vector2i(2,0),p+Vector2i(2,1))
	if [source,belt,dest].any(func(r):return r.is_empty()):check(false,"belt layout")
	else:
		check(stand(g,p+Vector2i.DOWN) and put(g,source,"ECO_WOOD",3),"fund belt")
		w.minute+=60;B.facility_hourly(w)
		var state:Dictionary=w.snapshot()
		var ledger:=Remote.Ledger.new(state,Remote.Atlas.ANCHOR)
		B.facility_hourly(w);B.facility_hourly(ledger)
		check(source.building.storage.get("ECO_WOOD",0)==2 and belt.building.storage.get("ECO_WOOD",0)==1 and dest.building.storage.is_empty(),"same time cannot advance belt")
		check(state.resources[belt.id].building.storage==belt.building.storage and state.resources[dest.id].building.storage.is_empty(),"dormant duplicate belt rejected")
		w.minute+=60;ledger.minute=w.minute
		B.facility_hourly(w);B.facility_hourly(ledger)
		check(dest.building.storage.get("ECO_WOOD",0)==1 and state.resources[dest.id].building.storage==dest.building.storage,"next actual interval delivers near and far")
	p=site(g)
	var tank:=install(g,"TANK",p,p+Vector2i.DOWN)
	var nozzle:=install(g,"NOZZLE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	if [tank,nozzle].any(func(r):return r.is_empty()):check(false,"nozzle layout")
	else:
		check(stand(g,p+Vector2i.DOWN) and op(g,tank,"water_store") and op(g,tank,"water_store"),"fund irrigation")
		var soil:Dictionary=w.Entities.soil_at(w,p+Vector2i(2,0))
		soil.moisture=20
		w.minute+=60;B.facility_hourly(w)
		var remaining:int=tank.building.water
		B.facility_hourly(w)
		check(remaining==6 and tank.building.water==remaining,"no repeated passive irrigation")
	# Reuse the native spring fixture from power acceptance.
	var pump:Dictionary={};var drive:Dictionary={};var spring:Dictionary={}
	for id in w.resource_kind_index.get("spring",[]):
		var r:Dictionary=w.resources[id]
		for d in w.DIRS:
			var at:Vector2i=w.pos(r.cell)+d
			if not B.safe_cell(w,at,"ECO_BUILD_PUMP"):continue
			for dd in w.DIRS:
				var gp:Vector2i=at+dd
				if gp==w.pos(r.cell) or not B.safe_cell(w,gp,"ECO_BUILD_GENERATOR"):continue
				for ddd in w.DIRS:
					var st:Vector2i=gp+ddd
					if st==at or not stand(g,st):continue
					drive=install(g,"GENERATOR",gp,st)
					if not drive.is_empty():break
				if not drive.is_empty():break
			if drive.is_empty():continue
			for dd in w.DIRS:
				var st:Vector2i=at+dd
				if not stand(g,st):continue
				pump=install(g,"PUMP",at,st)
				if not pump.is_empty():spring=r;break
			break
		if not drive.is_empty():break
	check(not pump.is_empty() and not drive.is_empty(),"real spring pump layout")
	if not pump.is_empty() and not drive.is_empty():
		for d in w.DIRS:
			if stand(g,w.pos(drive.cell)+d):break
		check(op(g,drive,"fuel"),"fund actual generator")
		var before:int=spring.stock
		w.minute+=60;B.facility_hourly(w)
		var after:int=spring.stock;var water:int=pump.building.water
		B.facility_hourly(w)
		check(water>0 and before-after==water and spring.stock==after and pump.building.water==water,"one paid electricity interval cannot pump twice")
		var saved=clone(w)
		check(saved!=null,"canonical restore at settled hour")
		if saved!=null:
			B.facility_hourly(saved)
			check(saved.resources[pump.id].building.water==water and saved.resources[spring.id].stock==after,"restore cannot replay paid pumping")
	check(clone(w)!=null,"canonical final restore")
	result()
