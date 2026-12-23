extends "res://tools/qa_partner_natural_care_0924_dec13.gd"
const NEXT="res://qa_reports/partner_natural_travel_0929_dec13.json"
func popup_pick(menu:PopupMenu,i:int)->void:
	if i<0 or not menu.visible:return
	var rect:Rect2=menu.get_item_rect(i) if menu.has_method("get_item_rect") else Rect2(0,6+i*29,menu.size.x,29)
	mouse(menu,rect.get_center(),MOUSE_BUTTON_LEFT);await process_frame
	if menu.visible:mouse(root,Vector2(menu.position)+rect.get_center(),MOUSE_BUTTON_LEFT);await process_frame
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OUT));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var same:bool=identity(g.ecology.animals[uid])==identity(doc.state.ecology.animals[uid])
	print("TRAVEL_REOPEN ",same," ",g.ecology.animals[uid].relationships)
	var slot:=party_slot(g,uid)
	if slot!=null:await click(g,slot.get_child(0))
	await click(g,g.hud_more_button)
	if is_instance_valid(g.hud_more):await popup_pick(g.hud_more,g.hud_more.get_item_index(5));await settle(g)
	var ed=g.ecology_view.skill_editor
	if is_instance_valid(ed) and ed.visible:
		print("RESEARCH_DRAFT ",ed.draft()," choices=",ed.quick_choices().size())
		var i:int=-1
		for j in range(ed.quick_base.item_count):
			if ed.quick_base.get_item_metadata(j)=="CAPABILITY_CAST":i=j;break
		if i>=0:
			mouse(ed,ed.quick_base.get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
			await popup_pick(ed.quick_base.get_popup(),i);await process_frame
		print("RESEARCH_SELECTED ",ed.draft()," allowed=",not ed.get_ok_button().disabled)
		if not ed.get_ok_button().disabled:
			mouse(ed,ed.get_ok_button().get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await settle(g)
		if ed.visible: key(ed,KEY_ESCAPE);await process_frame
	print("RESEARCH_RECORDS ",g.ecology.Realtime.Program.records(g.ecology.animals[uid]))
	if await open_field(g):g.trainer_menu.hide();await process_frame
	var region:String=g.region_active
	for i in range(12):
		if g.region_active!=region:break
		var dest:=Vector2i(g.cell.x,0)
		if g.cell.y<=1:break
		if not await walk(g,dest):
			Input.action_press("ui_up");await create_timer(0.5).timeout;Input.action_release("ui_up");await settle(g)
		print("EDGE_APPROACH ",g.cell)
	if g.region_active==region:
		Input.action_press("ui_up");await create_timer(1.2).timeout;Input.action_release("ui_up")
	var stop:=Time.get_ticks_msec()+45000
	while g.region_active==region and not g.region_pending.is_empty() and Time.get_ticks_msec()<stop:await process_frame
	var a:Dictionary=g.ecology.animals.get(uid,{})
	print("TRAVEL_RESULT ",JSON.stringify({"from":region,"to":g.region_active,"cell":str(g.cell),"exists":not a.is_empty(),"alive":a.get("alive",false),"travel":Partner.count(a,T.PLAYER,"travel") if not a.is_empty() else -1,"minute":g.ecology.minute,"identity":identity(a)==identity(doc.state.ecology.animals[uid])}))
	if not a.is_empty():write_journal(g,uid,NEXT)
	await shot("natural_travel_0929")
	quit(0 if g.region_active!=region and not a.is_empty() and Partner.count(a,T.PLAYER,"travel")>0 else 1)
