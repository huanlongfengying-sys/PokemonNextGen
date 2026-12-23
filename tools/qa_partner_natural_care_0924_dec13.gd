extends "res://tools/qa_partner_natural_resume_0844_dec13.gd"
const OUT="res://qa_reports/partner_natural_care_0924_dec13.json"

func settle(g,seconds:float=0.5)->void:
	await create_timer(seconds).timeout
	var stop:=Time.get_ticks_msec()+10000
	while Time.get_ticks_msec()<stop and (not g.simulation_inputs.is_empty() or g.busy or not g.trainer_input_queue.is_empty() or not g.player_intent.is_empty() or g.player_nav_goal.x>=0):await process_frame
func click(g,button:Control,mouse_button:int=MOUSE_BUTTON_LEFT)->void:
	if not is_instance_valid(button):return
	mouse(root,button.get_global_rect().get_center(),mouse_button);await process_frame;await settle(g)
func wait_walk(g,deadline:int)->void:
	await create_timer(0.35).timeout
	while Time.get_ticks_msec()<deadline and (not g.simulation_inputs.is_empty() or g.player_nav_goal.x>=0 or g.busy or not g.player_intent.is_empty() or g.trainer_ball_flight!=null or not g.trainer_input_queue.is_empty()):await process_frame

func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(JOURNAL));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame
	key(root,KEY_1);await settle(g)
	if g.ecology_time_multiplier!=1.0:print("CARE_SPEED_FAILED ",g.ecology_time_multiplier);quit(3);return
	if not g.apply_snapshot(doc.state):quit(4);return
	var w=g.ecology;var original:Vector2i=g.cell
	print("CARE_START ",identity(w.animals[uid])==identity(doc.state.ecology.animals[uid])," speed=",g.ecology_time_multiplier," minute=",w.minute)
	# Move the player through ordinary real input before releasing the partner.
	Input.action_press("ui_right");await create_timer(1.0).timeout;Input.action_release("ui_right");await settle(g)
	print("CARE_MOTION ",original," -> ",g.cell)
	# Find an actual visible fruit lead, not a manufactured resource.
	var harvested:=false
	for dest in [g.cell,Vector2i(60,10),Vector2i(66,10),Vector2i(68,13)]:
		if not w.animals[uid].alive:break
		if w.distance(g.cell,dest)>2 and is_instance_valid(g.trainer_menu):await walk(g,dest)
		if not await open_field(g):continue
		var rows:Array=g.fieldwork.rows
		print("CARE_FIELD ",g.cell," ",rows.map(func(r):return [r.kind,r.id,r.distance]))
		var i:int=g.trainer_menu_rows.find_custom(func(row):return row.kind=="field" and str(row.value).is_valid_int() and int(row.value)<rows.size() and rows[int(row.value)].kind=="fruit")
		if i>=0:
			await select_menu(g,i);await settle(g,0.6)
			if await open_field(g):
				rows=g.fieldwork.rows;i=g.trainer_menu_rows.find_custom(func(row):return row.kind=="field" and str(row.value).is_valid_int() and int(row.value)<rows.size() and rows[int(row.value)].kind=="fruit" and rows[int(row.value)].distance<=1)
				if i>=0:await select_menu(g,i);await settle(g,0.5)
		if is_instance_valid(g.trainer_menu):g.trainer_menu.hide();await process_frame
		var bag=T.bag(w,T.PLAYER)
		harvested=bag.counts.keys().any(func(id):return w.Entities.Berries.wild_food(id) and bag.quantity(id)>0)
		print("CARE_STOCK ",bag.counts)
		if harvested:break
	if harvested:
		key(root,KEY_TAB);await settle(g)
		if g.player_bag_open():
			var view=g.player_bag_view
			await click(g,view.tabs[4])
			if view.list.item_count>0:
				await click(g,view.action)
				var menu:PopupMenu=view.item_targets
				var i:=-1
				for j in range(menu.item_count):
					var row:Dictionary=menu.get_item_metadata(j)
					if row.uid==uid and row.mode=="feed":i=j;break
				if i>=0 and menu.visible:
					var rect:Rect2=menu.get_item_rect(i) if menu.has_method("get_item_rect") else Rect2(0,6+i*29,menu.size.x,29)
					mouse(menu,rect.get_center(),MOUSE_BUTTON_LEFT);await settle(g)
					if menu.visible:mouse(root,Vector2(menu.position)+rect.get_center(),MOUSE_BUTTON_LEFT);await settle(g)
			key(root,KEY_TAB);await settle(g)
	var slot:=party_slot(g,uid)
	if slot!=null:
		await click(g,slot.get_child(0))
		key(root,KEY_V);await settle(g)
		witness(g,uid,"released")
		for i in range(3):
			if w.animals[uid].trainer_mode=="follow":break
			key(root,KEY_M);await settle(g)
		key(root,KEY_J);await settle(g)
		witness(g,uid,"company")
		await shot("natural_care_0924")
		if not T.contained(w.animals[uid]):
			Input.action_press("ui_down");await create_timer(0.45).timeout;Input.action_release("ui_down");await settle(g,2.0)
			witness(g,uid,"walk_together")
			key(root,KEY_V);await settle(g)
	write_journal(g,uid,OUT)
	var a:Dictionary=w.animals[uid]
	print("CARE_RESULT ",JSON.stringify({"minute":w.minute,"alive":a.alive,"moved":g.cell!=original,"company":Partner.count(a,T.PLAYER,"company"),"food":Partner.count(a,T.PLAYER,"food"),"care":Partner.count(a,T.PLAYER,"care"),"contained":T.contained(a),"hp":a.hp,"harvested":harvested,"speed":g.ecology_time_multiplier}))
	quit(0 if a.alive and Partner.count(a,T.PLAYER,"company")>0 else 1)
