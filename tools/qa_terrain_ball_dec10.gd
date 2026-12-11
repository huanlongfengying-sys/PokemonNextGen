extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	check(H.enabled(w),"production heightfield")
	var low:=Vector2i(-1,-1);var high:=Vector2i(-1,-1);var best:=-1
	for y in range(5,w.map_height-5):
		for x in range(5,w.map_width-5):
			var q:=Vector2i(x,y);var p:=q+Vector2i.DOWN
			var drop:=H.height(w,q)-H.height(w,p)
			if drop<=H.MAX_WALK_RISE or H.height(w,q)<40 or drop<=best:continue
			if not w.walkable(p) or not w.walkable(q) or w.resource_at(p)!="" or not w.SpatialMotion.player_clear(w,p,p):continue
			best=drop;low=p;high=q
	check(low.x>=0,"actual mountain face with walking approach")
	if low.x<0:result();return
	check(stand(g,low) and g.activate_native_avatar(),"actual native player at mountain base")
	if not g.native_avatar.active():result();return
	g.input_enabled=true
	g.camera.reset_smoothing();await process_frame
	g.ecology_view.refresh_sections();g.climate_ambient.color=Color.WHITE
	var terrain:TileMapLayer=g.ecology_view.get_node("Terrain")
	var faces:TileMapLayer=g.ecology_view.height_faces
	var datum:=terrain.get_cell_tile_data(high)
	check(datum!=null and datum.texture_origin.y==H.display_height(w,high),"Godot inverse texture origin follows measured elevation")
	var pixels:int=H.display_height(w,high)-H.display_height(w,low)
	check(faces.get_cell_source_id(high)==pixels and faces.tile_set.get_source(pixels).texture.get_height()==pixels,"actual continuous opaque native cliff wall")
	check(not g.request_step(8,false) and g.cell==low,"ordinary up key cannot climb real cliff")
	var route:Array=w.route(low,high)
	check(route.is_empty() or H.path_allowed(w,[low]+route),"walking routes cannot cross cliffs")
	await capture("terrain_ball_dec10_mountain")
	print("MOUNTAIN ",low," -> ",high," drop=",best," display=",pixels)
	check(T.bag(w,T.PLAYER)!=null or T.register(w,T.PLAYER,10),"canonical bag")
	var player:Dictionary=g.player_native_actor()
	var target:Dictionary={};var launch:=Vector2i(-1,-1)
	for a in w.animals.values():
		if a.uid==player.uid or not T.quiet(w,a) or a.hp<=0 or a.has("underground"):continue
		var at:Vector2i=w.pos(a.cell)
		for d in w.DIRS:
			var p:Vector2i=at+d*3
			if not w.inside(p) or not w.walkable(p) or w.region_id(p)!=w.region_id(at) or w.resource_at(p)!="" or not w.SpatialMotion.player_clear(w,p,p):continue
			if T.capture_reason(w,T.PLAYER,p,a)!="":continue
			if H.height(w,p)!=H.height(w,at):continue
			target=a;launch=p;break
		if not target.is_empty():break
	check(not target.is_empty(),"real legal target and throwing position")
	if target.is_empty():result();return
	check(stand(g,launch),"same formal native player moves to QA start")
	g.camera.reset_smoothing()
	for i in range(8):await process_frame
	g.ecology_view.refresh_sections();g.ecology_view.sync_actors(false)
	g.climate_ambient.color=Color.WHITE
	var before:int=T.bag(w,T.PLAYER).quantity("POKEBALL")
	var reply:Dictionary=g.trainer_action("throw",target.uid)
	check(reply.get("pending",false) and g.trainer_ball_flight!=null,"production throw creates a ball")
	if g.trainer_ball_flight==null:result();return
	var ball=g.trainer_ball_flight
	print("BALL_SETUP thrower=",ball.token.thrower," player=",player.uid," frames=",ball.sprite.hframes," visible=",ball.sprite.visible," actors=",g.ecology_view.actors.has(player.uid)," pos=",ball.sprite.position)
	check(ball.token.thrower==player.uid and ball.sprite.visible and ball.sprite.hframes==8,"actual native thrower and original animated sprite")
	var actor:Node2D=g.ecology_view.actors.get(player.uid)
	check(is_instance_valid(actor) and actor.get_meta("battle_pose","")=="throw","visible native actor receives dedicated throwing pose")
	g.ecology_view.animator.update(actor,player,0.1,1.0,true)
	var player_sprite:Sprite2D=actor.get_node("Sprite")
	check(player_sprite.texture==g.ecology_view.animator.texture("player_throw") and player_sprite.frame_coords.x==1,"native character uses actual windup arm atlas")
	check(T.bag(w,T.PLAYER).quantity("POKEBALL")==before-1 and ball.result.is_empty(),"one paid ball before contact")
	g.tick_trainer_ball(0.12)
	check(ball.phase=="windup" and ball.result.is_empty(),"visible windup before release")
	await capture("terrain_ball_dec10_windup")
	for i in range(18):
		g.tick_trainer_ball(0.016)
		if ball.travelled>16.0:break
	check(ball.travelled>0.1 and ball.result.is_empty() and ball.sprite.visible,"ball leaves actual human body without self collision")
	check(ball.sprite.position.distance_to(H.project(w,H.relative(w,T.ball_point(ball.token,ball.point))))<0.01,"real arc and projected sprite agree")
	await capture("terrain_ball_dec10_flight")
	for i in range(160):
		if not ball.result.is_empty():break
		g.tick_trainer_ball(0.016)
	check(not ball.result.is_empty() and not ball.result.get("missed",true),"actual target contact, not self or invisible miss")
	check(ball.phase=="open" and is_instance_valid(ball.echo) and is_instance_valid(ball.ray),"capture uses actual target sprite and native ray")
	if ball.phase=="open":
		g.tick_trainer_ball(0.12)
		check(is_instance_valid(ball.echo) and ball.echo.scale.length()<Vector2(ball.echo_body.scale).length(),"real sprite visibly shrinks into ball")
		await capture("terrain_followup_capture_absorb")
	var breakout:=false
	for i in range(300):
		if g.trainer_ball_flight==null:break
		g.tick_trainer_ball(0.016)
		if ball.phase=="breakout" and not breakout:
			breakout=true
			await capture("terrain_followup_capture_breakout")
	check(ball.result.get("caught",false) or breakout,"failed throw reopens the ball and reveals target")
	check(g.ecology_view.capture_hidden_uid=="" and not is_instance_valid(ball.echo),"temporary capture presentation is released")
	check(g.trainer_ball_flight==null and T.bag(w,T.PLAYER).quantity("POKEBALL")==before-1,"shake lifecycle settles once")
	check(w.events.filter(func(e):return e.kind=="trainer_ball_thrown" and e.uid==target.uid).size()==1,"single native capture receipt")
	print("BALL ",ball.result," travelled=",ball.travelled," point=",ball.point)
	var tries:=1
	while target.alive and not T.contained(target) and tries<mini(before,8):
		w.Defense.clear(w,target,"qa_next_native_throw")
		var next:Dictionary=g.trainer_action("throw",target.uid)
		if not next.get("pending",false):break
		var f=g.trainer_ball_flight
		for i in range(350):
			g.tick_trainer_ball(0.016)
			if g.trainer_ball_flight==null:break
		tries+=1
		print("BALL_RETRY ",tries," ",f.result)
	check(T.contained(target) and target.uid in T.team(w,T.PLAYER),"actual successful capture enters player team")
	check(T.bag(w,T.PLAYER).quantity("POKEBALL")==before-tries,"actual throws debit exactly once each")
	var snapshot:Dictionary=g.snapshot()
	check(g.apply_snapshot(snapshot),"independent formal snapshot restores after throws")
	g.queue_free();await process_frame;result()
