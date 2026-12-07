extends "res://tools/qa_formal_wild_end.gd"
func screenshot(name:String)->void:
	if DisplayServer.get_name()=="headless":return
	await process_frame;await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.motion-unification/player-feedback-dec06"))
	root.get_texture().get_image().save_png("res://.motion-unification/player-feedback-dec06/"+name+".png")
func key(game,k:int)->void:
	var e:=InputEventKey.new();e.keycode=k;e.pressed=true;game._unhandled_key_input(e)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var id:=T.PLAYER
	check(T.register(w,id,10),"native bag")
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-5,game.cell.y+6):
		for x in range(game.cell.x-5,game.cell.x+6):
			var q:=Vector2i(x,y)
			if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>5:continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i(1,1)].all(func(c):return w.inside(c) and w.walkable(c) and w.SpatialMotion.player_clear(w,c,c) and w.region_id(c)==w.region_id(game.cell) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(c.x*32.0,c.y*32.0,8))):p=q;break
		if p.x>=0:break
	check(p.x>=0,"legal actual terrain")
	if p.x<0:result();return
	var a:=actor(w,p,20,"TACKLE");var b:=actor(w,p+Vector2i.RIGHT,20,"TACKLE");var c:=actor(w,p+Vector2i.DOWN,15,"TACKLE")
	check(not a.is_empty() and not b.is_empty() and not c.is_empty(),"three native actors")
	if a.is_empty() or b.is_empty() or c.is_empty():result();return
	var uid:String=a.uid;var foe:String=b.uid;var other:String=c.uid
	T.bind(w,a,id,"POKEBALL",false);T.bind(w,c,id,"POKEBALL",true)
	for pair in [[a,b],[b,a]]:pair[0].relationships[pair[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	a.relationships[id]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	check(game.trainer_battle_action("start","",foe,"always",uid).get("ok",false),"native challenge admission")
	var sid:String=w.duel_of(uid)
	if sid=="":result();return
	check(w.duels[sid].phase=="assemble","real assembly")
	var cmd:Dictionary=game.trainer_battle_action("move","TACKLE",foe,"always",uid)
	check(cmd.get("pending",false) and game.trainer_input_queue.size()==1 and game.trainer_input_queue[0].session==sid,"queued order pinned to original session")
	var second:Dictionary=game.trainer_buffer("world","toggle",other,"POKEBALL")
	check(second.get("pending",false),"independent queued partner release")
	game.pump_trainer_input()
	check(not T.contained(c) and game.trainer_input_queue.size()==1 and game.trainer_input_queue[0].uid==uid,"assembling partner does not block independent release")
	w.Combat.finish(w,sid,"interrupted")
	game.pump_trainer_input()
	check(game.trainer_input_queue.is_empty() and game.ecology_view.interaction_notice.contains("原战斗"),"stale queued battle instruction explicitly cancelled")
	check(not w.events.any(func(e):return e.kind=="trainer_order" and e.uid==uid and e.data.get("session")==sid),"no stale order executed")
	check(w.hit(a,b,1,false,{"hostile":true}) and w.Realtime.Group.start_hostile(w,[uid,foe]),"new real hostile encounter")
	sid=w.duel_of(uid)
	if sid=="":result();return
	var s:Dictionary=w.duels[sid]
	game.player_party_select(uid);game.ecology_view.sync_actors(false);game.ecology_view.animate_actors(0.0)
	game.camera.force_update_scroll()
	check(game.ecology_view.actors.has(foe),"native opponent visible")
	if not game.ecology_view.actors.has(foe):result();return
	var n:Node2D=game.ecology_view.actors[foe]
	var click:=n.get_global_transform_with_canvas()*Vector2(0,-float(n.get_meta("physical_height",0.0))-8)
	var mouse:=InputEventMouseButton.new();mouse.pressed=true;mouse.button_index=MOUSE_BUTTON_RIGHT;mouse.position=click
	game._unhandled_input(mouse)
	var index:=-1
	for i in range(game.trainer_menu_rows.size()):
		if game.trainer_menu_rows[i].kind=="move" and game.trainer_menu_rows[i].value=="TACKLE":index=i
	check(index>=0 and game.trainer_menu_target==foe,"right click opponent offers native learned move")
	if index<0:result();return
	var menu_index:int=game.trainer_menu.get_item_index(index)
	check(game.trainer_menu.get_item_icon(menu_index) is AtlasTexture,"original type atlas in context menu")
	await screenshot("combat-context")
	game.trainer_menu.hide();game.trainer_menu.id_pressed.emit(index)
	var m:Dictionary=s.rt.motors[uid]
	check(m.get("trainer_order",{}).get("target")==foe,"mouse command addresses actual opposing UID")
	game.trainer_panel_update()
	var button:Button=game.trainer_panel_buttons.get_child(0).get_child(0)
	check(button.icon is AtlasTexture and button.text.contains("待命"),"native type icon and live pending status")
	await screenshot("pending")
	var paid:=false
	game.trainer_receipt_feedback()
	for i in range(400):
		w.advance_realtime(w.Motor.DT)
		if w.recent_events("trainer_order_executed").any(func(e):return e.uid==uid and e.data.get("session")==sid and e.data.get("move")=="TACKLE"):paid=true;break
		if not w.duels.has(sid):break
	check(paid,"actual mouse instruction paid and executed")
	if paid and w.duels.has(sid):
		game.trainer_receipt_feedback()
		check(game.ecology_view.interaction_notice.contains("已开始执行"),"actual executed receipt shown")
		game.trainer_panel_update()
		check(button.text.contains("s") and w.Realtime.Stamina.cooldown(a,"TACKLE")>0,"actual live cooldown shown")
		await screenshot("executed")
		var again:Dictionary=game.trainer_battle_action("move","TACKLE",foe,"always",uid)
		check(again.get("ok",false) and again.get("reason")=="cooldown_wait","cooldown order remains available")
		var prior:int=w.Realtime.Stamina.units(a)
		w.Combat.finish(w,sid,"interrupted")
		game.trainer_receipt_feedback()
		check(game.ecology_view.interaction_notice.contains("已取消"),"battle end cancels unexecuted command with receipt")
		check(w.recent_events("trainer_order_cancelled").filter(func(e):return e.uid==uid and e.data.get("session")==sid).size()==1,"exactly one cancellation receipt")
		check(w.Realtime.Stamina.units(a)==prior,"unexecuted cancellation does not charge stamina")
		game.trainer_panel_update()
		check(not game.trainer_panel.visible,"combat panel disappears at end")
	var queued:Dictionary=game.trainer_buffer("world","toggle",other,"POKEBALL")
	check(queued.get("pending",false),"queued world command before escape")
	key(game,KEY_ESCAPE)
	check(game.trainer_input_queue.is_empty() and not T.contained(c),"Esc cancels unsent input without state mutation")
	game.refresh_player_hud(1.0)
	check(game.player_speed_button.tooltip_text.contains("待模拟"),"backlog is exposed")
	check(clone(w)!=null,"canonical native snapshot restores")
	game.queue_free();await process_frame;result()
