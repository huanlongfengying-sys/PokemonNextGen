extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_player_survival.gd")
func select_site(game,kind:String)->Dictionary:
	var w=game.ecology
	var rows:Array=w.resources.values().filter(func(r):return r.kind==kind and r.has("environment") and r.environment.health>0 and S.safe_work(w,r))
	rows.sort_custom(func(a,b):return w.distance(game.cell,w.pos(a.cell))<w.distance(game.cell,w.pos(b.cell)))
	for r in rows:
		var p:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var at:Vector2i=p+d
			if w.walkable(at) and w.SpatialMotion.player_clear(w,at,at) and w.region_id(at)==w.region_id(p):
				if game.load_map(w.region_id(at),at,2):return r
	return {}
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	check(S.valid(game.player_survival),"new player has five bounded attributes")
	var previous:float=game.player_survival.hunger
	w.tick();game.sync_player_needs()
	check(game.player_survival.hunger>previous and game.player_survival.thirst>0,"native biological tick advances player needs")
	check(T.register(w,T.PLAYER,10),"native bag")
	var r:=select_site(game,"tree")
	check(not r.is_empty(),"real accessible tree")
	if r.is_empty():result();return
	var wood:int=roundi(20*pow(float(r.environment.size),2))+int(r.environment.products.wood)
	var old:float=game.player_survival.energy
	var view=game.ecology_view
	var q:Vector2i=w.pos(r.cell)
	for i in range(4):
		game.player_intent={"kind":"resource_break","uid":r.id,"point":q,"map":game.map_id,"world":w.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		game.player_intent_tick(0.0)
		await process_frame
	check(r.environment.health==0 and not w.Entities.solid(r) and r.stock==0,"four paid player strikes fell actual tree and release collision")
	check(is_equal_approx(old-game.player_survival.energy,32.0),"four strikes pay 32 stamina")
	check(T.bag(w,T.PLAYER).quantity("ECO_WOOD")==wood and r.environment.products.wood==0,"wood yield transferred exactly once")
	check(view.actor_layer.get_children().any(func(n):return n.get_meta("resource_break","")==r.id),"real tree fall effect created")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/survival_tree_dec09.png")
	var duplicate:=S.gather(w,game.player_survival,r,game.cell,true)
	check(not duplicate.ok and T.bag(w,T.PLAYER).quantity("ECO_WOOD")==wood,"repeat cannot duplicate destroyed tree")
	var rock:=select_site(game,"rock")
	check(not rock.is_empty(),"real accessible rock")
	if rock.is_empty():result();return
	var stone:int=int(rock.stock)/10+int(rock.environment.products.stone)
	game.player_survival.energy=100.0
	for i in range(4):
		game.player_intent={"kind":"resource_break","uid":rock.id,"point":w.pos(rock.cell),"map":game.map_id,"world":w.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		game.player_intent_tick(0.0);await process_frame
	check(rock.environment.health==0 and not w.Entities.solid(rock) and T.bag(w,T.PLAYER).quantity("ECO_STONE")==stone,"stone finite yield and geometry")
	check(game.ecology_view.actor_layer.get_children().any(func(n):return n.get_meta("resource_break","")==rock.id),"real rock fracture effect created")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/survival_rock_dec09.png")
	var b=T.bag(w,T.PLAYER);b.add("ORANBERRY",1);w.trainers[T.PLAYER].bag=b.snapshot()
	game.player_survival.hunger=50.0;game.player_survival.thirst=50.0
	game.player_bag_toggle();var bag=game.player_bag_view
	bag.set_pocket(5);bag.selected="ORANBERRY";bag.show_detail()
	check(bag.eat_action.visible,"actual bag offers player eating")
	bag.eat_action.pressed.emit()
	for i in range(10):
		if game.survival_food_pending.is_empty():break
		await process_frame
	check(game.player_survival.hunger<50 and T.bag(w,T.PLAYER).quantity("ORANBERRY")==0,"player eats one actual berry")
	game.player_bag_close()
	var source:=Vector2i(-1,-1);var bank:=Vector2i(-1,-1)
	for raw in w.water_cells.values():
		var p:Vector2i=w.pos(raw)
		if not w.Entities.potable_at(w,p):continue
		for d in w.DIRS:
			var at:Vector2i=p+d
			if w.walkable(at) and w.SpatialMotion.player_clear(w,at,at):source=p;bank=at;break
		if source.x>=0:break
	check(source.x>=0,"real potable bank")
	if source.x>=0 and game.load_map(w.region_id(bank),bank,2):
		var pond:Dictionary=w.Entities.Basins.at(w,source);var amount:int=pond.stock
		game.player_survival.thirst=40.0
		game.player_intent={"kind":"resource_drink","uid":pond.id,"point":source,"map":game.map_id,"world":w.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		game.player_intent_tick(0.0)
		check(game.player_survival.thirst==0 and pond.stock==amount-5,"water consumed from actual basin")
	game.player_survival.energy=40.0;game.player_survival.sleep_pressure=60.0;game.player_survival.hp=70.0
	game.player_rest_toggle("sleep");w.tick();game.sync_player_needs()
	check(game.player_survival.energy>40 and game.player_survival.sleep_pressure<60 and game.player_survival.hp>70,"sleep recovers from native time")
	game.refresh_player_hud(1.0)
	if DisplayServer.get_name()!="headless":
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/survival_hud_dec09.png")
	var snap:Dictionary=game.snapshot()
	check(S.valid(snap.player_survival) and snap.player_survival==game.player_survival,"saved scene envelope owns player attributes")
	check(clone(w)!=null,"actual ecology material and water ledger roundtrip")
	var invalid:=snap.duplicate(true);invalid.player_survival.hp=101.0
	check(not game.apply_snapshot(invalid),"invalid player save rejected")
	check(game.apply_snapshot(snap) and game.player_survival==snap.player_survival,"actual formal snapshot restores player attributes")
	root.remove_child(game);game.free();result()
