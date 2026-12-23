extends "res://tools/qa_partner_natural_materials_0944_dec13.gd"
const DEFAULT_INPUT="res://qa_reports/partner_natural_training_1016_dec13.json"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var source:=qa_resume_option("--input",DEFAULT_INPUT);var output:=qa_resume_option("--output")
	if not FileAccess.file_exists(source) or (not output.is_empty() and not qa_resume_output(output)):quit(3);return
	var doc:Variant=JSON.parse_string(FileAccess.get_file_as_string(source))
	if not doc is Dictionary or not doc.has("uid") or not doc.has("state"):quit(3);return
	var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	var loaded:bool=g.apply_snapshot(doc.state)
	print("TRAIN_RESTORE ",loaded)
	if not loaded:quit(4);return
	await settle(g,0.8)
	var w=g.ecology;var id:=qa_resume_option("--structure","structure:41_136")
	if not w.animals.has(uid) or not w.resources.has(id):quit(4);return
	var a:Dictionary=w.animals[uid]
	print("TRAIN_HUD ",g.trainer_input_ready()," panel=",g.player_party_panel.visible," busy=",g.busy," mode=",g.orbit_continuous," depth=",g.native_orbit_depth.active," cell=",g.cell," world=",w.get_instance_id()," research=",a.skill_research)
	var slot:=party_slot(g,uid)
	if slot==null:print("TRAIN_NO_SLOT");quit(5);return
	await click(g,slot.get_child(0))
	print("TRAIN_SELECT ",g.ecology_view.selected," cursor=",g.trainer_cursor)
	if T.contained(a):key(root,KEY_V);await settle(g,1.0)
	print("TRAIN_RELEASE ",T.contained(a)," ",a.cell," ",g.ecology_view.interaction_notice)
	if T.contained(a):quit(6);return
	print("TRAIN_RECIPE ",w.Realtime.Program.target_recipe(a.skill_research.recipe)," ",w.Realtime.Program.knows(w,a,a.skill_research.recipe))
	if "--approach" in OS.get_cmdline_user_args():
		if await open_field(g):g.trainer_menu.hide();await process_frame
		for j in range(4):
			if g.cell==Vector2i(42,136):break
			var route:Array=g.player_nav_route(Vector2i(42,136))
			if route.is_empty():break
			if not await walk(g,Vector2i(42,136)):
				var d:Vector2i=route[0]-g.cell
				var action:String={Vector2i.LEFT:"ui_left",Vector2i.RIGHT:"ui_right",Vector2i.UP:"ui_up",Vector2i.DOWN:"ui_down"}.get(d,"")
				if action=="":break
				Input.action_press(action);await create_timer(0.18).timeout;Input.action_release(action);await settle(g)
		print("TRAIN_SIDE ",g.cell," partner=",a.cell)
	var r:Dictionary=w.resources[id]
	var p:Vector2i=w.pos(r.cell)
	var points:Array=[]
	var picked:=screen_for(g,id)
	if picked.x>=0:points.append(picked)
	var sprite:Sprite2D=g.ecology_view.plants.get(id)
	if is_instance_valid(sprite):
		print("TRAIN_SPRITE ",sprite.visible," ",sprite.get_rect()," ",sprite.get_global_transform_with_canvas()," ",sprite.get_parent().global_position)
		var rect:=sprite.get_rect()
		for y in [0.3,0.5,0.7]:
			for x in [0.3,0.5,0.7]:
				var q:=rect.position+rect.size*Vector2(x,y)
				if sprite.is_pixel_opaque(q):points.append(sprite.get_global_transform_with_canvas()*q)
	for y in [0,8,16,24]:
		for x in [0,8,16,24]:
			var q:Vector2=Vector2(p*32)+Vector2(x,y)
			if g.orbit_continuous:q=g.OrbitProjection.project_cell(w,p,Vector2(x,y))
			points.append(g.actor_layer.get_global_transform_with_canvas()*q)
	var action:="resource_build_team_practice_skill:"+uid
	var done:=false
	for at in points:
		if not root.get_visible_rect().has_point(at):continue
		if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
		mouse(root,at,MOUSE_BUTTON_RIGHT);await process_frame;await create_timer(0.12).timeout
		if not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible:continue
		var index:int=g.trainer_menu_rows.find_custom(func(row):return row.value==action)
		print("TRAIN_PICK ",at," ",g.trainer_menu_target," action=",index," menu=",g.trainer_menu_rows.map(func(row):return row.value))
		if g.trainer_menu_target!=id or index<0:continue
		var before:int=a.skill_research.hits
		await select_menu(g,index);await settle(g,2.0)
		var until:=Time.get_ticks_msec()+18000
		while Time.get_ticks_msec()<until and (not g.player_intent.is_empty() or w.Realtime.Program.target_cast_active(w,uid)):await process_frame
		print("TRAIN_CLICK_RESULT ",a.skill_research.hits," energy=",a.energy," notice=",g.ecology_view.interaction_notice," player=",g.cell," actor=",a.cell)
		if a.skill_research.hits>before:done=true;break
		break
	if done and not output.is_empty():write_journal(g,uid,output)
	quit(0 if done else 1)
