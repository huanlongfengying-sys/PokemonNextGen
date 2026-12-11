extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	check(g.native_avatar.active(),"native default")
	if not g.native_avatar.active():result();return
	var w=g.ecology;var a:Dictionary=g.player_native_actor()
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	for item in ["ECO_TORCH","ECO_SLEEPING_BAG","ECO_HIKING_BOOTS"]:
		check(bag.add(item,1),"inventory "+item)
		a.human_equipment.wear[item]=int(g.Equipment.GOODS[item].durability)
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	for item in ["ECO_TORCH","ECO_SLEEPING_BAG","ECO_HIKING_BOOTS"]:
		check(g.Equipment.equip(w,a.human_equipment,item),"equip "+item)
	w.minute=0;a.activity="idle";w.HumanNPC.camp_tick(w,a)
	check(a.human_equipment.wear.ECO_TORCH==23,"native darkness consumes one torch fuel")
	a.activity="sleep";a.energy=50.0;a.sleep_pressure=50.0
	w.HumanNPC.camp_tick(w,a);w.HumanNPC.rest_here(w,a,true)
	check(a.human_equipment.wear.ECO_TORCH==23 and a.human_equipment.wear.ECO_SLEEPING_BAG==239 and a.energy>51.5,"shared sleep bonus and light extinguished")
	check(w.HumanNPC.boots_factor(w,a)==0.5,"shared boot movement cost factor")
	var chosen:=Vector2i.ZERO
	for d in w.DIRS:
		if w.walkable(g.cell+d) and w.SpatialMotion.player_clear(w,g.cell,g.cell+d):chosen=d;break
	check(chosen!=Vector2i.ZERO,"actual walking destination")
	if chosen==Vector2i.ZERO:result();return
	a.activity="idle";g.native_avatar.publish(g)
	var start:Vector2i=g.cell;var dir:int=6 if chosen.x>0 else 4 if chosen.x<0 else 2 if chosen.y>0 else 8
	check(g.request_step(dir,true),"actual walking intent")
	for i in range(300):
		w.Motor.advance_walk(w,a);g.native_avatar.sync_view(g)
		if not g.busy:break
	check(g.cell==start+chosen and a.human_equipment.wear.ECO_HIKING_BOOTS==479,"native walk wears boots exactly once")
	root.remove_child(g);g.free();result()
