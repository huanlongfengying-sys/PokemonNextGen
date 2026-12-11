extends "res://tools/qa_formal_wild_end.gd"
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	# Controlled input fixture for transaction/actual combat adapters.
	for id in {"ECO_PLANK":10,"ECO_RAW_METAL":20,"ECO_STONE":10,"ECO_RAW_STONE":3}:
		bag.add(id,{"ECO_PLANK":10,"ECO_RAW_METAL":20,"ECO_STONE":10,"ECO_RAW_STONE":3}[id])
	w.trainers[T.PLAYER].bag=bag.snapshot()
	check(E.complete(w,g.player_equipment,g.player_survival,"stone").ok and E.counts(w).get("ECO_STONE")==12 and not E.counts(w).has("ECO_RAW_STONE"),"stone conversion exactly preserves material mass")
	check(E.complete(w,g.player_equipment,g.player_survival,"metal_blade").ok and E.counts(w).get("ECO_RAW_METAL")==8 and g.player_equipment.wear.ECO_METAL_BLADE==120,"metal weapon recipe exact cost")
	check(E.complete(w,g.player_equipment,g.player_survival,"shield").ok and E.complete(w,g.player_equipment,g.player_survival,"armor").ok,"both defensive equipment transactions")
	var before:=E.counts(w).duplicate();var energy:float=g.player_survival.energy
	check(not E.complete(w,g.player_equipment,g.player_survival,"metal_blade").ok and before==E.counts(w) and energy==g.player_survival.energy,"invalid manufacture leaves all balances intact")
	check(E.equip(w,g.player_equipment,"ECO_STONE_SHIELD") and E.equip(w,g.player_equipment,"ECO_FIELD_ARMOR"),"defensive slots equipped")
	g.player_bag_toggle();var bv=g.player_bag_view
	bv.set_pocket(6);bv.selected="ECO_FIELD_ARMOR";bv.show_detail()
	check(bv.action.visible and bv.equipment_state==g.player_equipment and bv.detail.text.contains("100/100"),"native bag shows actual equipped durability")
	g.player_bag_close()
	var stand:Vector2i=g.cell;var pos:=Vector2i(-1,-1)
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var q:=Vector2i(x,y)
			if not w.inside(q) or not w.walkable(q) or not w.SpatialMotion.landing_clear(w,{"uid":"qa_gear","species_id":"PIKACHU","is_egg":false,"size_value":0.5,"attached":""},q):continue
			for d in w.DIRS:
				var t:Vector2i=q+d
				if w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(q):pos=q;stand=t;break
			if pos.x>=0:break
		if pos.x>=0:break
	check(pos.x>=0,"actual adjacent terrain")
	if pos.x<0:result();return
	var uid:String=w.spawn("PIKACHU",pos,"MALE",false,[],true)
	check(uid!="" and g.load_map(w.region_id(stand),stand,2),"real native opponent")
	var b:Dictionary=w.animals[uid]
	w.individual.update_level(b,40);b.age=4320;b.stage_age=4320;b.hp=w.Vitals.maximum(b);b.hp_residual=0.0;b.energy=100.0;b.hunger=5.0;b.thirst=5.0;b.sleep_pressure=0.0;b.activity="rest";b.size_value=0.5
	g.player_survival.energy=100.0;g.player_survival.hp=100.0
	check(g.human_fight.start(g,uid,"punch"),"unarmed player wearing shield and armor enters actual combat")
	for i in range(200):
		if not g.human_fight.active():break
		g.human_fight.step(g,1.0/60.0)
	var hits:Array=w.recent_events("player_opponent_hit")
	print("COUNTER_DIAG ",w.events.filter(func(e):return e.kind.begins_with("player_skill_") or e.kind.begins_with("player_opponent_")).slice(-6))
	var actual:=false
	if not hits.is_empty():
		var d:Dictionary=hits.back().data
		actual=d.raw_damage>1 and is_equal_approx(float(d.amount),float(d.raw_damage)*0.78*0.82) and is_equal_approx(100.0-g.player_survival.hp,float(d.amount)) and g.player_equipment.wear.ECO_STONE_SHIELD<80 and g.player_equipment.wear.ECO_FIELD_ARMOR<100
		print("ARMOR_PROOF ",d)
	check(actual,"real counterattack damage reduced and both worn")
	root.remove_child(g);g.free();result()
