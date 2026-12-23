extends "res://tools/qa_partner_natural_resume_0844_dec13.gd"

const INPUT="res://qa_reports/partner_natural_resume_retry_0846_dec13.json"
const OUTPUT="res://qa_reports/partner_natural_continued_0913_dec13.json"

func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(INPUT))
	if not doc is Dictionary:quit(3);return
	var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame
	if not g.apply_snapshot(doc.state) or not g.ecology.animals.has(uid):quit(4);return
	var same:bool=identity(g.ecology.animals[uid])==identity(doc.state.ecology.animals[uid])
	print("CONTINUE_IDENTITY ",same)
	if not same:quit(5);return
	var w=g.ecology
	if not await open_field(g):print("FIELD_OPEN_FAILED")
	if is_instance_valid(g.trainer_menu):g.trainer_menu.hide();await process_frame
	await slow_down(g)
	# Return via the previously visited route, never path to a hidden UID.
	var stop:=Time.get_ticks_msec()+85000
	for p in [Vector2i(66,10),Vector2i(60,10),Vector2i(54,9),Vector2i(51,10),Vector2i(48,8),Vector2i(48,5),Vector2i(52,5),Vector2i(54,9)]:
		if Time.get_ticks_msec()>stop:break
		if w.distance(g.cell,p)>2:await walk(g,p)
		await create_timer(0.6).timeout
		var a:Dictionary=w.animals[uid]
		if not a.alive:break
		witness(g,uid,"search_previous_route")
		if not T.physical_contact(w,g.cell,a,6):continue
		var slot:=party_slot(g,uid)
		if slot==null:break
		mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
		if not w.Defense.active(a):
			key(root,KEY_J);await process_frame;await wait_walk(g,Time.get_ticks_msec()+12000)
			witness(g,uid,"greet")
		# Withdrawal is an actual owner command with native contact/risk gates.
		if T.physical_contact(w,g.cell,a,6) and not T.contained(a):
			key(root,KEY_V);await process_frame;await wait_walk(g,Time.get_ticks_msec()+10000)
			print("CONTINUE_RECALL ",T.contained(a)," ",g.ecology_view.interaction_notice)
			if T.contained(a):break
	if T.contained(w.animals[uid]):
		for p in [Vector2i(54,9),Vector2i(60,10),Vector2i(66,10),Vector2i(72,10)]:
			if w.distance(g.cell,p)>2:await walk(g,p)
		key(root,KEY_V);await process_frame;await wait_walk(g,Time.get_ticks_msec()+12000)
		witness(g,uid,"safe_release")
		if not T.contained(w.animals[uid]):
			key(root,KEY_J);await process_frame;await wait_walk(g,Time.get_ticks_msec()+12000)
			witness(g,uid,"safe_greet")
			await walk(g,Vector2i(75,12));await create_timer(3.0).timeout
			witness(g,uid,"shared_walk")
	await shot("natural_continue_0913")
	write_journal(g,uid,OUTPUT)
	var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(OUTPUT))
	var reopened:bool=saved is Dictionary and g.apply_snapshot(saved.state)
	print("CONTINUE_RESULT ",JSON.stringify({"reopened":reopened,"company":Partner.count(g.ecology.animals[uid],T.PLAYER,"company"),"travel":Partner.count(g.ecology.animals[uid],T.PLAYER,"travel"),"alive":g.ecology.animals[uid].alive,"minute":g.ecology.minute}))
	quit(0 if reopened else 6)
