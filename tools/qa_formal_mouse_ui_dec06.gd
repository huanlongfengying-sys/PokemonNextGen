extends "res://tools/qa_formal_wild_end.gd"
func screenshot(name:String)->void:
	if DisplayServer.get_name()=="headless":return
	await process_frame;await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.motion-unification/mouse-ui-dec06"))
	root.get_texture().get_image().save_png("res://.motion-unification/mouse-ui-dec06/"+name+".png")
func click(game,p:Vector2i)->void:
	var e:=InputEventMouseButton.new();e.pressed=true;e.button_index=MOUSE_BUTTON_RIGHT
	e.position=game.actor_layer.get_global_transform_with_canvas()*(Vector2(p)*32.0+Vector2(16,16))
	game._unhandled_input(e)
func key(game,code:int)->void:
	var e:=InputEventKey.new();e.keycode=code;e.pressed=true;game._unhandled_key_input(e)
func fx_count(game,name:String)->int:
	return game.actor_layer.get_children().filter(func(n):return str(n.name).begins_with(name) or n.has_meta(name)).size()
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var start:Vector2i=game.cell
	check(is_instance_valid(game.player_hud) and game.player_hud_panel.visible,"compact real HUD")
	check(not game.ecology_view.hud.get_parent().get_parent().visible and not game.ecology_view.inspector.visible,"no default debug overlay or auto-inspector")
	check(game.player_hud_panel.get_theme_stylebox("panel") is StyleBoxTexture and game.player_hud_panel.get_theme_stylebox("panel").texture!=null,"actual original UI texture")
	var goal:=Vector2i(-1,-1);var planned:Array[Vector2i]=[]
	for y in range(start.y-7,start.y+8):
		for x in range(start.x-7,start.x+8):
			var p:=Vector2i(x,y)
			if not w.inside(p) or w.distance(start,p)<5 or w.distance(start,p)>9 or not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
			var route:Array[Vector2i]=game.player_nav_route(p)
			if route.size()>w.distance(start,p) and route.size()<=16 and route.all(func(t):return w.SpatialMotion.player_clear(w,t,t)):
				goal=p;planned=route;break
		if goal.x>=0:break
	check(goal.x>=0,"native detour goal found")
	if goal.x<0:
		for y in range(start.y-5,start.y+6):
			for x in range(start.x-5,start.x+6):
				var p:=Vector2i(x,y)
				if not w.inside(p) or w.distance(start,p)<5 or not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
				var route:Array[Vector2i]=game.player_nav_route(p)
				if route.size()>=5 and route.size()<=16 and route.all(func(t):return w.SpatialMotion.player_clear(w,t,t)):goal=p;planned=route;break
			if goal.x>=0:break
	if goal.x<0:result();return
	game.camera.force_update_scroll()
	await screenshot("hud-default")
	click(game,goal)
	check(game.player_nav_goal==goal and game.player_nav_path==planned,"right click sets native path to exact clicked cell")
	check(is_instance_valid(game.player_click_fx) and game.player_click_fx.get_child_count()==2 and game.player_click_fx.get_child(0).texture!=null,"real textured right-click pulse and arrow")
	await screenshot("right-click")
	var prior:=start;var cells:Array[Vector2i]=[start];var legal:=true
	var t0:=Time.get_ticks_msec()
	for i in range(1200):
		await physics_frame
		if game.cell!=prior:
			if w.distance(prior,game.cell)!=1 or not w.walkable(game.cell):legal=false
			prior=game.cell;cells.append(prior)
		if game.player_nav_goal.x<0 and not game.busy:break
	check(game.cell==goal and game.player.position.distance_to(game.feet(goal))<0.01,"actual animated player reaches clicked target")
	check(legal and cells.size()>=6,"all steps adjacent and walkable; no teleport")
	check(cells.size()-1>=w.distance(start,goal),"real movement path")
	print("NAV_METRICS start ",start," goal ",goal," path ",cells," ms ",Time.get_ticks_msec()-t0)
	await screenshot("arrived")
	var uid:=""
	for d in w.DIRS:
		var p:Vector2i=goal+d*2
		if not w.inside(p) or not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
		uid=w.spawn("RATTATA",p,"MALE",false,[],true)
		if uid!="":break
	check(uid!="","real nearby native actor")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid]
	game.ecology_view.sync_actors(false);game.ecology_view.selected=uid;game.ecology_view.update_hud()
	check(not game.ecology_view.inspector.visible,"click selection does not open giant panel")
	key(game,KEY_E)
	check(game.ecology_view.formal_inspect_open and game.ecology_view.inspector.visible,"E opens actual actor inspector")
	await screenshot("e-inspector")
	key(game,KEY_E)
	check(not game.ecology_view.inspector.visible,"E closes inspector")
	key(game,KEY_H)
	check(not game.player_hud.visible,"H hides compact UI")
	key(game,KEY_H)
	check(game.player_hud.visible,"H restores compact UI")
	var id:=T.PLAYER
	check(T.register(w,id,10),"native bag")
	T.bind(w,a,id,"POKEBALL",true)
	game.player_custody_tick()
	var released:Dictionary=game.trainer_action("toggle",uid)
	check(released.get("ok",false) and not T.contained(a) and fx_count(game,"BallBurstFX")>0,"native release triggers real donor burst")
	await create_timer(0.28).timeout
	await screenshot("release")
	await create_timer(0.65).timeout
	var recalled:Dictionary=game.trainer_action("toggle",uid)
	check(recalled.get("ok",false) and T.contained(a) and fx_count(game,"BallBurstFX")>0,"native recall triggers visual return")
	await create_timer(0.13).timeout
	await screenshot("recall")
	await create_timer(0.70).timeout
	check(fx_count(game,"BallBurstFX")==0,"effect nodes clean up")
	check(clone(w)!=null,"no mutation by visual animation; native snapshot restores")
	game.queue_free();await process_frame;result()
