extends "res://tools/qa_components24_dec10.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
const Settlement=preload("res://runtime/ecology/ecology_human_settlement.gd")
func mark(id:int,ok:bool,msg:String)->void:check(ok,"BUG%03d "%id+msg)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_STONE","ECO_WOOD","ECO_PLANK","ECO_RAW_METAL","ECO_CANTEEN_FULL","ORANBERRY","PECHABERRY","ECO_CORD"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["FIRE","FIRE","TANK","PLATFORM","STAIRS"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var short_fire:=install(g,"FIRE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var long_fire:=install(g,"FIRE",p+Vector2i.LEFT,p+Vector2i(-1,1))
	check(not short_fire.is_empty() and not long_fire.is_empty(),"two adjacent paid fires")
	if not short_fire.is_empty() and not long_fire.is_empty():
		check(stand(g,p) and op(g,short_fire,"fuel"),"first real fire lit")
		w.minute+=110
		check(op(g,long_fire,"fuel"),"second real fire lit much later")
		mark(62,B.lit(w,short_fire) and B.lit(w,long_fire) and B.nearby(w,p,"ECO_BUILD_FIRE").get("id")==long_fire.id and E.heat_remaining(w,p,E.RECIPES.charcoal),"choose adjacent fire with enough remaining fuel")
	# Locate a real potable bank with a legal building site a few steps away.
	var shore:=Vector2i(-1,-1);var source:=Vector2i(-1,-1);var tank_pos:=Vector2i(-1,-1);var tank_stand:=Vector2i(-1,-1)
	for q in w.banks:
		if w.region_id(q)!=g.map_id or not w.walkable(q):continue
		var wet:=Vector2i(-1,-1)
		for d in w.DIRS:
			var v:Vector2i=q+d
			if w.Entities.potable_at(w,v) and w.Entities.Basins.at(w,v).get("stock",0)>=5:wet=v;break
		if wet.x<0:continue
		for dx in range(-5,6):
			for dy in range(-5,6):
				var v:Vector2i=q+Vector2i(dx,dy)
				if w.distance(q,v)<3 or w.distance(q,v)>7 or not B.safe_cell(w,v,"ECO_BUILD_TANK"):continue
				for d in w.DIRS:
					var b:Vector2i=v+d
					if w.walkable(b) and w.region_id(b)==g.map_id and w.region_id(v)==g.map_id and not w.route(q,b,false,w.ground_blockers(a.uid)).is_empty():
						if stand(g,q) and stand(g,b):shore=q;source=wet;tank_pos=v;tank_stand=b
						break
				if tank_pos.x>=0:break
			if tank_pos.x>=0:break
		if tank_pos.x>=0:break
	check(tank_pos.x>=0,"real potable shore and reachable nearby tank site")
	if tank_pos.x>=0:
		var tank:=install(g,"TANK",tank_pos,tank_stand)
		check(not tank.is_empty() and op(g,tank,"water_store"),"fund real water tank")
		if not tank.is_empty() and stand(g,shore):
			a.thirst=40.0;a.energy=100.0
			var pool:Dictionary=w.Entities.Basins.at(w,source);var previous:int=pool.stock
			mark(63,H.water_within(w,a,false,24) and a.thirst==0.0 and not a.has("rt_walk") and pool.stock==previous-5 and B.network_water(w,tank)==5,"adjacent natural water takes precedence over walking to distant tank")
	p=site(g)
	var deck:=install(g,"PLATFORM",p,p+Vector2i.DOWN)
	var stairs:=install(g,"STAIRS",p+Vector2i.LEFT,p+Vector2i(-1,1))
	check(not deck.is_empty() and not stairs.is_empty(),"actual elevated work site")
	if not deck.is_empty() and not stairs.is_empty():
		check(stand(g,p+Vector2i(-1,1)) and w.Motor.queue_deck(w,a,p+Vector2i.LEFT),"native stair admission")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		check(a.attached==stairs.id and w.Motor.queue_deck(w,a,p),"native elevated route")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		g.native_avatar.sync_view(g)
		check(a.attached==deck.id,"native upper body")
		var uid:String=w.spawn("HUMAN",p+Vector2i.RIGHT,"FEMALE",false,[],true)
		check(uid!="","ground resident below adjacent deck")
		if uid!="":
			var b:Dictionary=w.animals[uid]
			w.minute=(int(w.minute/1440)+1)*1440+720
			g.player_auto_toggle()
			for actor in [a,b]:
				actor.age=2880;actor.stage_age=2880;actor.hunger=0.0;actor.thirst=0.0;actor.energy=100.0;actor.sleep_pressure=0.0;actor.activity="observe"
			a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
			b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
			var group_id:String=w.Tribes.create(w,a,b)
			check(group_id!="","real settlement registry")
			if group_id!="":
				var group:Dictionary=w.tribes[group_id]
				var before:int=E.counts(w).ECO_WOOD
				var offer:=Settlement.offers(w,group,b,[a.uid,b.uid])
				var passed:=Settlement.transfer(w,group,a,b,"ECO_WOOD",3)
				mark(64,not passed and not offer.has("ECO_WOOD") and E.counts(w).ECO_WOOD==before and E.counts(w,H.owner(b)).get("ECO_WOOD",0)==0,"ground and upper floor workers cannot transfer material across floors")
	result()
