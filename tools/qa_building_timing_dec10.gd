extends "res://tools/qa_components24_dec10.gd"
const Remote=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run()->void:
	if "--structure-geometry-proof" in OS.get_cmdline_user_args():structure_geometry_proof();return
	if "--city-due-proof" in OS.get_cmdline_user_args():city_due_proof();return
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

func structure_geometry_proof()->void:
	var S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
	var prior:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
	if not prior is Dictionary:quit(2);return
	var id:String=prior.snapshot.regional_world.active
	var a=S.restore_native(id,prior.snapshot.ecology.duplicate(true));var b=S.restore_native(id,prior.snapshot.ecology.duplicate(true))
	if a==null or b==null:quit(2);return
	a.set_meta("local_structure_geometry",false)
	var points:Array=[]
	for y in range(3,a.map_height-3):
		for x in range(3,a.map_width-3):
			var p:=Vector2i(x,y)
			if a.resource_at(p)=="" and a.walkable(p+Vector2i.DOWN) and B.safe_cell(a,p,"ECO_BUILD_DOOR") and B.safe_cell(a,p,"ECO_BUILD_FLOOR") and B.safe_cell(a,p,"ECO_BUILD_TANK") and B.safe_cell(a,p,"ECO_BUILD_CHEST") and points.all(func(q):return a.distance(q,p)>4):points.append(p)
			if points.size()>=8:break
		if points.size()>=8:break
	var survival=preload("res://runtime/ecology/ecology_player_survival.gd")
	var needs:=[survival.fresh(),survival.fresh()]
	for w in [a,b]:
		T.register(w,T.PLAYER,10)
		var bag=T.bag(w,T.PLAYER)
		for k in ["ECO_BUILD_DOOR","ECO_BUILD_FLOOR","ECO_BUILD_TANK","ECO_BUILD_CHEST","ECO_PLANK"]:bag.add(k,16)
		w.trainers[T.PLAYER].bag=bag.snapshot()
	var times:=[0,0];var ops:=0;var bad:=0;var grid_checks:=0
	for p in points:
		var at:Vector2i=p+Vector2i.DOWN
		for action in ["floor","door","open","close","pack","pack_floor","tank","pack","chest","pack"]:
			var outcomes:Array=[]
			for i in range(2):
				var w=a if i==0 else b;needs[i].energy=100.0
				var start:=Time.get_ticks_usec();var ok:=false
				match action:
					"floor":ok=B.place(w,needs[i],"ECO_BUILD_FLOOR",p,at)
					"door":ok=B.place(w,needs[i],"ECO_BUILD_DOOR",p,at)
					"tank":ok=B.place(w,needs[i],"ECO_BUILD_TANK",p,at)
					"chest":ok=B.place(w,needs[i],"ECO_BUILD_CHEST",p,at)
					"open","close":ok=B.control(w,B.layer_at(w,p,2),"gate",action=="open",at)
					"pack","pack_floor":ok=B.operate(w,needs[i],B.layer_at(w,p,2 if action=="pack" else 1),at,"pack")
				times[i]+=Time.get_ticks_usec()-start;outcomes.append(ok)
			ops+=1
			if outcomes!=[true,true] or a.resources!=b.resources or a.cell_index!=b.cell_index or a.resource_kind_index!=b.resource_kind_index or a.facility_calendar!=b.facility_calendar or a.facility_membership!=b.facility_membership or a.resource_sections!=b.resource_sections or a.resource_topology_cells!=b.resource_topology_cells or a.banks!=b.banks or a.bank_sections!=b.bank_sections or a.growth_buckets!=b.growth_buckets or a.snapshot()!=b.snapshot():
				bad+=1;print("STRUCTURE_TRANSACTION_DIFF ",p," ",action," ",outcomes," cells=",a.cell_index==b.cell_index," kinds=",a.resource_kind_index==b.resource_kind_index," sections=",a.resource_sections==b.resource_sections," topology=",a.resource_topology_cells==b.resource_topology_cells);break
			for y in range(a.map_height):
				for x in range(a.map_width):
					var q:=Vector2i(x,y);grid_checks+=1
					if a.ground_path.is_point_solid(q)!=b.ground_path.is_point_solid(q):bad+=1
			if bad>0:break
		if bad>0:break
	print("STRUCTURE_TRANSACTION_PROOF ",JSON.stringify({"sites":points.size(),"operations":ops,"bad":bad,"grid_checks":grid_checks,"times_us":times,"local_transactions":b.structure_geometry_transactions,"cells":b.structure_geometry_cells,"restore":S.restore_native(id,JSON.parse_string(JSON.stringify(b.snapshot())))!=null}))
	quit(0 if points.size()==8 and ops==80 and bad==0 and b.structure_geometry_transactions==ops else 1)

func city_due_proof()->void:
	var S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
	var prior:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
	if not prior is Dictionary:quit(2);return
	var id:String=prior.snapshot.regional_world.active
	var a=S.restore_native(id,prior.snapshot.ecology.duplicate(true))
	var b=S.restore_native(id,prior.snapshot.ecology.duplicate(true))
	if a==null or b==null:quit(2);return
	var times:Array=[0,0];var visits:Array=[0,0];var bad:=0;var due_min:=2147483647;var due_max:=0
	for i in range(24):
		for w in [a,b]:w.minute+=60
		var due:Array=B.facility_due_ids(b)
		var reference:Array=[]
		for rid in b.resource_kind_index.get("structure",[]):
			var t:String=B.type_of(b.resources.get(rid,{}))
			var spec:Dictionary=B.TYPES.get(t,{})
			if spec.get("water_capacity",0)>0 or spec.get("power","")!="" or B.hourly_state(t) or B.scheduled_facility(t) or (spec.get("storage_capacity",0)>0 and (b.minute%1440==0 or (b.minute%360==0 and B.periodic_production(t)))):reference.append(rid)
		if due!=reference:bad+=1;print("CITY_CALENDAR_ORDER_DIFF ",i);break
		var count:int=due.size()
		due_min=mini(due_min,count);due_max=maxi(due_max,count)
		for mode in ([false,true] if i%2==0 else [true,false]):
			var w=b if mode else a
			var start:=Time.get_ticks_usec()
			if mode:B.flow_hourly(w)
			else:B.flow_hourly(w,w.resource_kind_index.get("structure",[]))
			times[int(mode)]+=Time.get_ticks_usec()-start
			visits[int(mode)]+=count if mode else w.resource_kind_index.get("structure",[]).size()
		if a.snapshot()!=b.snapshot():bad+=1;print("CITY_DUE_DIFF hour=",i);break
	print("CITY_DUE_PROOF ",JSON.stringify({"hours":24,"bad":bad,"visits":visits,"due_min":due_min,"due_max":due_max,"times_us":times,"structures":a.resource_kind_index.get("structure",[]).size()}))
	quit(0 if bad==0 and visits[1]<visits[0] else 1)
