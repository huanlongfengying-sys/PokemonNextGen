extends "res://tools/qa_partner_natural_craft_0947_dec13.gd"
const TARGET="res://qa_reports/partner_natural_target_0952_dec13.json"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_target_0949_dec13.json"));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var w=g.ecology;var a:Dictionary=w.animals[uid]
	await click(g,g.build_button)
	if not is_instance_valid(g.craft_view) or not g.craft_view.visible:print("BUILD_NOT_OPEN");quit(5);return
	if not await select_recipe_input(g,"build_training_target"):print("BUILD_NO_RECIPE");quit(6);return
	var button=g.craft_view.place_button;var parent:Node=button.get_parent()
	while parent!=null and not parent is ScrollContainer:parent=parent.get_parent()
	if parent is ScrollContainer:parent.ensure_control_visible(button)
	await process_frame;await process_frame
	print("PLACE_BUTTON ",button.visible," ",button.disabled," ",button.get_global_rect()," window=",g.craft_view.position," stock=",quantity(g,"ECO_BUILD_TRAINING_TARGET"))
	await modal_click(g.craft_view,button);await settle(g)
	print("BUILD_MODE ",g.build_mode)
	var placed:=""
	for d in w.DIRS:
		if not placed.is_empty():break
		var p:Vector2i=g.cell+d
		if not g.Buildings.layer_allowed(w,p,"ECO_BUILD_TRAINING_TARGET"):continue
		for x in [16,8,24]:
			if not placed.is_empty():break
			for y in [16,8,24]:
				var local:Vector2=g.OrbitProjection.project_cell(w,p,Vector2(x,y));var at:Vector2=g.actor_layer.get_global_transform_with_canvas()*local
				if not root.get_visible_rect().has_point(at) or g.build_point(at)!=p:continue
				mouse(root,at,MOUSE_BUTTON_LEFT);await settle(g)
				var id:String=w.resource_at(p)
				if g.Buildings.type_of(w.resources.get(id,{}))=="ECO_BUILD_TRAINING_TARGET":placed=id;break
	print("PLACED ",placed," ",g.ecology_view.interaction_notice)
	if placed.is_empty():write_journal(g,uid,TARGET);quit(7);return
	var slot:=party_slot(g,uid)
	if slot!=null:await click(g,slot.get_child(1))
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
		var ok:=await resource_click(g,placed,"resource_build_team_practice_skill:"+uid)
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
