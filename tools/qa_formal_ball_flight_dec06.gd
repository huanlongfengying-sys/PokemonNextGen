extends "res://tools/qa_formal_wild_end.gd"
const F=preload("res://runtime/ecology/ecology_trainer_ball_flight.gd")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var id:=T.PLAYER
	check(T.register(w,id,10),"native bag")
	var a:Dictionary={};var point:=Vector2i(-1,-1)
	for candidate in w.animals.values():
		if not T.quiet(w,candidate) or candidate.hp<=0:continue
		var here:Vector2i=w.pos(candidate.cell)
		for d in w.DIRS:
			var p:Vector2i=here+d*3
			if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
			if T.eligible(w,id,p,candidate):a=candidate;point=p;break
		if not a.is_empty():break
	check(not a.is_empty(),"real eligible wild target")
	if a.is_empty():result();return
	check(game.load_map(w.region_id(point),point,2),"formal player placed")
	w=game.ecology
	var uid:String=a.uid;a=w.animals[uid]
	var original_count:int=w.animals.size();var before:int=T.bag(w,id).quantity("POKEBALL")
	var launch:Dictionary=game.trainer_action("throw",uid)
	check(launch.get("pending",false) and game.trainer_ball_flight!=null,"actual formal throw creates projectile")
	if game.trainer_ball_flight==null:result();return
	var flight=game.trainer_ball_flight
	check(T.bag(w,id).quantity("POKEBALL")==before-1 and not T.contained(a),"one ball charged before hit; target still free")
	check(not game.trainer_action("throw",uid).get("ok",false),"reject overlapping throw")
	check(flight.sprite.texture!=null and flight.sprite.texture.get_width()>0 and flight.sprite.hframes==8,"original eight-frame ball sprite loaded as one ball")
	var begin:Vector2=flight.point
	game.tick_trainer_ball(0.18);game.tick_trainer_ball(0.04)
	check(flight.point.distance_to(begin)>0.1 and flight.result.is_empty(),"actual finite-speed travel before settlement")
	if DisplayServer.get_name()!="headless":
		game.ecology_view.hud_canvas.visible=false
		await process_frame;await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.motion-unification/mass-battle-dec06"))
		root.get_texture().get_image().save_png("res://.motion-unification/mass-battle-dec06/ball-flight.png")
	var steps:=0
	while flight.result.is_empty() and steps<200:
		game.tick_trainer_ball(0.016);steps+=1
	check(not flight.result.is_empty(),"first actual swept contact settles")
	check(w.events.filter(func(e):return e.kind=="trainer_ball_thrown" and e.uid==uid).size()==1,"one settlement receipt")
	var result_row:Dictionary=flight.result.duplicate()
	check(T.contained(a)==result_row.get("caught",false) and w.animals.size()==original_count,"same native identity; capture only on success")
	check(not T.settle_throw(w,flight.token,true).get("ok",false),"cannot settle paid token twice")
	while game.trainer_ball_flight!=null and steps<500:
		game.tick_trainer_ball(0.016);steps+=1
	check(game.trainer_ball_flight==null,"shake/fade lifecycle frees flight")
	check(T.bag(w,id).quantity("POKEBALL")==before-1 and clone(w)!=null,"canonical bag and actor restore after throw")
	# Normal native rolls only; repeat real paid flights, no forced result.
	var attempts:=1
	while not T.contained(a) and attempts<before:
		w.Defense.clear(w,a,"qa_next_native_throw")
		var capture:Dictionary=game.trainer_action("throw",uid,"POKEBALL")
		if not capture.get("pending",false):break
		attempts+=1
		var winning=game.trainer_ball_flight
		for i in range(500):
			game.tick_trainer_ball(0.016)
			if game.trainer_ball_flight==null:break
		print("CAPTURE_RETRY ",attempts," ",winning.result)
	check(T.contained(a) and T.team(w,id)==[uid],"normal physical ball genuinely captures original UID")
	check(T.bag(w,id).quantity("POKEBALL")==before-attempts and clone(w)!=null,"actual capture ownership and all item debits restore")
	print("BALL_METRICS ",result_row," path ",flight.travelled," steps ",steps)
	game.queue_free();await process_frame;result()
