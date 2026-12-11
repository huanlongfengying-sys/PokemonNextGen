extends "res://tools/qa_human_combat_live_dec09.gd"
func run()->void:
	Engine.max_fps=60
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720
	var stand:=Vector2i(-1,-1);var target:=Vector2i(-1,-1);var d:=Vector2i.ZERO
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var p:=Vector2i(x,y)
			for dir in w.DIRS:
				if [p,p+dir,p+dir*2].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(p)):
					stand=p;target=p+dir*2;d=dir;break
			if stand.x>=0:break
		if stand.x>=0:break
	check(stand.x>=0,"actual clear ground lane")
	if stand.x<0:result();return
	check(g.load_map(w.region_id(stand),stand,2),"formal map entry")
	g.player_survival.energy=98.0;g.player_survival.hp=82.5
	check(g.activate_native_avatar(),"activate real native avatar in formal scene")
	if not g.native_avatar.active():result();return
	var uid:String=g.native_avatar.uid;var a:Dictionary=w.animals[uid]
	check(a.species_id=="HUMAN" and is_same(g.player_native_actor(),a) and absf(w.Vitals.percent(a)-82.5)<0.001,"one canonical actor and preserved old HP")
	check(w.SpatialMotion.player_collision_cells(w).is_empty() and not g.sprite.visible,"no duplicate physical body or sprite")
	var id:String=w.spawn("CATERPIE",target,"MALE",false,[],true)
	check(id!="","native target admitted")
	if id=="":result();return
	var b:Dictionary=w.animals[id]
	b.energy=100.0;b.hunger=0.0;b.thirst=0.0;b.sleep_pressure=0.0;b.size_value=0.5
	w.individual.update_level(b,18);b.hp=w.Vitals.maximum(b)
	var direction:=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	check(g.request_step(direction,true) and a.has("rt_walk"),"actual player movement command enters native owner")
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+8000
	while g.busy and Time.get_ticks_msec()<deadline:await process_frame
	check(not g.busy and g.cell==stand+d and w.pos(a.cell)==g.cell and g.player_survival.energy<98.0,"real frame-loop movement and synchronized HUD")
	check(g.player.position.distance_to(w.Motor.point(a)+Vector2(16,32))<0.1,"camera position follows actual motor")
	g.ecology_clock_enabled=false
	while w.biology_pending():w.advance_biology(0)
	await process_frame
	check(order(g,id,"punch"),"actual right-click menu attack")
	var sid:String=w.duel_of(uid)
	check(sid!="" and w.duels[sid].get("hostile",false) and g.human_fight.active(),"menu opens native session instead of legacy executor")
	g.ecology_clock_enabled=true
	deadline=Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<deadline and not w.recent_events("battle_action").any(func(e):return e.uid==uid and e.data.move=="CAPABILITY_PART_HAND"):await process_frame
	g.ecology_clock_enabled=false
	while w.biology_pending():w.advance_biology(0)
	var receipts:Array=w.recent_events("battle_action").filter(func(e):return e.uid==uid and e.data.move=="CAPABILITY_PART_HAND")
	check(not receipts.is_empty(),"actual paid native punch completed")
	check(w.recent_events("player_skill_result").is_empty() and g.human_fight.cast.is_empty(),"legacy attack executor was not used")
	check(absf(g.player_survival.hp-w.Vitals.percent(a))<0.001,"HUD HP mirrors native HP")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/native_avatar_live_dec09.png")
	var saved:Dictionary=g.snapshot()
	check(saved.get("native_player_uid")==uid and saved.ecology.animals.has(uid),"save stores real actor uid and state")
	check(g.apply_snapshot(saved) and g.native_avatar.uid==uid and g.ecology.animals.has(uid),"formal save reload retains same native actor")
	root.remove_child(g);g.free();result()
