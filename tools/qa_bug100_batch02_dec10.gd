extends "res://tools/qa_components24_dec10.gd"
func mark(id:int,ok:bool,msg:String)->void:
	check(ok,"BUG%03d "%id+msg)
func adjacent_install(g,k:String,p:Vector2i)->Dictionary:
	var w=g.ecology
	for d in w.DIRS:
		if stand(g,p+d):
			var r:=install(g,k,p,p+d)
			if not r.is_empty():return r
	return {}
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ECO_CHARCOAL","ECO_CANTEEN_FULL","ECO_QUARTZ","ECO_CLOTH","ECO_CLAY"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["LAMP","WALL","WALL","WALL","WALL","WALL","WALL","WALL","WALL","WALL","WINDOW","ROOF","ROOF","ANIMAL_SHED","COUNTER","WIRE","LEVER","GENERATOR","PLATFORM","STAIRS","CUTTING_TABLE","TOILET","BRIDGE"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var lamp:=install(g,"LAMP",p,p+Vector2i.DOWN)
	var wall:=install(g,"WALL",p+Vector2i.RIGHT,p+Vector2i(1,1))
	if [lamp,wall].any(func(r):return r.is_empty()):check(false,"wall and lamp setup")
	else:
		w.minute=(int(w.minute/1440)+1)*1440
		check(stand(g,p+Vector2i.DOWN) and op(g,lamp,"fuel"),"actual lamp fuel")
		check(B.local_light(w,p+Vector2i.DOWN)>0.4 and w.Climate.light(w)<0.1,"unobstructed night light")
		mark(16,B.local_light(w,p+Vector2i(2,0))<0.1,"opaque exterior wall blocks lamp ray")
		g.player_survival.energy=100.0
		check(E.complete(w,g.player_equipment,g.player_survival,"torch").ok and E.equip(w,g.player_equipment,"ECO_TORCH"),"paid equipped torch")
		check(stand(g,p+Vector2i.DOWN),"stand in actual lamp light")
		mark(17,not E.torch_lit(w,g.player_equipment,g.player_survival,false),"torch does not burn in lit night location")
	p=site(g)
	var room2:=p+Vector2i(2,0)
	var walls:Array=[p+Vector2i.LEFT,p+Vector2i.UP,p+Vector2i.DOWN,room2+Vector2i.RIGHT,room2+Vector2i.UP,room2+Vector2i.DOWN,p+Vector2i(1,1),p+Vector2i(1,-1)]
	var good:=true
	for q in walls:
		var built:=adjacent_install(g,"WALL",q)
		if built.is_empty():good=false;break
	var window:=adjacent_install(g,"WINDOW",p+Vector2i.RIGHT)
	var r1:=install(g,"ROOF",p,p)
	var r2:=install(g,"ROOF",room2,room2)
	check(good and not window.is_empty() and not r1.is_empty() and not r2.is_empty() and B.indoor(w,p) and B.indoor(w,room2),"two sealed actual rooms with interior window")
	if good and not window.is_empty() and not r1.is_empty() and not r2.is_empty():
		mark(18,is_equal_approx(B.daylight_factor(w,p),0.16) and is_equal_approx(B.daylight_factor(w,room2),0.16),"interior window does not create external sunlight")
	check(clone(w)!=null,"canonical before source fixture")
	p=site(g)
	# Minimal controlled source fixture, using the actual resource registry.
	var source_world=clone(w)
	check(source_world!=null,"isolated spring ledger")
	if source_world!=null:
		source_world.add_resource("spring:qa100_empty","spring",p+Vector2i.DOWN,10)
		source_world.add_resource("spring:qa100_full","spring",p+Vector2i.LEFT,10)
		source_world.resources["spring:qa100_empty"].stock=0
		mark(19,B.spring_source(source_world,p).get("id","")=="spring:qa100_full","depleted first spring cannot hide stocked adjacent spring")
	check(clone(w)!=null,"canonical after isolated source fixture")
	p=site(g)
	var shed:=install(g,"ANIMAL_SHED",p,p+Vector2i.DOWN)
	if shed.is_empty():check(false,"animal shelter setup")
	else:
		var a:=actor(w,p+Vector2i.RIGHT,10,"THUNDERSHOCK")
		check(not a.is_empty(),"real shelter resident")
		if not a.is_empty():
			a.cell=w.xy(p);a.energy=40.0;a.sleep_pressure=0.0
			a.erase("rt_position");a.erase("rt_space");a.erase("rt_walk");a.activity="rest"
			mark(20,B.animal_rest(w,a,"rest") and is_equal_approx(float(a.energy),43.0),"awake rest uses rest bonus not sleep bonus")
	check(clone(w)!=null,"canonical after resident rest")
	p=site(g)
	var counter:=install(g,"COUNTER",p,p+Vector2i.DOWN)
	var wire:=install(g,"WIRE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var lever:=install(g,"LEVER",p+Vector2i(2,0),p+Vector2i(2,1))
	var gen:=install(g,"GENERATOR",p+Vector2i.UP,p+Vector2i(1,-1))
	if [counter,wire,lever,gen].any(func(r):return r.is_empty()):check(false,"wired counter setup")
	else:
		check(stand(g,p+Vector2i(1,-1)) and op(g,gen,"fuel"),"wired counter energy")
		w.minute+=60;B.power_hourly(w)
		mark(21,counter.building.count==1,"counter sees signal through actual wire")
	p=site(g)
	var table:=install(g,"CUTTING_TABLE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var deck:=install(g,"PLATFORM",p,p+Vector2i.DOWN)
	var stairs:=install(g,"STAIRS",p+Vector2i.LEFT,p+Vector2i(-1,1))
	if [table,deck,stairs].any(func(r):return r.is_empty()):check(false,"upper craft setup")
	else:
		check(stand(g,p),"ground under platform")
		var a:Dictionary=g.native_avatar.body(g);g.player_survival.energy=100.0
		check(E.can_work(w,g.player_equipment,g.player_survival,"cut_plank",false,T.PLAYER,p)=="","ground station usable")
		check(stand(g,p+Vector2i(-1,1)) and w.Motor.queue_deck(w,a,p+Vector2i.LEFT),"native stairs admission")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		check(a.attached==stairs.id and w.Motor.queue_deck(w,a,p),"native upper route")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		g.native_avatar.sync_view(g)
		check(a.attached==deck.id,"actual upper attachment")
		if a.attached==deck.id:
			mark(22,E.can_work(w,g.player_equipment,g.player_survival,"cut_plank",false,T.PLAYER,p)!="","upper actor cannot use ground crafting station")
			check(w.Motor.queue_deck(w,a,p+Vector2i.LEFT),"return to stairs")
			for i in range(6000):
				if not a.has("rt_space"):break
				w.Motor.advance_space(w,a)
			check(w.Motor.queue_deck(w,a,p+Vector2i(-1,1)),"descend stairs")
			for i in range(6000):
				if not a.has("rt_space"):break
				w.Motor.advance_space(w,a)
			g.native_avatar.sync_view(g)
	check(clone(w)!=null,"canonical before toilet")
	# First toilet neighbour is a walkable bridge with no soil, next is dry ground.
	var toilet:Dictionary={};var bridge:Dictionary={};var dry:=Vector2i(-1,-1)
	for value in w.water_cells.values():
		var water:Vector2i=w.pos(value);var q:=water-Vector2i.DOWN
		if w.region_id(water)!=g.map_id or not B.safe_cell(w,water,"ECO_BUILD_BRIDGE") or not B.safe_cell(w,q,"ECO_BUILD_TOILET"):continue
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]:
			if not w.inside(q+d) or not w.walkable(q+d) or w.water_cells.has(w.key(q+d)) or w.resource_at(q+d)!="":continue
			if not stand(g,q):continue
			bridge=install(g,"BRIDGE",water,q)
			if bridge.is_empty():continue
			toilet=install(g,"TOILET",q,q+d);dry=q+d
			break
		if not bridge.is_empty():break
	check(not toilet.is_empty() and not bridge.is_empty(),"real bridge adjacent to toilet")
	if not toilet.is_empty() and not bridge.is_empty():
		check(stand(g,dry) and op(g,toilet,"water_store"),"paid toilet water")
		var a:Dictionary=g.native_avatar.body(g)
		w.Waste.intake(w,a,"meat",10.0)
		if int(a.get("digestive_residue",0))<=0:w.Waste.intake(w,a,"seed",10.0)
		var n:int=a.get("digestive_residue",0)
		check(n>0,"real digestive input")
		check(n>0 and op(g,toilet,"toilet") and int(a.get("digestive_residue",0))==0 and toilet.building.water==3,"toilet skips bridge and deposits on dry soil")
	check(clone(w)!=null,"canonical restoration after real interactions")
	result()
