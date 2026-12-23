extends "res://tools/qa_partner_natural_care_0924_dec13.gd"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_edge_0930_dec13.json"));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):print("RESTORE_FAILED");quit(4);return
	for pressed in [true,false]:
		var e:=InputEventKey.new();e.keycode=KEY_R;e.ctrl_pressed=true;e.pressed=pressed;root.push_input(e,true)
	await settle(g)
	var ed=g.ecology_view.skill_editor
	if not is_instance_valid(ed) or not ed.visible:print("EDITOR_FAILED ",g.ecology_view.interaction_notice);quit(5);return
	var a:Dictionary=g.ecology.animals[uid]
	var button:Button=ed.get_ok_button()
	button.gui_input.connect(func(e):print("OK_GUI_EVENT ",e.as_text()))
	button.pressed.connect(func():print("OK_PRESSED"))
	ed.confirmed.connect(func():print("CONFIRMED"))
	ed.recipe_submitted.connect(func(p):print("SUBMITTED ",p))
	print("EDITOR_STATE ",ed.position," ",ed.size," embedded=",root.gui_embed_subwindows," rect=",button.get_global_rect()," allowed=",not button.disabled," uid=",ed.actor.uid," draft=",ed.draft()," lease=",g.simulation_owner.active())
	await shot("natural_research_live_0942_before")
	var at:Vector2=button.get_global_rect().get_center()
	# The embedded window's coordinates are local; exercise actual input at
	# the visible screen position, then the window's keyboard focus route.
	mouse(root,Vector2(ed.position)+at,MOUSE_BUTTON_LEFT);await settle(g)
	print("AFTER_ROOT ",ed.visible," ",a.get("skill_research",{})," ",g.ecology_view.interaction_notice)
	if a.get("skill_research",{}).is_empty() and ed.visible:
		mouse(ed,at,MOUSE_BUTTON_LEFT);await settle(g)
		print("AFTER_LOCAL ",ed.visible," ",a.get("skill_research",{}))
	if a.get("skill_research",{}).is_empty() and ed.visible:
		for i in range(20):
			if ed.gui_get_focus_owner()==button:break
			key(ed,KEY_TAB);await process_frame
		print("FOCUS ",ed.gui_get_focus_owner())
		key(ed,KEY_ENTER);await settle(g)
	print("RESEARCH_RESULT ",a.get("skill_research",{})," ",g.ecology_view.interaction_notice)
	if ed.visible:key(ed,KEY_ESCAPE);await process_frame
	write_journal(g,uid,"res://qa_reports/partner_natural_research_live_0942_dec13.json")
	quit(0 if a.get("skill_research",{}).get("recipe",{}).get("base","")=="CAPABILITY_CAST" else 1)
