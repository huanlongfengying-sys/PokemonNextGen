extends "res://tools/qa_components24_dec10.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
const Brain=preload("res://runtime/ecology/ecology_human_brain.gd")
func mark(id:int,ok:bool,msg:String)->void:check(ok,"BUG%03d "%id+msg)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CORD","ECO_FIBER","ECO_WOOD","ECO_CHARCOAL","ECO_QUARTZ","ECO_CLOTH","ORANBERRY"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var a:Dictionary=g.native_avatar.body(g)
	check(not a.is_empty(),"native player identity")
	if a.is_empty():result();return
	var old_hp:int=a.hp
	w.Vitals.harm(w,a,30.0)
	var injured:int=a.hp
	a.hunger=50.0;g.native_avatar.publish(g)
	var before:Dictionary=E.counts(w).duplicate()
	g.player_eat_request("ORANBERRY");g.pump_player_food();g.native_avatar.push_ui(g)
	mark(43,a.hp>injured and a.hp<=old_hp and E.counts(w).get("ORANBERRY",0)==before.ORANBERRY-1,"manual native berry consumption preserves medicinal effect")
	var p:=site(g)
	for k in ["FIRE","WALL","FIRE","BENCH","PLATFORM","STAIRS"]:check(craft(g,k),"paid "+k)
	var fire:=install(g,"FIRE",p,p+Vector2i.DOWN)
	var wall:=install(g,"WALL",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not fire.is_empty() and not wall.is_empty() and stand(g,p+Vector2i.DOWN) and op(g,fire,"fuel"),"lit fire and actual intervening wall")
	if not fire.is_empty() and not wall.is_empty():
		var left:float=B.local_temperature(w,p+Vector2i.DOWN,19.0)
		var right:float=B.local_temperature(w,p+Vector2i(2,0),19.0)
		check(left>19.0,"unobstructed heat")
		mark(44,is_equal_approx(right,19.0),"opaque wall blocks direct heat influence")
		var cold:=install(g,"FIRE",p+Vector2i(3,0),p+Vector2i(3,1))
		check(not cold.is_empty(),"unlit nearer station")
		if not cold.is_empty():
			var catalog:Dictionary=B.station_catalog(w,p+Vector2i(3,1),24)
			mark(45,catalog.get("ECO_BUILD_FIRE",{}).get("uid")==fire.id,"production search favors usable lit station rather than nearer cold one")
	p=site(g)
	var bench:=install(g,"BENCH",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var deck:=install(g,"PLATFORM",p,p+Vector2i.DOWN)
	var stairs:=install(g,"STAIRS",p+Vector2i.LEFT,p+Vector2i(-1,1))
	check(not bench.is_empty() and not deck.is_empty() and not stairs.is_empty(),"upper work fixture")
	if not [bench,deck,stairs].any(func(r):return r.is_empty()):
		check(stand(g,p+Vector2i(-1,1)) and w.Motor.queue_deck(w,a,p+Vector2i.LEFT),"native climb")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		check(a.attached==stairs.id and w.Motor.queue_deck(w,a,p),"native upper route")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		g.native_avatar.sync_view(g)
		check(a.attached==deck.id,"actual upper position")
		mark(46,E.station_duration(w,p,E.RECIPES.sleeping_bag)==30,"ground bench cannot accelerate upper floor hand crafting")
		check(w.Motor.queue_deck(w,a,p+Vector2i.LEFT),"return to stairs")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		check(w.Motor.queue_deck(w,a,p+Vector2i(-1,1)),"descend")
		for i in range(6000):
			if not a.has("rt_space"):break
			w.Motor.advance_space(w,a)
		g.native_avatar.sync_view(g)
	var mind:=Brain.fresh()
	mind.completed=INF
	mark(47,not Brain.valid(mind),"nonfinite completed project counter rejected")
	check(clone(w)!=null,"canonical snapshot after interactions")
	result()
