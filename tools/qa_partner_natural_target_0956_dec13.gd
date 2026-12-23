extends "res://tools/qa_partner_natural_craft_0947_dec13.gd"
const TARGET="res://qa_reports/partner_natural_target_0956_dec13.json"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_target_0955_dec13.json"));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var w=g.ecology;var a:Dictionary=w.animals[uid];var placed:="structure:41_136"
	await settle(g,1.5)
	g.player_party_refresh();await process_frame;await process_frame
	print("HUD_READY ",g.trainer_input_ready()," ",g.player_party_panel.visible," ",g.primary_panel_open()," ",g.cell)
	var slot:=party_slot(g,uid)
	if slot!=null:await click(g,slot.get_child(0))
	if T.contained(a):key(root,KEY_V);await settle(g,1.0)
	print("DEPLOY_STATE ",T.contained(a)," ",g.ecology_view.interaction_notice," ",g.ecology_view.selected)
	await settle(g,0.7)
	print("TARGET_PARTNER ",T.contained(a)," ",a.cell," ",g.cell," mode=",a.trainer_mode)
	for i in range(3):
		if a.trainer_mode=="stay":break
		key(root,KEY_M);await settle(g)
	var target:Dictionary=w.resources[placed]
	var energy:float=a.energy;var initial_hp:int=target.building.hp
	for i in range(9):
		if not a.alive or a.hp<=0 or T.contained(a) or a.get("skill_research",{}).get("hits",0)>=3:break
		var hits:int=a.skill_research.hits
		var ok:=await target_click(g,placed,"resource_build_team_practice_skill:"+uid)
		await settle(g,1.5)
		print("TARGET_ATTEMPT ",i," click=",ok," hits=",hits," -> ",a.skill_research.hits," energy=",a.energy," pos=",a.cell," hp=",target.building.hp," notice=",g.ecology_view.interaction_notice)
		if not ok:break
		if a.skill_research.hits==hits and i>=2:break
	if a.skill_research.hits>=3:
		for pressed in [true,false]:
			var e:=InputEventKey.new();e.keycode=KEY_R;e.ctrl_pressed=true;e.pressed=pressed;root.push_input(e,true)
		await settle(g)
		var ed=g.ecology_view.skill_editor
		if is_instance_valid(ed) and ed.visible and ed.equip_button.visible:
			await modal_click(ed,ed.equip_button);await settle(g)
			key(root,KEY_ESCAPE);await settle(g)
	print("TARGET_RESULT ",JSON.stringify({"hits":a.skill_research.hits,"equipped":a.skill_research.equipped,"energy_before":energy,"energy_after":a.energy,"target_before":initial_hp,"target_after":target.building.hp,"ev":a.ev,"training":Partner.count(a,T.PLAYER,"training"),"minute":w.minute}))
	await shot("natural_target_0949")
	if a.alive and not T.contained(a):key(root,KEY_V);await settle(g)
	write_journal(g,uid,TARGET)
	quit(0 if a.skill_research.hits>=3 and a.skill_research.equipped else 1)

func target_click(g,id:String,action:String)->bool:
	var w=g.ecology;var p:Vector2i=w.pos(w.resources[id].cell)
	var picked:=screen_for(g,id)
	print("PICKED ",picked)
	for x in [16,8,24]:
		for y in [16,8,24]:
			var at:Vector2=g.actor_layer.get_global_transform_with_canvas()*g.OrbitProjection.project_cell(w,p,Vector2(x,y))
			if not root.get_visible_rect().has_point(at):continue
			if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
			mouse(root,at,MOUSE_BUTTON_RIGHT);await process_frame;await create_timer(0.2).timeout
			if not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible:continue
			print("TARGET_MENU ",g.trainer_menu_target," ",g.trainer_menu_rows)
			var row:int=g.trainer_menu_rows.find_custom(func(r):return r.value==action)
			if g.trainer_menu_target==id and row>=0:await select_menu(g,row);await settle(g);return true
	return false