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
	for id in ["ECO_STONE","ECO_WOOD","ORANBERRY","PECHABERRY"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for k in ["FIRE","FIRE"]:check(craft(g,k),"paid "+k)
	var p:=site(g)
	var far:=install(g,"FIRE",p,p+Vector2i.DOWN)
	var cold:=install(g,"FIRE",p+Vector2i(4,0),p+Vector2i(4,1))
	check(not far.is_empty() and not cold.is_empty(),"two actual fire sites")
	if far.is_empty() or cold.is_empty():result();return
	check(stand(g,p+Vector2i.DOWN) and op(g,far,"fuel"),"real fuel in distant fire")
	check(stand(g,p+Vector2i(3,0)),"native body beside cold fire")
	w.minute=(int(w.minute/1440)+1)*1440+720
	far.building.fuel_until=w.minute+120
	a.hunger=0.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0;a.activity="observe"
	a.human_due=w.minute;a.human_mind.traits.curiosity=0.2;a.human_mind.traits.sociability=0.2
	g.native_avatar.publish(g)
	check(not Settlement.eligible(w,a),"manual player not available for autonomous settlement")
	mark(57,Settlement.owner(a)==H.owner(a) and Settlement.inventory(w,a).get("ORANBERRY",0)==100,"settlement uses actual player inventory identity")
	mark(58,not Settlement.eligible(w,a),"manual player cannot be assigned settlement work")
	g.player_auto_toggle()
	check(g.auto_player.enabled and H.ready(w,a),"native autonomous player ready")
	a.human_mind.aim="ECO_COOKED_FRUIT"
	var initial:int=E.counts(w).get("ECO_COOKED_FRUIT",0)
	H.execute(w,a,"ECO_COOKED_FRUIT")
	var moved:bool=a.has("rt_walk")
	for i in range(20):
		for j in range(3000):
			if not a.has("rt_walk"):break
			w.Motor.advance_walk(w,a)
		g.native_avatar.sync_view(g)
		w.minute+=5;a.human_due=w.minute;a.activity="observe"
		H.execute(w,a,"ECO_COOKED_FRUIT")
		moved=moved or a.has("rt_walk")
		if E.counts(w).get("ECO_COOKED_FRUIT",0)>initial:break
	mark(59,moved and E.counts(w).get("ECO_COOKED_FRUIT",0)==initial+1 and B.near(w,far,w.pos(a.cell)) and not B.lit(w,cold),"native walking reaches lit fire and paid cooking finishes despite adjacent cold fire")
	g.player_auto_toggle()
	a.hunger=0.0;a.thirst=0.0
	w.Vitals.harm(w,a,30.0)
	var hp:int=a.hp;var count:int=E.counts(w).ORANBERRY
	g.native_avatar.publish(g)
	g.player_eat_request("ORANBERRY");g.pump_player_food()
	mark(60,a.hp>hp and E.counts(w).ORANBERRY==count-1,"injured satiated human can use medicinal berry")
	result()
