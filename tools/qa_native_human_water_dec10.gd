extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	var start:=Vector2i(14,8)
	check(w.walkable(start) and w.SpatialMotion.player_clear(w,start,start),"historical dry-side position is legal")
	if not w.walkable(start) or not w.SpatialMotion.player_clear(w,start,start):result();return
	check(g.load_map(w.region_id(start),start,2) and g.activate_native_avatar(),"native avatar admitted on dry side")
	if not g.native_avatar.active():result();return
	var a:Dictionary=g.player_native_actor();var uid:String=a.uid;var before:int=g.map_id
	a.hunger=0.0;a.thirst=64.0;a.energy=100.0;a.sleep_pressure=0.0;a.human_due=w.minute
	g.native_avatar.publish(g);g.player_auto_toggle()
	check(g.auto_player.enabled and not w.Realtime.Command.directly_controlled(w,a),"real native autopilot toggle")
	var drank:=false;var crossed:=false;var last:Vector2i=start;var steps:=0;var mins:int=w.minute
	for i in range(100):
		w.tick()
		while w.biology_pending():w.advance_biology(0)
		for j in range(300):
			if not a.has("rt_walk"):break
			w.Motor.advance_walk(w,a)
			g.native_avatar.sync_view(g)
		g.native_avatar.sync_view(g)
		if g.cell!=last:steps+=w.distance(last,g.cell);last=g.cell
		crossed=crossed or g.map_id!=before
		if w.recent_events("player_drank").any(func(e):return e.data.get("owner")==w.Trainer.PLAYER):
			drank=true;break
		if i%10==0:print("WATER_ROUTE ",i," ",g.cell," thirst=",a.thirst," energy=",a.energy," due=",a.human_due," minute=",w.minute)
	check(crossed,"same native body crossed display seam")
	check(drank and a.thirst<64.0 and steps>0,"actual finite water consumed after paid native movement")
	check(w.Vitals.percent(a)>0 and g.native_avatar.uid==uid and g.auto_player.enabled,"alive, same identity, autonomous")
	print("WATER_DONE ",{"steps":steps,"minutes":w.minute-mins,"cell":g.cell,"thirst":a.thirst,"hp":w.Vitals.percent(a)})
	root.remove_child(g);g.free();result()
