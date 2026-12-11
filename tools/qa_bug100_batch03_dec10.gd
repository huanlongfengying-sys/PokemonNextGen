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
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ECO_CHARCOAL","ECO_QUARTZ","ECO_CLOTH"]:bag.add(id,150)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["SETTLING_TANK","HEATER","WALL","ROOF","ANIMAL_SHED","STAIRS","PLATFORM","CHEST","CHEST","PULLEY","WALL","WALL","WALL","WALL","WALL","WALL","VENT","ROOF","ROOF","ROOF"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var tank:=install(g,"SETTLING_TANK",p,p+Vector2i.DOWN)
	if not tank.is_empty():
		var rs:Dictionary={tank.id:tank.duplicate(true)}
		rs[tank.id].building.sediment=5
		mark(23,not w.AmbientTransport.valid(w,{}, {}, {},{},true,-1,w.minute,[],rs),"unfunded retained sediment rejected")
	else:check(false,"tank setup")
	p=site(g)
	var heater:=install(g,"HEATER",p,p+Vector2i.DOWN)
	if not heater.is_empty():
		w.minute+=120
		var bad:=heater.duplicate(true);bad.building.power_at=w.minute-120;bad.building.powered_until=w.minute+60
		mark(24,not B.valid(w,bad,w.minute),"powered interval must match its settlement time")
		check(B.valid(w,heater,w.minute),"unpowered heater remains valid")
	else:check(false,"heater setup")
	p=site(g)
	var wall:=install(g,"WALL",p,p+Vector2i.DOWN)
	var roof:=install(g,"ROOF",p+Vector2i.RIGHT,p+Vector2i.RIGHT)
	if not wall.is_empty() and not roof.is_empty():
		var s:Dictionary=w.snapshot()
		check(w.Entities.valid(w,s.resources,s.soil,true,w.minute,true,s.water_cells),"roof snapshot valid before removing support")
		s.resources.erase(wall.id)
		mark(25,not w.Entities.valid(w,s.resources,s.soil,true,w.minute,true,s.water_cells),"unsupported roof cannot survive canonical restore")
	else:check(false,"roof setup")
	p=site(g)
	var shed:=install(g,"ANIMAL_SHED",p,p+Vector2i.DOWN)
	if not shed.is_empty():
		var q:=Vector2i(-1,-1)
		for y in range(-8,9):
			for x in range(-8,9):
				var v:=p+Vector2i(x,y)
				if w.distance(v,p)!=7 or not w.inside(v) or not w.walkable(v) or w.region_id(v)!=g.map_id or w.resource_at(v)!="" or not w.indexed_resource_ids("structure",v,6).has(shed.id):continue
				if w.route(v,p,false).size()<2:continue
				q=v;break
			if q.x>=0:break
		check(q.x>=0,"distant shelter in broad spatial bucket")
		if q.x>=0:
			var a:=actor(w,q,10,"THUNDERSHOCK")
			if not a.is_empty():mark(26,not B.animal_rest(w,a,"rest"),"shelter search rejects broad-bucket results outside radius")
			else:check(false,"resident setup")
	else:check(false,"shelter setup")
	p=site(g)
	var stairs:=install(g,"STAIRS",p,p+Vector2i.DOWN)
	var deck:=install(g,"PLATFORM",p+Vector2i.RIGHT,p+Vector2i(1,-1))
	var pulley:=install(g,"PULLEY",p+Vector2i(1,1),p+Vector2i(0,1))
	var lower:=install(g,"CHEST",p+Vector2i(2,1),p+Vector2i(3,1))
	if [stairs,deck,pulley,lower].any(func(r):return r.is_empty()):check(false,"hoist setup")
	else:
		check(stand(g,p+Vector2i.LEFT),"stair approach")
		var body:Dictionary=g.native_avatar.body(g)
		check(w.Motor.queue_deck(w,body,p),"climb")
		for i in range(6000):
			if not body.has("rt_space"):break
			w.Motor.advance_space(w,body)
		g.native_avatar.sync_view(g);g.player_survival.energy=100
		check(body.attached==stairs.id and B.place(w,g.player_survival,"ECO_BUILD_CHEST",p+Vector2i.RIGHT,g.cell),"upper storage")
		var high:=B.upper_at(p+Vector2i.RIGHT,w.resources)
		check(w.Motor.queue_deck(w,body,p+Vector2i.LEFT),"descend")
		for i in range(6000):
			if not body.has("rt_space"):break
			w.Motor.advance_space(w,body)
		g.native_avatar.sync_view(g)
		check(stand(g,p+Vector2i(3,1)) and B.transfer(w,lower,g.cell,"ECO_WOOD",2,true),"paid cargo")
		var hw=clone(w)
		check(hw!=null and not high.is_empty(),"isolated height fixture")
		if hw!=null and not high.is_empty():
			var edits:Dictionary=hw.totals.get("surface_height_edits",{}).duplicate()
			edits[hw.key(hw.pos(lower.cell))]=0
			edits[hw.key(hw.pos(high.cell))]=64
			hw.totals.surface_height_edits=edits
			var lo:Dictionary=hw.resources[lower.id];var hi:Dictionary=hw.resources[high.id]
			check(hw.Entities.Heightfield.height(hw,hw.pos(hi.cell))-hw.Entities.Heightfield.height(hw,hw.pos(lo.cell))==64,"actual terrain height difference")
			mark(27,B.haul(hw,hw.resources[pulley.id],true,10,8.0,2.0,0.9)==0 and lo.building.storage.get("ECO_WOOD",0)==2 and hi.building.storage.is_empty(),"hoist cannot stretch through terrain height beyond cable span")
	p=site(g)
	var wall_points:Array=[p+Vector2i.LEFT,p+Vector2i.UP,p+Vector2i(1,-1),p+Vector2i(2,0),p+Vector2i(-1,1),p+Vector2i(0,2)]
	var good:=true
	for q in wall_points:
		if adjacent_install(g,"WALL",q).is_empty():good=false
	var vent:=adjacent_install(g,"VENT",p+Vector2i(1,1))
	for q in [p,p+Vector2i.RIGHT,p+Vector2i.DOWN]:
		if install(g,"ROOF",q,q).is_empty():good=false
	var rooms:=B.rooms(w)
	check(good and not vent.is_empty() and rooms.has(p) and rooms.get(p)==rooms.get(p+Vector2i.RIGHT) and rooms.get(p)==rooms.get(p+Vector2i.DOWN),"L-shaped sealed room shares one vent")
	if good and rooms.has(p):mark(28,is_equal_approx(float(w.get_meta("building_ventilation",{}).get(rooms[p],0.0)),0.3),"one physical vent counted once per room")
	check(clone(w)!=null,"unchanged legitimate snapshot remains valid")
	result()
