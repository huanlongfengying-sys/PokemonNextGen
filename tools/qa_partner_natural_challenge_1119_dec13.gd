extends "res://tools/qa_partner_natural_challenge_1110_dec13.gd"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_input_trace_1117_dec13.json"));var uid:String=doc.uid
	var g=load("res://tools/qa_partner_input_trace_scene_1117.gd").new();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):print("RESTORE_REJECTED");quit(4);return
	await settle(g)
	print("RESTORE_ACCEPTED ",g.ecology.minute)
	var w=g.ecology;var a:Dictionary=w.animals[uid];var slot:=party_slot(g,uid)
	if slot==null:print("PARTY_WIDGET_NOT_READY");quit(5);return
	print("PARTY_DEFAULT ",g.trainer_battle_member())
	if g.primary_panel_open():key(root,KEY_ESCAPE);await settle(g)
	print("INPUT_DIAG ",g.input_enabled," panel=",g.primary_panel_open()," trainer=",g.trainer_input_ready()," avatar=",g.native_avatar.active()," busy=",g.busy," dialog=",g.dialog_open," lease=",g.simulation_owner.active())
	var before:int=w.totals.battle_serial;var result:Dictionary={};var started:=false
	var origin:Vector2i=g.cell
	for i in range(5):
		if not a.alive or a.hp<=0:break
		print("FIELD_READY ",JSON.stringify({"minute":w.minute,"cell":str(g.cell),"actor":a.cell,"hp":a.hp,"energy":a.energy,"hunger":a.hunger,"thirst":a.thirst,"activity":a.activity,"active":w.Climate.active(w,a),"ready":w.Combat.trainer_challenge_ready(w,a)}))
		if a.hunger>=30.0:
			if await open_field(g):
				print("VISIBLE_ROWS ",g.fieldwork.rows.map(func(r):return [r.kind,r.id,r.distance]));g.trainer_menu.hide();await process_frame
			if await seek_visible(g,"fruit"):
				await seek_visible(g,"fruit")
				var bag=T.bag(w,T.PLAYER)
				if bag.counts.keys().any(func(id):return w.Entities.Berries.wild_food(id) and bag.quantity(id)>0):await feed(g,uid)
			else:
				key(root,KEY_3);await create_timer(3.0).timeout;key(root,KEY_1);await settle(g)
		if a.alive and w.Combat.trainer_challenge_ready(w,a):
			if await try_visible(g,uid):started=true;break
			if await seek_visible(g,"scout"):
				if await try_visible(g,uid):started=true;break
		if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
		if await open_field(g):g.trainer_menu.hide();await process_frame
		var d:Vector2i=[Vector2i(-8,0),Vector2i(-8,4),Vector2i(0,-8),Vector2i(0,-8),Vector2i(8,0)][i%5]
		if is_instance_valid(g.trainer_menu):await walk(g,g.cell+d);await settle(g)
		else:
			var action:String="ui_left" if d.x<0 else "ui_right" if d.x>0 else "ui_up"
			Input.action_press(action);await create_timer(2.0).timeout;Input.action_release(action);await settle(g)
	if started:
		var end:=Time.get_ticks_msec()+30000;var ordered:=false
		while Time.get_ticks_msec()<end and a.alive and a.hp>0:
			await process_frame
			for e in w.recent_events("battle_action"):
				if e.uid==uid and int(e.data.serial)>before and w.Realtime.Program.same_recipe(e.data.get("program",{}),a.skill_research.recipe) and e.data.get("damage",0)>0:result=e.data;break
			if not result.is_empty() or w.duel_of(uid)=="" or w.Vitals.percent(a)<20.0:break
			if not ordered and is_instance_valid(g.trainer_panel) and g.trainer_panel.visible:
				var id:String="recipe:"+w.Realtime.Program.recipe_key(a.skill_research.recipe)
				for group in g.trainer_panel_buttons.get_children():
					for btn in group.get_children():
						if btn is Button and btn.get_meta("move_id","")==id and not btn.disabled:await click(g,btn);ordered=true;break
					if ordered:break
	print("NATURAL_1119 ",JSON.stringify({"started":started,"receipt":result,"uid":uid,"minute":w.minute,"alive":a.alive,"hp":a.hp,"energy":a.energy,"hunger":a.hunger,"research":a.skill_research,"cell":str(g.cell),"food":Partner.count(a,T.PLAYER,"food"),"company":Partner.count(a,T.PLAYER,"company")}))
	await shot("natural_challenge_1119");write_journal(g,uid,"res://qa_reports/partner_natural_challenge_1119_dec13.json")
	quit(0 if not result.is_empty() else 1)
