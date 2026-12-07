extends "res://tools/qa_formal_wild_end.gd"
func shot(name:String)->void:
	if DisplayServer.get_name()=="headless":return
	await process_frame;await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.motion-unification/player-polish-dec06"))
	root.get_texture().get_image().save_png("res://.motion-unification/player-polish-dec06/"+name+".png")
func key(game,k:int)->void:
	var e:=InputEventKey.new();e.keycode=k;e.pressed=true;game._unhandled_key_input(e)
func mouse(game,screen:Vector2,button:int)->void:
	var e:=InputEventMouseButton.new();e.position=screen;e.button_index=button;e.pressed=true;game._unhandled_input(e)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var start:Vector2i=game.cell
	check(T.register(w,T.PLAYER,10),"native bag")
	var p:=Vector2i(-1,-1)
	for y in range(start.y-7,start.y+8):
		for x in range(start.x-7,start.x+8):
			var q:=Vector2i(x,y)
			if not w.inside(q) or w.distance(start,q)<6 or w.distance(start,q)>8 or not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
			var route:Array[Vector2i]=game.player_nav_route(q)
			if route.size()>=6 and route.size()<=14:p=q;break
		if p.x>=0:break
	check(p.x>=0,"distant reachable target position")
	if p.x<0:result();return
	var a:=actor(w,p,15,"TACKLE")
	check(not a.is_empty(),"real native wild actor")
	if a.is_empty():result();return
	var uid:String=a.uid
	game.ecology_view.sync_actors(false);game.ecology_view.animate_actors(0.0)
	await process_frame;game.camera.force_update_scroll()
	check(game.ecology_view.actors.has(uid),"target rendered")
	if not game.ecology_view.actors.has(uid):result();return
	var node:Node2D=game.ecology_view.actors[uid]
	var screen:=node.get_global_transform_with_canvas()*Vector2(0,-float(node.get_meta("physical_height",0.0))-8)
	mouse(game,screen,MOUSE_BUTTON_RIGHT)
	check(is_instance_valid(game.trainer_menu) and game.trainer_menu.visible and game.trainer_menu_target==uid,"ordinary right click context bound to actual target without party")
	if not is_instance_valid(game.trainer_menu):result();return
	var greet:=-1
	for i in range(game.trainer_menu_rows.size()):
		if game.trainer_menu_rows[i].value=="greet":greet=i
	check(greet>=0,"context has legal social action")
	await shot("context")
	if greet<0:result();return
	game.trainer_menu.hide();game.trainer_menu.id_pressed.emit(greet)
	check(not game.player_intent.is_empty() and game.player_nav_goal.x>=0,"far interaction creates actual approach")
	var old:=start;var steps:=0;var legal:=true
	for i in range(1500):
		await physics_frame
		if game.cell!=old:
			if w.distance(old,game.cell)!=1 or not w.walkable(game.cell):legal=false
			old=game.cell;steps+=1
		if game.player_intent.is_empty() and not game.busy:break
	check(steps>0 and legal and game.cell!=start,"actual walk before action")
	check(T.relation(a,T.PLAYER).last_contact>=0,"native greet after approach")
	check(w.events.filter(func(e):return e.kind=="trainer_contact" and e.uid==uid).size()==1,"one native contact receipt")
	print("APPROACH_METRICS ",start," -> ",game.cell," target ",a.cell," steps ",steps," trust ",T.relation(a,T.PLAYER))
	check(game.player_intent.is_empty() and game.player_nav_goal.x<0,"intent and route consumed once")
	T.bind(w,a,T.PLAYER,"POKEBALL",true)
	game.ecology_view.sync_actors(false);game.player_custody_tick();game.player_party_refresh()
	check(game.player_party_row.get_child_count()==7,"six slots plus ball selector")
	var slot:VBoxContainer=game.player_party_row.get_child(0)
	var icon:Button=slot.get_child(0);var toggle:Button=slot.get_child(1)
	check(icon.icon is AtlasTexture and icon.get_meta("party_uid")==uid,"real original species icon")
	check(T.contained(a) and toggle.text=="放出","slot reflects native custody")
	toggle.pressed.emit()
	check(not T.contained(a),"slot button releases original UID")
	check(game.player_pose_tween!=null and game.player_pose_tween.is_valid(),"actual trainer body gesture")
	await create_timer(0.65).timeout
	game.player_party_refresh();await shot("party")
	var slot2:VBoxContainer=game.player_party_row.get_child(0)
	var tog2:Button=slot2.get_child(1);tog2.pressed.emit()
	check(T.contained(a),"slot button recalls same UID")
	key(game,KEY_Q)
	check(is_instance_valid(game.player_ball_menu) and game.player_ball_menu.item_count>=1,"Q lists native inventory balls")
	if is_instance_valid(game.player_ball_menu):
		await shot("balls")
		game.player_ball_menu.id_pressed.emit(0);game.player_ball_menu.hide()
	check(game.player_ball_choice=="POKEBALL","ball selection uses actual item ID")
	var z:float=game.camera.zoom.x
	mouse(game,Vector2(400,300),MOUSE_BUTTON_WHEEL_UP)
	check(game.camera.zoom.x>z,"wheel zoom")
	mouse(game,Vector2(400,300),MOUSE_BUTTON_WHEEL_DOWN)
	check(absf(game.camera.zoom.x-z)<0.001,"wheel zoom reverses")
	var resource_point:=Vector2i(-1,-1)
	for y in range(game.cell.y-4,game.cell.y+5):
		for x in range(game.cell.x-4,game.cell.x+5):
			var rp:=Vector2i(x,y)
			if w.inside(rp) and w.resource_at(rp)!="" and w.resources.has(w.resource_at(rp)) and w.distance(game.cell,rp)>=2:
				var resource_intent:Dictionary={"kind":"resource_inspect","uid":w.resource_at(rp),"point":rp}
				if game.player_intent_route(resource_intent):resource_point=rp;game.player_nav_cancel();break
		if resource_point.x>=0:break
	check(resource_point.x>=0,"actual accessible resource")
	if resource_point.x>=0:
		game.camera.force_update_scroll()
		var rscreen:Vector2=game.actor_layer.get_global_transform_with_canvas()*(Vector2(resource_point)*32.0+Vector2(16,16))
		mouse(game,rscreen,MOUSE_BUTTON_RIGHT)
		check(game.trainer_menu.visible and game.trainer_menu_rows[0].kind=="resource","right click actual resource")
		if game.trainer_menu_rows[0].kind=="resource":
			game.trainer_menu.hide();game.trainer_menu.id_pressed.emit(1)
			for i in range(1200):
				await physics_frame
				if game.player_intent.is_empty() and not game.busy:break
			check(w.distance(game.cell,resource_point)<=1 and game.ecology_view.interaction_notice!="","real resource reached and inspected")
	game.player_order("approach",uid)
	key(game,KEY_ESCAPE)
	check(game.player_intent.is_empty() and game.player_nav_goal.x<0,"Esc cancels intent and route")
	game.player_speed_button.item_selected.emit(game.player_speed_button.get_item_index(5))
	check(game.ecology_time_multiplier==5.0,"UI speed uses native setter")
	game.set_ecology_speed(10.0)
	check(clone(w)!=null,"native snapshot remains valid")
	game.queue_free();await process_frame;result()
