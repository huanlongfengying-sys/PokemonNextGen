extends "res://tools/qa_partner_natural_research_0932_dec13.gd"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_edge_0930_dec13.json"));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	for pressed in [true,false]:
		var event:=InputEventKey.new();event.keycode=KEY_R;event.ctrl_pressed=true;event.pressed=pressed;root.push_input(event,true)
	await settle(g)
	var ed=g.ecology_view.skill_editor
	if not is_instance_valid(ed) or not ed.visible:print("EDITOR_NOT_OPEN ",g.ecology_view.interaction_notice);quit(5);return
	print("EDITOR_OPEN ",ed.actor.uid," ",ed.draft())
	var i:=-1
	for j in range(ed.quick_base.item_count):
		if ed.quick_base.get_item_metadata(j)=="CAPABILITY_CAST":i=j;break
	if i>=0 and ed.quick_base.get_selected_metadata()!="CAPABILITY_CAST":
		mouse(ed,ed.quick_base.get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
		var menu:PopupMenu=ed.quick_base.get_popup()
		print("CAST_MENU ",i," visible=",menu.visible," count=",menu.item_count," focus=",menu.get_focused_item())
		for j in range(menu.item_count+1):
			if menu.get_focused_item()==i:break
			key(menu,KEY_DOWN);await process_frame
		if menu.get_focused_item()==i:key(menu,KEY_ENTER);await process_frame
		if menu.visible:await choose_popup(menu,i)
	print("DRAFT ",ed.draft()," enabled=",not ed.get_ok_button().disabled)
	await shot("natural_research_submit_0936")
	if ed.draft().get("base")=="CAPABILITY_CAST" and not ed.get_ok_button().disabled:
		var at:Vector2=ed.get_ok_button().get_global_rect().get_center()
		print("RESEARCH_OK_POSITION ",at," window=",ed.position," embedded=",root.gui_embed_subwindows)
		mouse(root,Vector2(ed.position)+at,MOUSE_BUTTON_LEFT);await settle(g)
		if ed.visible:key(ed,KEY_ENTER);await settle(g)
	if ed.visible:key(ed,KEY_ESCAPE);await process_frame
	var a:Dictionary=g.ecology.animals[uid]
	print("RESEARCH_KEY_RESULT ",a.get("skill_research",{})," notice=",g.ecology_view.interaction_notice)
	write_journal(g,uid,"res://qa_reports/partner_natural_research_submit_0936_dec13.json")
	quit(0 if a.get("skill_research",{}).get("recipe",{}).get("base","")=="CAPABILITY_CAST" else 1)
