extends "res://tools/qa_partner_natural_care_0924_dec13.gd"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_travel_0929_dec13.json"));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var old:String=g.region_active
	for i in range(8):
		if g.region_active!=old:break
		Input.action_press("ui_up");await create_timer(0.8).timeout;Input.action_release("ui_up");await settle(g)
		print("EDGE ",g.cell," ",g.region_active," ",g.region_pending.keys()," ",g.ecology_view.interaction_notice)
		var stop:=Time.get_ticks_msec()+45000
		while not g.region_pending.is_empty() and Time.get_ticks_msec()<stop:await process_frame
	var a:Dictionary=g.ecology.animals.get(uid,{})
	print("EDGE_RESULT ",JSON.stringify({"from":old,"to":g.region_active,"cell":str(g.cell),"identity":identity(a)==identity(doc.state.ecology.animals[uid]),"travel":Partner.count(a,T.PLAYER,"travel") if not a.is_empty() else -1,"contained":T.contained(a) if not a.is_empty() else false,"minute":g.ecology.minute}))
	if not a.is_empty():write_journal(g,uid,"res://qa_reports/partner_natural_edge_0930_dec13.json")
	await shot("natural_edge_0930")
	quit(0 if g.region_active!=old and not a.is_empty() and Partner.count(a,T.PLAYER,"travel")>0 else 1)
