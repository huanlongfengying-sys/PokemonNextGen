extends "res://tools/qa_partner_natural_care_0924_dec13.gd"
func choose_popup(menu:PopupMenu,index:int)->void:
	if index<0:return
	var rect:Rect2=menu.get_item_rect(index) if menu.has_method("get_item_rect") else Rect2(0,6+index*29,menu.size.x,29)
	var motion:=InputEventMouseMotion.new();motion.position=rect.get_center();motion.global_position=motion.position
	menu.push_input(motion,true);await process_frame
	key(menu,KEY_ENTER);await process_frame
	if menu.visible:mouse(menu,rect.get_center(),MOUSE_BUTTON_LEFT);await process_frame
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_edge_0930_dec13.json"));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	print("REOPEN_RESEARCH ",identity(g.ecology.animals[uid])==identity(doc.state.ecology.animals[uid])," travel=",Partner.count(g.ecology.animals[uid],T.PLAYER,"travel"))
	var slot:=party_slot(g,uid)
	if slot!=null:await click(g,slot.get_child(0))
	print("SELECTION ",g.ecology_view.selected," ",g.trainer_input_ready())
	await click(g,g.hud_more_button)
	if is_instance_valid(g.hud_more):
		print("MORE ",g.hud_more.visible," ",g.hud_more.item_count," research=",g.hud_more.get_item_index(5))
		await choose_popup(g.hud_more,g.hud_more.get_item_index(5));await settle(g)
	var ed=g.ecology_view.skill_editor
	if is_instance_valid(ed) and ed.visible:
		print("EDITOR ",ed.draft()," legal choices=",ed.quick_choices().size())
		var i:=-1
		for j in range(ed.quick_base.item_count):
			if ed.quick_base.get_item_metadata(j)=="CAPABILITY_CAST":i=j;break
		if i>=0:
			mouse(ed,ed.quick_base.get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
			await choose_popup(ed.quick_base.get_popup(),i);await process_frame
		print("DRAFT ",ed.draft()," button=",not ed.get_ok_button().disabled)
		await shot("natural_research_0932")
		if not ed.get_ok_button().disabled:
			mouse(ed,ed.get_ok_button().get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await settle(g)
		if ed.visible:key(ed,KEY_ESCAPE);await process_frame
	var a:Dictionary=g.ecology.animals[uid]
	print("RESEARCH_RESULT ",a.get("skill_research",{})," notice=",g.ecology_view.interaction_notice)
	write_journal(g,uid,"res://qa_reports/partner_natural_research_0932_dec13.json")
	quit(0 if a.get("skill_research",{}).get("recipe",{}).get("base","")=="CAPABILITY_CAST" else 1)
