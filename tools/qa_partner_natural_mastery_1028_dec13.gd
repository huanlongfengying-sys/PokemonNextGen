extends "res://tools/qa_partner_natural_target_0956_dec13.gd"
const INPUT_JOURNAL="res://qa_reports/partner_natural_mastery_1025_dec13.json"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var source:=qa_resume_option("--input",INPUT_JOURNAL);var output:=qa_resume_option("--output")
	if not FileAccess.file_exists(source) or not qa_resume_output(output):quit(3);return
	var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(source))
	if not doc is Dictionary or not doc.has("uid") or not doc.has("state"):quit(3);return
	var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	var loaded:bool=g.apply_snapshot(doc.state);print("MASTERY_RESTORE ",loaded)
	if not loaded:quit(4);return
	var w=g.ecology;var a:Dictionary=w.animals[uid];var placed:="structure:41_136"
	await settle(g,0.6)
	var slot:=party_slot(g,uid)
	if slot==null:quit(5);return
	await click(g,slot.get_child(0))
	if T.contained(a):key(root,KEY_V);await settle(g)
	var initial_hits:int=a.skill_research.hits;var initial_ev:int=a.ev.SPECIAL_ATTACK
	var initial_reward:int=Partner.count(a,T.PLAYER,"training")
	var first_minute:int=w.minute;var initial_hp:int=w.resources[placed].building.hp
	for i in range(4):
		if not a.alive or a.hp<=0 or T.contained(a) or a.skill_research.hits>=3:break
		var before:int=a.skill_research.hits
		var ok:=await target_click(g,placed,"resource_build_team_practice_skill:"+uid)
		var until:=Time.get_ticks_msec()+15000
		while Time.get_ticks_msec()<until and (not g.player_intent.is_empty() or w.Realtime.Program.target_cast_active(w,uid)):await process_frame
		await settle(g,1.3)
		print("MASTERY_ATTEMPT ",i," click=",ok," hits=",before," -> ",a.skill_research.hits," energy=",a.energy," actor=",a.cell," notice=",g.ecology_view.interaction_notice)
		if not ok:break
	if a.skill_research.hits>=3:
		for pressed in [true,false]:
			var e:=InputEventKey.new();e.keycode=KEY_R;e.ctrl_pressed=true;e.pressed=pressed;root.push_input(e,true)
		await settle(g)
		var ed=g.ecology_view.skill_editor
		if is_instance_valid(ed) and ed.visible and ed.equip_button.visible:
			await modal_click(ed,ed.equip_button);await settle(g)
			if ed.visible:key(ed,KEY_ESCAPE);await settle(g)
	var same:bool=a.personal_id==doc.state.ecology.animals[uid].personal_id and a.iv==doc.state.ecology.animals[uid].iv
	var no_replay:bool=w.minute-first_minute<180 and int(a.ev.SPECIAL_ATTACK)==initial_ev and Partner.count(a,T.PLAYER,"training")==initial_reward
	print("MASTERY_RESULT ",JSON.stringify({"same":same,"from_hits":initial_hits,"hits":a.skill_research.hits,"equipped":a.skill_research.equipped,"ev":a.ev.SPECIAL_ATTACK,"reward":Partner.count(a,T.PLAYER,"training"),"anti_replay":no_replay,"target_before":initial_hp,"target_after":w.resources[placed].building.hp,"minute":w.minute,"energy":a.energy,"trust":a.relationships.get(T.PLAYER,{})}))
	var passed:bool=same and no_replay and a.skill_research.hits>=3 and a.skill_research.equipped
	if passed and not output.is_empty():write_journal(g,uid,output)
	quit(0 if passed else 1)

func target_click(g,id:String,action:String)->bool:
	var w=g.ecology;var p:Vector2i=w.pos(w.resources[id].cell)
	var points:Array=[screen_for(g,id)]
	for x in [16,8,24,0]:
		for y in [16,8,24,0]:points.append(g.actor_layer.get_global_transform_with_canvas()*g.OrbitProjection.project_cell(w,p,Vector2(x,y)))
	for at in points:
		if not root.get_visible_rect().has_point(at):continue
		if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
		mouse(root,at,MOUSE_BUTTON_RIGHT);await process_frame;await create_timer(0.15).timeout
		if not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible:continue
		var row:int=g.trainer_menu_rows.find_custom(func(r):return r.value==action)
		if g.trainer_menu_target==id and row>=0:await select_menu(g,row);await settle(g);return true
	return false
