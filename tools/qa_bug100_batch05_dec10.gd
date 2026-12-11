extends "res://tools/qa_components24_dec10.gd"
func mark(id:int,ok:bool,msg:String)->void:check(ok,"BUG%03d "%id+msg)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ECO_CHARCOAL","ECO_QUARTZ","ECO_CLOTH","ECO_SOIL","ECO_CANTEEN_FULL","ECO_CANTEEN","ORANBERRY"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["TANK","SINK","PLANTER","TANK"]:check(craft(g,k),"paid "+k)
	var p:=site(g);var tank:=install(g,"TANK",p,p+Vector2i.DOWN)
	var sink:=install(g,"SINK",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not tank.is_empty() and not sink.is_empty(),"reservoir setup")
	if not tank.is_empty() and not sink.is_empty():
		check(stand(g,p+Vector2i.DOWN) and op(g,tank,"water_store"),"paid water in connected tank")
		check(B.network_water(w,sink)>=5,"actual connected water supply")
		mark(36,g.auto_player.source(g,p+Vector2i.RIGHT,"water").get("kind")=="resource_build_water_drink" and g.auto_player.source(g,p+Vector2i.RIGHT,"fill").get("kind")=="resource_build_water_fill" and g.auto_player.source(g,p,"storewater").get("kind")=="resource_build_water_store","autopilot recognizes all accessible reservoirs and connected stock")
		check(stand(g,p+Vector2i(1,1)),"stand beside connected sink")
		g.player_survival.thirst=40
		check(op(g,sink,"water_drink") and B.network_water(w,tank)==0,"actual drinking through sink")
	p=site(g)
	check(stand(g,p),"sleep fixture")
	var threat:=actor(w,p+Vector2i.RIGHT*2,10,"THUNDERSHOCK")
	check(not threat.is_empty() and w.distance(g.cell,w.pos(threat.cell))<=3,"nearby actor exists")
	if not threat.is_empty():
		check(w.Rampage.toggle(w,threat.uid,true),"actual rampage state")
		mark(37,not g.auto_player.safe_sleep(g),"autopilot recognizes active nearby rampage registry")
		w.Rampage.toggle(w,threat.uid,false)
	p=site(g)
	var far:=install(g,"TANK",p+Vector2i.RIGHT*3,p+Vector2i(3,1))
	check(not far.is_empty() and stand(g,p),"cliff fixture")
	if not far.is_empty():
		var old:Dictionary=w.totals.get("surface_height_edits",{}).duplicate()
		var edits:=old.duplicate()
		edits[w.key(p)]=0
		for d in w.DIRS:edits[w.key(p+d)]=64
		w.totals.surface_height_edits=edits
		check(w.DIRS.all(func(d):return not w.Entities.Heightfield.edge_allowed(w,p,p+d)),"actual height edges reject walking")
		g.auto_player.scan={}
		var q:Dictionary={}
		for i in range(100):
			q=g.auto_player.search(g,"station:ECO_BUILD_TANK",5)
			if not q.get("pending",false):break
		mark(38,q.is_empty(),"autopilot route cannot walk through steep cliff")
		w.totals.surface_height_edits=old;g.auto_player.scan={}
	var plot:=Vector2i(-1,-1);var stand_at:=Vector2i.ZERO
	for y in range(2,w.map_height-2):
		for x in range(2,w.map_width-2):
			var q:=Vector2i(x,y)
			if w.region_id(q)!=g.map_id or not B.safe_cell(w,q,"ECO_BUILD_PLANTER") or w.Entities.Berries.root_near(w,q)=="":continue
			var soil:Dictionary=w.Entities.soil_at(w,q)
			if soil.is_empty() or soil.moisture<25 or soil.fertility<20 or soil.compaction>60:continue
			for d in w.DIRS:
				if stand(g,q+d):plot=q;stand_at=q+d;break
			if plot.x>=0:break
		if plot.x>=0:break
	check(plot.x>=0,"fertile plot near real roots")
	if plot.x>=0:
		var planter:=install(g,"PLANTER",plot,stand_at)
		check(not planter.is_empty(),"paid planter")
		mark(39,g.auto_player.source(g,plot,"sow:ORANBERRY").get("kind")=="auto_sow","autopilot accepts actual planter planting site")
		check(w.Entities.Berries.plant_selected(w,"ORANBERRY",g.cell,plot,T.PLAYER),"actual planting in planter")
	var tree:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree" and r.environment.health>0 and r.occupants.is_empty() and not w.Caves.near_portal(w,w.pos(r.cell),1) and not r.has("nest") and w.Entities.free_tree(w,r):
			tree=r;break
	check(not tree.is_empty(),"actual free tree for empty nest reservation")
	if not tree.is_empty():
		tree.nest=w.Nests.make(tree,w.minute)
		check(not S.safe_work(w,tree),"existing gather rule denies occupied nest host")
		mark(40,g.auto_player.source(g,w.pos(tree.cell),"collect:ECO_WOOD").is_empty(),"autopilot avoids material source refused by actual executor")
	result()
