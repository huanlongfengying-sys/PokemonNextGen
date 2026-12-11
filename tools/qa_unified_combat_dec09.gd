extends "res://tools/qa_human_combat_live_dec09.gd"
func run()->void:
	Engine.max_fps=60
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720
	var stand:=Vector2i(-1,-1);var target:=Vector2i(-1,-1)
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var p:=Vector2i(x,y)
			for d in w.DIRS:
				if [p,p+d,p+d*2].all(func(q):return w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(q)==w.region_id(p)):
					stand=p;target=p+d;break
			if stand.x>=0:break
		if stand.x>=0:break
	check(stand.x>=0,"real arena")
	if stand.x<0:result();return
	check(g.load_map(w.region_id(stand),stand,2) and g.activate_native_avatar(),"native body at arena")
	if not g.native_avatar.active():result();return
	var uid:String=g.native_avatar.uid;var a:Dictionary=w.animals[uid];var P=w.Realtime.Program
	# Balanced fixture: a level-35 wild opponent knocked out the default
	# level-1 avatar before the first hand cooldown ended, correctly cancelling the order.
	w.individual.update_level(a,18);a.hp=w.Vitals.maximum(a);a.energy=100.0;g.native_avatar.publish(g)
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	for item in ["ECO_STONE_BLADE","ECO_TORCH","ECO_SLEEPING_BAG","ECO_HIKING_BOOTS"]:
		check(bag.add(item,1),"real inventory "+item)
		a.human_equipment.wear[item]=int(g.Equipment.GOODS[item].durability)
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	for item in ["ECO_STONE_BLADE","ECO_TORCH","ECO_SLEEPING_BAG","ECO_HIKING_BOOTS"]:
		check(g.Equipment.equip(w,a.human_equipment,item),"equip "+item)
	var hand:Dictionary=g.Human.basic(P,"hand");var foot:Dictionary=g.Human.basic(P,"foot")
	g.queue_human("chain",{"mode":"sequence","steps":[{"when":"always","recipe":hand},{"when":"always","recipe":foot}]});g.pump_human()
	check(a.has("skill_chain"),"configured shared sequence")
	var bid:String=w.spawn("CATERPIE",target,"MALE",false,[],true)
	check(bid!="","native target")
	if bid=="":result();return
	var b:Dictionary=w.animals[bid]
	w.individual.update_level(b,18);b.hp=w.Vitals.maximum(b);b.size_value=0.5;b.energy=100.0;b.hunger=0.0;b.thirst=0.0
	await process_frame
	var wear:int=a.human_equipment.wear.ECO_STONE_BLADE
	check(order(g,bid,"weapon"),"right-click equipped weapon")
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+12000
	while Time.get_ticks_msec()<deadline and not w.recent_events("battle_action").any(func(e):return e.uid==uid and e.data.move=="CAPABILITY_PART_HAND"):await process_frame
	g.ecology_clock_enabled=false
	while w.biology_pending():w.advance_biology(0)
	var attacks:Array=w.recent_events("battle_action").filter(func(e):return e.uid==uid)
	print("WEAPON_ACTIONS ",attacks)
	check(not attacks.is_empty() and a.human_equipment.wear.ECO_STONE_BLADE==wear-1,"native weapon receipt and one durability debit")
	check(w.recent_events("hit").any(func(e):return e.data.get("attacker")==uid and e.data.get("rt",{}).get("body",{}).get("tool","")=="ECO_STONE_BLADE"),"actual tool contact proof")
	check(order(g,bid,"chain"),"right-click native sequence")
	print("CHAIN_START ",a.hp,"/",a.energy," target=",b.hp," session=",w.duel_of(uid)," queued=",g.native_avatar.queued," order=",w.duels.get(w.duel_of(uid),{}).get("rt",{}).get("motors",{}).get(uid,{}).get("trainer_order",{}))
	g.ecology_clock_enabled=true
	deadline=Time.get_ticks_msec()+18000
	while Time.get_ticks_msec()<deadline and not w.recent_events("trainer_order_executed").any(func(e):return e.uid==uid and e.data.kind=="chain"):await process_frame
	g.ecology_clock_enabled=false
	while w.biology_pending():w.advance_biology(0)
	var chain:Array=w.recent_events("battle_action").filter(func(e):return e.uid==uid and e.data.has("chain"))
	print("CHAIN_ACTIONS ",chain)
	print("CHAIN_END ",a.hp,"/",a.energy," target=",b.hp," session=",w.duel_of(uid)," events=",w.events.filter(func(e):return e.uid==uid and e.kind in ["actor_order","trainer_order_expired","trainer_order_cancelled","rt_move_released","battle_action","field_combat_retired","battle_end"]))
	check(chain.size()>=2 and chain[0].data.move=="CAPABILITY_PART_HAND" and chain[1].data.move=="CAPABILITY_PART_FOOT","ordered sequence executes both paid native moves")
	check(w.recent_events("trainer_order_executed").any(func(e):return e.uid==uid and e.data.kind=="chain"),"sequence finishes without second executor")
	check(w.recent_events("player_skill_result").is_empty(),"no legacy combat results")
	check(clone(w)!=null,"native battle proof validates")
	check(g.apply_snapshot(g.snapshot()),"native battle full scene restore")
	root.remove_child(g);g.free();result()
