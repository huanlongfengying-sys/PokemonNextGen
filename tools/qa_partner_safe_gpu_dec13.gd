extends "res://tools/qa_partner_handover_gpu_dec12.gd"
func select_row(g,kind:String,uid:String)->bool:
	for i in range(g.trainer_menu_rows.size()):
		var row:Dictionary=g.trainer_menu_rows[i]
		if row.kind!=kind or not str(row.value).is_valid_int():continue
		var r:Dictionary=g.fieldwork.rows[int(row.value)]
		if r.id!=uid or r.kind not in ["shiny","talented"]:continue
		var menu:PopupMenu=g.trainer_menu
		var index:int=menu.get_item_index(i)
		if index<0:return false
		var local:=Vector2(float(menu.size.x)*0.5,(float(index)+0.5)*float(menu.size.y)/float(menu.item_count))
		var hovered:=-1
		menu.index_pressed.connect(func(i):print("F_INDEX ",i),CONNECT_ONE_SHOT)
		var motion:=InputEventMouseMotion.new()
		motion.position=local;motion.global_position=local
		menu.push_input(motion,true)
		hovered=menu.get_focused_item()
		print("F_CLICK ",index," hover=",hovered," at=",local," menu=",menu.position," size=",menu.size)
		mouse(menu,local,MOUSE_BUTTON_LEFT)
		await process_frame
		if menu.visible:
			mouse(root,Vector2(menu.position)+local,MOUSE_BUTTON_LEFT);await process_frame
		return not menu.visible
	return false
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	if not w.trainers.has(T.PLAYER):T.register(w,T.PLAYER,10)
	var at:Vector2i=g.cell;var uid:="";var generated:=false
	for a in w.animals.values():
		if (a.shiny or Partner.visible_clue(a)!="") and T.capture_reason(w,T.PLAYER,at,a)=="" and w.Defense.human_policy(w,a,T.PLAYER,at).is_empty():uid=a.uid;break
	# Controlled placement only if natural nearby world has no visible rare.
	# Genes and appearance remain the actual native spawn result.
	if uid=="":
		for d in w.DIRS:
			var p:Vector2i=at+d*5
			if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
			var candidate:String=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
			if candidate=="":continue
			if T.capture_reason(w,T.PLAYER,at,w.animals[candidate])!="" or not w.Defense.human_policy(w,w.animals[candidate],T.PLAYER,at).is_empty():continue
			w.animals[candidate].size_value=0.005
			uid=candidate;generated=true;break
	ck(uid!="","nearby visible rare individual (controlled size if fixture)")
	if uid=="":print("NO_LOCAL_RARE");g.queue_free();await process_frame;quit(1);return
	var a:Dictionary=w.animals[uid];var prior:=JSON.stringify([a.uid,a.iv,a.birth_aptitude,a.ability,a.shiny])
	print("DISCOVER_CANDIDATE ",uid," ",a.species_id," generated=",generated)
	g.ecology_view.sync_actors();await process_frame
	key(root,KEY_F);await process_frame
	ck(is_instance_valid(g.trainer_menu) and g.trainer_menu.visible,"actual F menu opens")
	if not g.trainer_menu.visible:quit(1);return
	await shot("partner_safe_f_dec13")
	ck(await select_row(g,"field",uid),"actual input selects rare observation")
	await process_frame
	print("OBSERVATION_NOTICE ",g.ecology_view.interaction_notice)
	ck(g.ecology_view.interaction_notice.contains("经验+"),"safe observation settles actual fieldwork credit")
	await shot("partner_safe_observe_dec13")
	# Pursuit remains available immediately without farming observations.
	var selected:=false
	for attempt in range(10):
		key(root,KEY_F);await process_frame
		if attempt==0:ck(g.fieldwork.rows.any(func(r):return r.id==uid and r.get("observed",false)),"credited rare remains trackable")
		selected=await select_row(g,"field_stray_ball",uid)
		if not selected:break
		var before_count:int=w.recent_events("trainer_ball_thrown").size()
		var until:=Time.get_ticks_msec()+7000
		while Time.get_ticks_msec()<until:
			await process_frame
			if g.trainer_ball_flight==null and g.player_intent.is_empty() and w.recent_events("trainer_ball_thrown").size()>before_count:break
		if a.custody=="trainer":break
		if w.recent_events("trainer_ball_thrown").size()==before_count:break
	ck(selected,"actual F menu capture selection")
	print("CAPTURE_RESULT ",JSON.stringify({"notice":g.ecology_view.interaction_notice,"intent":g.player_intent,"throw_receipts":w.recent_events("trainer_ball_thrown"),"state":a.custody}))
	ck(a.custody=="trainer" and a.trainer_id==T.PLAYER,"native capture succeeds")
	if a.custody=="trainer":
		ck(JSON.stringify([a.uid,a.iv,a.birth_aptitude,a.ability,a.shiny])==prior,"same individual and genes")
		g.player_party_refresh();await process_frame
		for slot in g.player_party_row.get_children():
			if slot is VBoxContainer and slot.get_child(0).get_meta("party_uid","")==uid:
				mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_RIGHT);await process_frame;break
		ck(g.ecology_view.formal_inspect_open and g.ecology_view.selected==uid,"captured partner opens native inspector")
		await shot("partner_safe_owned_dec13")
	print("DISCOVER_GPU ",JSON.stringify({"checks":count,"failures":fails,"generated":generated}))
	g.queue_free();await process_frame;quit(0 if fails.is_empty() else 1)
