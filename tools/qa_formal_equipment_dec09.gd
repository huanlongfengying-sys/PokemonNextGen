extends "res://tools/qa_formal_survival_dec09.gd"
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
func strike(g,r:Dictionary)->void:
	g.player_intent={"kind":"resource_break","uid":r.id,"point":g.ecology.pos(r.cell),"map":g.map_id,"world":g.ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
	g.player_intent_tick(0.0)
func finish_job(g)->void:
	var w=g.ecology
	if g.craft_job.is_empty():return
	var deadline:int=g.craft_job.started+g.craft_job.duration
	while w.minute<deadline:
		# Advance actual motor clock as well as biology; direct tick() would
		# leave live competition sessions frozen while their receipts expire.
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
	g.pump_gear()
func make(g,id:String)->bool:
	g.queue_gear("craft",id);g.pump_gear()
	if g.craft_job.is_empty():return false
	finish_job(g)
	return g.ecology.recent_events("player_crafted").back().data.item==E.RECIPES[id].out
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	check(E.valid(g.player_equipment,{}),"fresh slots and wear valid")
	check(T.register(w,T.PLAYER,10),"native bag registered")
	var tree:=select_site(g,"tree")
	check(not tree.is_empty(),"real tree for starter materials")
	if tree.is_empty():result();return
	for i in range(4):strike(g,tree)
	var rock:=select_site(g,"rock")
	check(not rock.is_empty(),"real rock for starter materials")
	if rock.is_empty():result();return
	g.player_survival.energy=100.0
	for i in range(4):strike(g,rock)
	var initial:=E.counts(w).duplicate()
	check(initial.get("ECO_WOOD",0)>=5 and initial.get("ECO_STONE",0)>=9,"real harvested starter stock")
	g.player_survival.energy=100.0
	g.craft_button.pressed.emit();await process_frame
	var view=g.craft_view
	check(is_instance_valid(view) and view.visible and view.recipes.item_count==E.RECIPES.size(),"actual crafting UI opens")
	check(E.GOODS.keys().all(func(id):return g.PlayerUI.item_icon(id)!=null),"all original material and gear icons load")
	view.selected="blade";view.refresh(true)
	check(not view.make_button.disabled,"materials and SP enable recipe")
	view.make_button.pressed.emit();g.pump_gear()
	check(not g.craft_job.is_empty() and E.counts(w)==initial,"job starts without prematurely debiting materials")
	g.cancel_craft()
	check(g.craft_job.is_empty() and E.counts(w)==initial,"canceled job consumes nothing")
	view.make_button.pressed.emit();g.pump_gear()
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/equipment_craft_dec09.png")
	finish_job(g)
	var bag=T.bag(w,T.PLAYER)
	check(bag.quantity("ECO_STONE_BLADE")==1 and bag.quantity("ECO_WOOD")==int(initial.ECO_WOOD)-2 and bag.quantity("ECO_STONE")==int(initial.ECO_STONE)-4,"native time completes exact conversion")
	check(g.player_equipment.wear.get("ECO_STONE_BLADE",0)==60 and not bag.can_add("ECO_STONE_BLADE",1),"individual durable tool and one-item limit")
	view.refresh(true);check(view.make_button.disabled and not view.equip_button.disabled,"duplicate manufacture blocked and equip available")
	view.equip_button.pressed.emit();g.pump_gear()
	check(g.player_equipment.slots.get("hand")=="ECO_STONE_BLADE","actual equip button selects hand slot")
	view.hide()
	tree=select_site(g,"tree")
	check(not tree.is_empty(),"second real tree")
	if tree.is_empty():result();return
	g.player_survival.energy=100.0;strike(g,tree)
	check(is_equal_approx(tree.environment.health,55.0) and is_equal_approx(g.player_survival.energy,94.4),"blade hits real tree for 45 durability and costs 5.6 SP")
	check(g.player_equipment.wear.ECO_STONE_BLADE==59,"actual work wears tool once")
	strike(g,tree);strike(g,tree)
	check(tree.environment.health==0 and g.player_equipment.wear.ECO_STONE_BLADE==57,"three tool strikes fell tree and wear three")
	g.player_survival.energy=100.0
	check(make(g,"hammer"),"second tool manufactured from finite stock")
	g.player_bag_toggle();var bv=g.player_bag_view
	bv.set_pocket(6);bv.selected="ECO_STONE_HAMMER";bv.show_detail()
	check(bv.action.visible and bv.icon(bv.selected)!=null,"gear is visible in native bag")
	bv.action.pressed.emit();g.pump_gear()
	check(g.player_equipment.slots.hand=="ECO_STONE_HAMMER" and g.player_equipment.wear.ECO_STONE_BLADE==57,"bag equip swaps hand without resetting worn blade")
	g.player_bag_close()
	rock=select_site(g,"rock")
	check(not rock.is_empty(),"second real rock")
	if rock.is_empty():result();return
	g.player_survival.energy=100.0;strike(g,rock)
	check(is_equal_approx(rock.environment.health,50.0) and is_equal_approx(g.player_survival.energy,93.5),"hammer doubles real mining efficiency")
	strike(g,rock)
	check(rock.environment.health==0 and g.player_equipment.wear.ECO_STONE_HAMMER==70,"hammer actually breaks rock")
	g.player_survival.energy=100.0
	var material_before:int=E.counts(w).get("ECO_STONE",0)
	g.queue_gear("repair","ECO_STONE_HAMMER");g.pump_gear();finish_job(g)
	check(g.player_equipment.wear.ECO_STONE_HAMMER==72 and E.counts(w).get("ECO_STONE",0)==material_before-2,"repair consumes material and restores wear")
	# Controlled finite metal fixture to verify advanced conversion, not a natural acquisition claim.
	bag=T.bag(w,T.PLAYER);bag.add("ECO_RAW_METAL",20);w.trainers[T.PLAYER].bag=bag.snapshot()
	for i in range(8):
		g.player_survival.energy=100.0
		if not make(g,"plank"):break
	g.player_survival.energy=100.0
	check(make(g,"shield"),"shield manufactured")
	g.player_survival.energy=100.0
	check(make(g,"armor"),"armor manufactured from planks and metal")
	check(E.equip(w,g.player_equipment,"ECO_STONE_SHIELD") and E.equip(w,g.player_equipment,"ECO_FIELD_ARMOR"),"independent offhand/body slots")
	check(g.player_equipment.slots.size()==3,"three independent slots")
	var def:=E.defend(w,g.player_equipment,20.0)
	check(is_equal_approx(def,20.0*0.78*0.82) and g.player_equipment.wear.ECO_STONE_SHIELD==78 and g.player_equipment.wear.ECO_FIELD_ARMOR==98,"defense applies bounded stacking and wear")
	# Native battle fixture with legal adjacent target.
	var stand:Vector2i=g.cell;var pos:=Vector2i(-1,-1)
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var q:=Vector2i(x,y)
			if not w.inside(q) or not w.walkable(q) or not w.SpatialMotion.landing_clear(w,{"uid":"qa_gear","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":""},q):continue
			for d in w.DIRS:
				var t:Vector2i=q+d
				if w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(q):pos=q;stand=t;break
			if pos.x>=0:break
		if pos.x>=0:break
	check(pos.x>=0,"legal adjacent combat site")
	if pos.x>=0:
		var uid:String=w.spawn("CATERPIE",pos,"MALE",false,[],true)
		check(uid!="" and g.load_map(w.region_id(stand),stand,2),"native combat target")
		var b:Dictionary=w.animals[uid];b.age=4320;b.stage_age=4320;b.energy=0.0;b.hunger=5.0;b.thirst=5.0;b.sleep_pressure=0.0;b.activity="rest";b.size_value=0.5;w.individual.update_level(b,6)
		g.player_survival.energy=100.0;g.player_survival.hp=100.0
		var oldhp:int=b.hp;var old_wear:int=g.player_equipment.wear.ECO_STONE_HAMMER
		check(g.human_fight.start(g,uid,"weapon"),"actual armed attack starts")
		for i in range(200):
			if not g.human_fight.active():break
			g.human_fight.step(g,1.0/60.0)
		var result_row:Dictionary=w.recent_events("player_skill_result").back().data
		check(b.hp<oldhp and result_row.weapon=="ECO_STONE_HAMMER" and g.player_equipment.wear.ECO_STONE_HAMMER==old_wear-1,"weapon uses actual combat sweep and wears")
	# Destroy only last durability, verify bag/slot, and malformed save rejection.
	g.player_equipment.wear.ECO_STONE_HAMMER=1
	check(E.damage(w,g.player_equipment,"ECO_STONE_HAMMER",1) and not E.counts(w).has("ECO_STONE_HAMMER") and not g.player_equipment.slots.has("hand"),"broken gear removed from bag and slot")
	check(E.valid(g.player_equipment,E.counts(w)),"equipment and bag remain consistent")
	g.craft_button.pressed.emit();await process_frame
	if DisplayServer.get_name()!="headless":
		view.refresh(true);await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/equipment_slots_dec09.png")
	view.hide()
	var snap:Dictionary=g.snapshot()
	var bad:=snap.duplicate(true);bad.player_equipment.wear["ECO_STONE_HAMMER"]=72
	check(not g.apply_snapshot(bad),"forged unowned gear save rejected")
	check(clone(w)!=null,"native bag and resource ledger roundtrip")
	check(g.apply_snapshot(snap) and g.player_equipment==snap.player_equipment,"actual full formal save restores equipment")
	root.remove_child(g);g.free();result()
