extends "res://tools/qa_partner_natural_resume_0844_dec13.gd"
const SAVED="res://qa_reports/partner_natural_continued_0913_dec13.json"
const NEXT="res://qa_reports/partner_natural_navigation_0916_dec13.json"

func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(SAVED))
	if not doc is Dictionary:quit(3);return
	var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame
	if not g.apply_snapshot(doc.state):quit(4);return
	var w=g.ecology;var original:Vector2i=g.cell
	await open_field(g)
	if is_instance_valid(g.trainer_menu):g.trainer_menu.hide();await process_frame
	await slow_down(g)
	for p in [Vector2i(66,10),Vector2i(60,10),Vector2i(54,9),Vector2i(51,10),Vector2i(48,8),Vector2i(48,5),Vector2i(52,5)]:
		if w.distance(g.cell,p)<=2:continue
		var until:=Time.get_ticks_msec()+4000
		while g.simulation_owner.active() and Time.get_ticks_msec()<until:await process_frame
		var before:Vector2i=g.cell
		var moved:bool=await walk(g,p)
		print("NAV_WITNESS ",JSON.stringify({"moved":moved,"from":str(before),"to":str(g.cell),"goal":str(g.player_nav_goal),"busy":g.busy,"input":g.input_enabled,"panel":g.primary_panel_open(),"biology":w.biology_pending(),"notice":g.ecology_view.interaction_notice,"direct":w.get_meta("direct_control_uid",""),"menu":g.trainer_menu_rows}))
		if not moved:
			# A real keyboard movement event distinguishes click picking from
			# an unavailable native motor. No direct position mutation.
			var route:Array[Vector2i]=g.player_nav_route(p)
			if not route.is_empty():
				var d:=Vector2(route[0]-g.cell)
				var k:=KEY_RIGHT if d.x>0 else KEY_LEFT if d.x<0 else KEY_DOWN if d.y>0 else KEY_UP
				var e:=InputEventKey.new();e.physical_keycode=k;e.pressed=true;Input.parse_input_event(e)
				await create_timer(0.6).timeout
				e=InputEventKey.new();e.physical_keycode=k;e.pressed=false;Input.parse_input_event(e)
				await create_timer(0.8).timeout
				print("NAV_KEY ",before," -> ",g.cell," ",g.ecology_view.interaction_notice)
		var a:Dictionary=w.animals[uid]
		if T.physical_contact(w,g.cell,a,6):
			var slot:=party_slot(g,uid)
			if slot!=null:
				mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_LEFT);await process_frame
				if not w.Defense.active(a):key(root,KEY_J);await process_frame;await wait_walk(g,Time.get_ticks_msec()+12000)
				witness(g,uid,"reunion")
				if not T.contained(a):key(root,KEY_V);await process_frame;await wait_walk(g,Time.get_ticks_msec()+10000)
				print("NAV_RECALL ",T.contained(a))
				if T.contained(a):break
	await shot("natural_navigation_0916")
	write_journal(g,uid,NEXT)
	var saved:Variant=JSON.parse_string(FileAccess.get_file_as_string(NEXT))
	var reopened:bool=saved is Dictionary and g.apply_snapshot(saved.state)
	print("NAV_RESULT ",JSON.stringify({"reopened":reopened,"moved":g.cell!=original,"company":Partner.count(g.ecology.animals[uid],T.PLAYER,"company"),"travel":Partner.count(g.ecology.animals[uid],T.PLAYER,"travel")}))
	quit(0 if reopened and g.cell!=original else 1)
