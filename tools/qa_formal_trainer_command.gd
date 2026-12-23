extends SceneTree
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const Command=preload("res://runtime/ecology/ecology_trainer_command.gd")
var failures:=0
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures+=1
	print("PASS " if ok else "FAIL ",label)
func report()->void:
	print("COMMAND_QA ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
func key(code:int)->InputEventKey:
	var e:=InputEventKey.new(); e.keycode=code; e.pressed=true; return e
func mouse(at:Vector2,button:int)->InputEventMouseButton:
	var e:=InputEventMouseButton.new(); e.position=at; e.button_index=button; e.pressed=true; return e
func center(game,uid:String)->Vector2:
	var n:Node2D=game.ecology_view.actors[uid]
	return n.get_global_transform_with_canvas()*Vector2(0,-float(n.get_meta("physical_height",0.0))-8)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game)
	await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal scene and founders")
	var id:=Trainer.PLAYER
	check(Trainer.register(w,id,10),"trainer bag")
	var at:=Vector2i(-1,-1)
	for y in range(game.cell.y-4,game.cell.y+8):
		for x in range(game.cell.x-4,game.cell.x+8):
			var p:=Vector2i(x,y)
			if w.distance(p,game.cell)<2 or w.distance(p,game.cell)>5: continue
			if [p,p+Vector2i.RIGHT,p+Vector2i.DOWN,p+Vector2i.RIGHT+Vector2i.DOWN].all(func(q):return w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q)) and [p,p+Vector2i.RIGHT].all(func(q):return w.region_id(q)==w.region_id(game.cell) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(q.x*32.0,q.y*32.0,8))):
				at=p; break
		if at.x>=0: break
	check(at.x>=0,"actual reachable open fixture tiles")
	if at.x<0: report(); return
	var uid:String=w.spawn("CATERPIE",at,"FEMALE")
	var foe:String=w.spawn("CATERPIE",at+Vector2i.RIGHT,"MALE")
	check(uid!="" and foe!="","native fixture spawn without deleting founders")
	if uid=="" or foe=="": report(); return
	var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[foe]
	# Controlled pre-battle inputs; actual attack, cost, evasion and outcomes not injected.
	for p in [a,b]:
		p.activity="rest"; p.hunger=5; p.thirst=5; p.energy=95; p.stress=0; p.social=20
		p.relationships[foe if p.uid==uid else uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	Trainer.bind(w,a,id,"POKEBALL",false)
	a.relationships[id]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	game.ecology_view.sync_actors()
	game.camera.force_update_scroll()
	check(game.ecology_view.actors.has(foe),"real target sprite exists")
	if not game.ecology_view.actors.has(foe): report(); return
	var click:Vector2=center(game,foe)
	game._unhandled_input(mouse(click,MOUSE_BUTTON_LEFT))
	check(game.ecology_view.selected==foe,"left click selects visible target")
	check(not game.trainer_battle_key(key(KEY_SPACE)),"outside battle Space retains interaction")
	var cycle_key:=key(KEY_TAB);cycle_key.shift_pressed=true
	check(game.trainer_battle_key(cycle_key) and game.trainer_battle_member()==uid,"Shift+Tab selects existing partner")
	game.trainer_panel_update()
	check(not is_instance_valid(game.trainer_panel) or not game.trainer_panel.visible,"idle battle panel stays hidden; challenge through context")
	var context_event:=mouse(click,MOUSE_BUTTON_RIGHT);context_event.shift_pressed=true
	game._unhandled_input(context_event)
	check(is_instance_valid(game.trainer_menu) and game.trainer_menu.visible and game.trainer_menu_rows[0].kind=="start","right click context challenge visible")
	if is_instance_valid(game.trainer_menu):
		game.trainer_menu.id_pressed.emit(0); game.trainer_menu.hide()
	var started:Dictionary={"ok":w.duel_of(uid)!=""}
	check(started.get("ok",false),"context challenge starts native battle")
	if not started.get("ok",false):
		print("DIAG ",started," cell ",game.cell," at ",at," hear ",Command.hear(w,id,game.cell,a)," eligible ",w.Combat.eligible(w,a)," ",w.Combat.eligible(w,b)," venue ",w.Combat.venue(w,a,b))
		report(); return
	var sid:String=w.duel_of(uid)
	for i in range(12):
		w.Combat.tick(w)
		if w.duels.has(sid) and w.duels[sid].phase=="realtime": break
		w.advance_realtime(0.5)
	check(w.duels.has(sid) and w.duels[sid].phase=="realtime","native assembly reaches real-time motor")
	if not w.duels.has(sid) or w.duels[sid].phase!="realtime": report(); return
	var s:Dictionary=w.duels[sid]; var m:Dictionary=s.rt.motors[uid]
	game.trainer_panel_update()
	var controls:VBoxContainer=game.trainer_panel_buttons
	check(controls.get_child_count()==4 and controls.get_child(0) is GridContainer and controls.get_child(0).columns==2 and controls.get_child(1).get_child_count()==3 and controls.get_child(2) is OptionButton,"simplified two-column moves, three reactions, one tactic dropdown")
	check([KEY_F4,KEY_F6,KEY_F7,KEY_F8,KEY_F9,KEY_F10,KEY_F11,KEY_F12,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9].all(func(code):return not game.trainer_battle_key(key(code))),"old battle shortcut bank removed")
	var before:int=w.Realtime.Stamina.units(a)
	check(not Command.issue(w,"trainer:foreign",game.cell,uid,"move","TACKLE").ok,"foreign trainer refused")
	check(not Command.issue(w,id,Vector2i(-1,-1),uid,"move","TACKLE").ok,"unheard order refused")
	check(not game.trainer_battle_action("move","NONEXISTENT").ok,"unknown move refused")
	var move:String="TACKLE"
	for slot in a.moves:
		if slot.id!="TACKLE" and w.Realtime.Program.knows(w,a,w.Realtime.Program.native_recipe(w,slot.id)): move=slot.id; break
	var clicked:=false
	for i in range(a.moves.size()):
		if a.moves[i].id==move:
			var btn:Button=controls.get_child(0).get_child(i)
			if not btn.disabled: btn.pressed.emit(); clicked=true
	check(clicked and m.get("trainer_order",{}).get("move")==move,"clicking move button submits learned move")
	check(w.Realtime.Stamina.units(a)==before and m.attack.is_empty(),"order itself pays nothing")
	var o:Dictionary=m.get("trainer_order",{}).duplicate(true)
	check(not o.is_empty() and o.react>o.issued,"reaction delay")
	check(w.Realtime.valid(w,s,w.animals),"pending order valid in native session")
	var snapshot:Dictionary=w.snapshot()
	var reloaded=load("res://runtime/ecology/caterpie_world.gd").new()
	reloaded.configure_kanto_test_profile(true)
	reloaded.spatial_motion_enabled=true; reloaded.size_variation_enabled=true; reloaded.realtime_combat_enabled=true; reloaded.continuous_ground_enabled=true; reloaded.continuous_space_enabled=true
	reloaded.bird_family_enabled=true; reloaded.caves_enabled=true; reloaded.environment_enabled=true; reloaded.rodent_family_enabled=true
	var restored:bool=reloaded.restore(snapshot)
	check(restored and reloaded.duels[sid].rt.motors[uid].trainer_order==o,"pending order snapshot restores")
	if restored:
		var impossible:Dictionary={"op":"lte","metric":"target_distance","value":0}
		var order:Dictionary=Command.issue(reloaded,id,game.cell,uid,"move",move,foe,impossible)
		check(order.ok,"conditional order accepted")
		for i in range(25): reloaded.advance_realtime(reloaded.Motor.DT)
		check(not reloaded.events.any(func(e):return e.uid==uid and e.kind=="rt_move_released" and e.data.session==sid),"unsatisfied condition does not release attack")
	var released:=false
	for i in range(250):
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="rt_move_released" and e.uid==uid and e.data.move==move and e.data.session==sid):
			released=true; break
		if not w.duels.has(sid): break
	check(released,"specified move actually released by native physics")
	check(released and w.events.any(func(e):return e.kind=="rt_move_released" and e.uid==uid and e.data.move==move and w.Realtime.Stamina.valid_cost(e.data,move)),"native paid release receipt")
	check(released and w.events.any(func(e):return e.kind=="trainer_order_executed" and e.uid==uid and e.data.get("move")==move),"one-shot order consumed")
	if w.duels.has(sid):
		check(not m.has("trainer_order"),"autonomy resumes after order")
		check(game.trainer_battle_action("tactic","defend").ok and m.trainer_tactic=="defend","persistent tactic")
		check(game.trainer_battle_action("tactic","auto").ok and not m.has("trainer_tactic"),"clear tactic")
		check(not game.trainer_battle_action("jump").ok,"unsupported jump refuses without teleport")
		check(game.trainer_battle_key(key(KEY_SPACE)) and m.get("trainer_order",{}).get("kind")=="evade","Space submits urgent adaptive evade")
		var pos0:Vector3=w.Motor.point3(w,a)
		for i in range(180):
			w.advance_realtime(w.Motor.DT)
			if "--trace-evade" in OS.get_cmdline_user_args():
				if w.duels.has(sid) and i%3==0:print("DODGE_TRACE ",i," tick ",s.rt.ticks," own ",m.phase," stun ",m.stun," order ",m.get("trainer_order",{})," foe ",s.rt.motors[foe].phase," threat ",m.get("threat",{})," dist ",w.Motor.point(a).distance_to(w.Motor.point(b))," energy ",a.energy)
			if not w.duels.has(sid): break
			if w.events.any(func(e):return e.uid==uid and e.kind=="trainer_order_executed" and e.data.get("kind")=="evade"): break
		var dodged:bool=w.events.any(func(e):return e.uid==uid and e.kind=="trainer_order_executed" and e.data.get("kind")=="evade")
		check(dodged and w.events.any(func(e):return e.uid==uid and e.kind=="rt_evade_started" and w.Realtime.Stamina.valid_cost(e.data,"EVADE")),"urgent command caused paid physical dodge")
		if dodged and w.duels.has(sid):
			for i in range(12): w.advance_realtime(w.Motor.DT)
			check(w.Motor.point3(w,a).distance_to(pos0)>0.1,"actual dodge displacement")
	else:
		check(false,"battle ended before reaction tests")
	game.queue_free()
	await process_frame
	report()
