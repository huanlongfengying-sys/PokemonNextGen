extends "res://tools/qa_partner_natural_resume_0844_dec13.gd"
const IN="res://qa_reports/partner_natural_navigation_0916_dec13.json"
const OUT="res://qa_reports/partner_natural_rescue_0922_dec13.json"

func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(IN));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame
	if not g.apply_snapshot(doc.state):quit(3);return
	var w=g.ecology;var original:Vector2i=g.cell
	print("RESCUE_START ",g.cell," ",w.minute," ",identity(w.animals[uid])==identity(doc.state.ecology.animals[uid]))
	# Select the HUD member and issue the genuine recall key immediately.
	var slot:=party_slot(g,uid)
	if slot!=null:
		mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
		key(root,KEY_V);await process_frame;await wait_walk(g,Time.get_ticks_msec()+12000)
		print("RESCUE_RECALL ",T.contained(w.animals[uid])," ",g.ecology_view.interaction_notice)
	# Use the real speed widget, and do not assume the popup click succeeded.
	var button:OptionButton=g.player_speed_button
	mouse(root,button.get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
	var popup:=button.get_popup()
	if popup.visible:
		key(popup,KEY_HOME);key(popup,KEY_ENTER);await process_frame
	print("RESCUE_SPEED ",g.ecology_time_multiplier," ",popup.visible)
	if popup.visible:popup.hide()
	# Both directions are legitimate adjacent terrain; use real mouse input.
	for p in [original+Vector2i.DOWN,original+Vector2i.DOWN*3,Vector2i(66,10),Vector2i(60,10)]:
		if not w.animals[uid].alive:break
		var moved:bool=await walk(g,p)
		print("RESCUE_WALK ",moved," ",g.cell," ",g.ecology_view.interaction_notice)
		if moved:break
	if g.cell==original:
		Input.action_press("ui_down");await create_timer(1.5).timeout;Input.action_release("ui_down")
		await create_timer(0.3).timeout
		print("RESCUE_KEY ",g.cell," ",g.ecology_view.interaction_notice)
	var a:Dictionary=w.animals[uid]
	if a.alive and not T.contained(a) and T.physical_contact(w,g.cell,a,6):
		slot=party_slot(g,uid)
		if slot!=null:
			mouse(root,slot.get_child(1).get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame;await wait_walk(g,Time.get_ticks_msec()+10000)
			print("RESCUE_RECALL_RETRY ",T.contained(a)," ",g.ecology_view.interaction_notice)
	await shot("natural_rescue_0922")
	write_journal(g,uid,OUT)
	print("RESCUE_RESULT ",JSON.stringify({"moved":g.cell!=original,"alive":a.alive,"hp":a.hp,"contained":T.contained(a),"minute":w.minute,"speed":g.ecology_time_multiplier}))
	quit(0 if g.cell!=original and a.alive and T.contained(a) else 1)
