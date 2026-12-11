extends "res://tools/qa_building_components_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_CORD","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_WOOD","ECO_STONE"]:bag.add(id,50)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for recipe in ["build_shaft","build_gear","build_pulley","build_door","build_bench","build_fire"]:
		g.player_survival.energy=100.0
		check(E.complete(w,g.player_equipment,g.player_survival,recipe).ok,"paid "+recipe)
	var p:=site(g)
	check(p.x>=0,"clear site")
	if p.x<0:result();return
	var shaft:=install(g,"SHAFT",p,p+Vector2i.DOWN)
	var gear:=install(g,"GEAR",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var pulley:=install(g,"PULLEY",p+Vector2i(2,0),p+Vector2i(2,1))
	var gate:=install(g,"DOOR",p+Vector2i(3,0),p+Vector2i(3,1))
	var bench:=install(g,"BENCH",p+Vector2i(0,2),p+Vector2i(0,1))
	var fire:=install(g,"FIRE",p+Vector2i(2,2),p+Vector2i(2,1))
	check([shaft,gear,pulley,gate,bench,fire].all(func(r):return not r.is_empty()),"actual components")
	if [shaft,gear,pulley,gate,bench,fire].any(func(r):return r.is_empty()):result();return
	check(stand(g,p+Vector2i.DOWN),"native player at shaft")
	var human_before:float=g.player_survival.energy
	check(not B.operate(w,g.player_survival,shaft,g.cell,"team_crank") and g.player_survival.energy==human_before and not gate.building.open,"absent helper rejects without debit")
	var uid:String=w.spawn("RATTATA",p+Vector2i.UP,"MALE")
	check(uid!="","native helper spawn")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid]
	T.bind(w,a,T.PLAYER,"POKEBALL",false)
	a.energy=100.0;a.hunger=0.0;a.thirst=0.0;a.activity="rest"
	check(B.worker_ready(w,a,p,g.cell),"real anatomy, custody and proximity")
	var initial_hunger:float=a.hunger
	check(menu(g,shaft,"resource_build_team_crank") and gate.building.open,"actual right-click helper drives gate")
	check(is_equal_approx(float(a.energy),96.0) and a.hunger>initial_hunger and is_equal_approx(float(g.player_survival.energy),human_before-0.5),"both pay energy, helper metabolism advances")
	var receipts:Array=w.events.filter(func(e):return e.kind=="building_drive_input")
	check(not receipts.is_empty() and receipts.back().uid==uid and receipts.back().data.work>0 and receipts.back().data.work<=4,"finite real helper work receipt")
	check(stand(g,p+Vector2i(2,1)) and menu(g,pulley,"resource_build_configure:1"),"configure reversal")
	check(stand(g,p+Vector2i.DOWN),"return to shaft")
	a.energy=7.0;human_before=g.player_survival.energy
	check(not B.operate(w,g.player_survival,shaft,g.cell,"team_crank") and a.energy==7.0 and g.player_survival.energy==human_before and gate.building.open,"exhausted worker cannot produce work")
	a.energy=96.0
	check(menu(g,shaft,"resource_build_team_crank") and not gate.building.open and is_equal_approx(float(a.energy),92.0),"same worker reverses real gate")
	check(stand(g,p+Vector2i(0,1)) and E.station_duration(w,g.cell,E.RECIPES.plank)==7,"craft speed uses component capability")
	check(not g.building_action(shaft,"craft"),"arbitrary component cannot open craft station")
	check(stand(g,p+Vector2i(2,1)) and not g.building_action(fire,"cook"),"unfueled hot station rejects")
	check(menu(g,fire,"resource_build_fuel") and menu(g,fire,"resource_build_cook"),"same fueled station allows actual cooking menu")
	g.craft_view.hide()
	check(clone(w)!=null,"canonical snapshot restores worker and mechanical state")
	await capture_day(g,"building_helper_final_dec10")
	root.remove_child(g);g.free();result()
