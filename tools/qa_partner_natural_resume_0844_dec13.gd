extends "res://tools/qa_partner_natural_journal_0840_dec13.gd"

func identity(a:Dictionary)->String:
	var fields:Dictionary={}
	for k in ["uid","species_id","personal_id","iv","ev","birth_aptitude","ability","nature","size_value","moves","original_trainer","trainer_id"]:fields[k]=a.get(k)
	return JSON.stringify(fields)

func witness(g,uid:String,stage:String)->void:
	var a:Dictionary=g.ecology.animals[uid]
	print("NATURAL_RESUME ",JSON.stringify({"stage":stage,"minute":g.ecology.minute,"player":str(g.cell),"partner":a.cell,"mode":a.trainer_mode,"joined":Partner.count(a,T.PLAYER,"joined"),"company":Partner.count(a,T.PLAYER,"company"),"travel":Partner.count(a,T.PLAYER,"travel"),"trust":a.relationships.get(T.PLAYER,{}),"moves":a.moves,"hp":a.hp,"energy":a.energy}))

func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(RELEASED_JOURNAL))
	if not doc is Dictionary:quit(3);return
	var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame
	var ok:bool=g.apply_snapshot(doc.state)
	print("NATURAL_REOPEN ",ok)
	if not ok or not g.ecology.animals.has(uid):quit(4);return
	var same:bool=identity(g.ecology.animals[uid])==identity(doc.state.ecology.animals[uid])
	print("NATURAL_IDENTITY_RETAINED ",same)
	if not same:quit(5);return
	g.player_party_refresh();await process_frame
	var slot:=party_slot(g,uid)
	if slot==null:quit(6);return
	mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
	await create_timer(0.5).timeout
	print("NATURAL_SELECTION ",g.ecology_view.selected," ready=",g.trainer_input_ready()," panel=",g.primary_panel_open())
	for i in range(3):
		if g.ecology.animals[uid].trainer_mode=="follow":break
		key(root,KEY_M);await process_frame
		await create_timer(0.6).timeout
		await wait_walk(g,Time.get_ticks_msec()+6000)
		print("NATURAL_MODE_KEY ",g.ecology.animals[uid].trainer_mode," ",g.ecology_view.interaction_notice)
	witness(g,uid,"follow_selected")
	key(root,KEY_J);await process_frame
	await wait_walk(g,Time.get_ticks_msec()+12000)
	witness(g,uid,"greet")
	await shot("natural_resume_greet_0844")
	if not is_instance_valid(g.trainer_menu):await open_field(g)
	if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
	for p in [Vector2i(60,10),Vector2i(66,10),Vector2i(72,10)]:
		await walk(g,p)
		await create_timer(2.0).timeout
		witness(g,uid,"walk")
	await shot("natural_resume_travel_0844")
	write_journal(g,uid,"res://qa_reports/partner_natural_resume_retry_0846_dec13.json")
	print("NATURAL_RESUME_DONE ",JSON.stringify({"identity":same,"follow":g.ecology.animals[uid].trainer_mode=="follow","company":Partner.count(g.ecology.animals[uid],T.PLAYER,"company"),"travel":Partner.count(g.ecology.animals[uid],T.PLAYER,"travel")}))
	quit(0)
