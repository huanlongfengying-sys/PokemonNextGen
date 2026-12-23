extends "res://tools/qa_partner_ui_training_dec12.gd"
func mouse(window:Window,at:Vector2,button:int)->void:
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new();e.position=at;e.global_position=at;e.button_index=button;e.pressed=pressed
		window.push_input(e,true)
func key(window:Window,code:int)->void:
	for pressed in [true,false]:
		var e:=InputEventKey.new();e.keycode=code;e.pressed=pressed;window.push_input(e,true)
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_CORD","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CLOTH","ECO_FIBER","ECO_QUARTZ","ECO_WOOD"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	check(craft(g,"TRAINING_TARGET"),"paid craft")
	var p:=site(g)
	if p.x<0:check(false,"site");result();return
	var target:=install(g,"TRAINING_TARGET",p,p+Vector2i.DOWN)
	if target.is_empty():check(false,"target");result();return
	var first:String=w.spawn("RATTATA",p+Vector2i(3,2),"MALE",false,[],true)
	var uid:String=w.spawn("RATTATA",p+Vector2i(2,0),"FEMALE",false,[],true)
	if first=="" or uid=="":check(false,"actors");result();return
	var a:Dictionary=w.animals[first];var b:Dictionary=w.animals[uid]
	T.bind(w,a,T.PLAYER,"POKEBALL",false);T.bind(w,b,T.PLAYER,"POKEBALL",false)
	b.birth_aptitude.learning=50
	var unit=w.individual.unit(b);unit.learn_move("QUICKATTACK");b.merge(unit.state,true)
	var P=w.Realtime.Program;var skill:Dictionary=P.compile({"carrier":"part_contact","part":"mouth","mix":{"NORMAL":100}})
	check(P.configure(w,a,skill) and P.configure(w,b,skill),"legal recipes")
	var x:float=maxf(16.5,B.trunk(target).x+w.SpatialMotion.core_volume(b).x+0.5)
	var from:Vector3=w.Motor.point3(w,b);var to:=Vector3(p.x*32+x,p.y*32,0)
	check(w.SpatialMotion.permits(w,b,from,to),"physical training position")
	b.rt_position=w.Motor.pack(Vector2(to.x,to.y));b.cell=w.xy(Vector2i(roundi(to.x/32),roundi(to.y/32)))
	w.motion_grid.clear();w.motion_index_cache={}
	g.ecology_view.sync_actors();g.player_party_refresh();await process_frame
	var pick:Button=null
	for slot in g.player_party_row.get_children():
		if slot is VBoxContainer and slot.get_child(0).get_meta("party_uid","")==uid:pick=slot.get_child(0);break
	if pick==null:check(false,"party button");result();return
	mouse(root,pick.get_global_rect().get_center(),MOUSE_BUTTON_RIGHT);await process_frame
	check(g.ecology_view.selected==uid,"actual party right click")
	g.close_player_panels();await process_frame
	var screen:Vector2=g.actor_layer.get_global_transform_with_canvas()*Vector2(p*32+Vector2i(16,16))
	var depth=g.native_orbit_depth
	if is_instance_valid(depth) and depth.active:
		for i in range(5):await process_frame
		var found:=false
		for row in depth.proxies.values()+depth.resident_draw_rows():
			if not row.has("vertices") or not is_instance_valid(row.source):continue
			var node:Node=row.source;var owner:Dictionary={}
			while node!=null and node!=depth.view:
				if node.has_meta("depth_target"):owner=node.get_meta("depth_target");break
				node=node.get_parent()
			if owner.get("resource","")!=target.id:continue
			for j in range(0,row.vertices.size(),3):
				var v:Vector3=(depth.pick_vertex(row.vertices[j],row.projected,row)+depth.pick_vertex(row.vertices[j+1],row.projected,row)+depth.pick_vertex(row.vertices[j+2],row.projected,row))/3.0
				var test:Vector2=depth.transform_to_screen*Vector2(v.x,v.y)
				if depth.pick(test).get("resource","")==target.id:screen=test;found=true;break
			if found:break
		print("TARGET_SCREEN ",screen," visible=",found)
	var before:int=b.ev.ATTACK;var energy:float=b.energy
	mouse(root,screen,MOUSE_BUTTON_RIGHT);await process_frame
	var action:="resource_build_team_select_skill:"+uid+"|QUICKATTACK"
	var index:int=g.trainer_menu_rows.find_custom(func(row):return row.value==action)
	check(index>=0,"actual right click offers known move for selected partner")
	if index<0:print(g.trainer_menu_rows);result();return
	var menu:PopupMenu=g.trainer_menu;var idx:int=menu.get_item_index(index)
	# Submenu items may share auto-generated parent IDs: resolve real child first.
	for c in menu.get_children():
		if c is PopupMenu and c.get_item_index(index)>=0:
			for i in range(menu.item_count):
				if menu.get_item_submenu(i)==str(c.name):
					menu.set_focused_item(i);key(menu,KEY_RIGHT)
					await create_timer(0.6).timeout
			menu=c;idx=menu.get_item_index(index);break
	print("SELECT_MENU ",menu.name," ",idx," ",menu.visible," ",menu.get_item_text(idx) if idx>=0 else "missing")
	if idx<0:check(false,"submenu selection");result();return
	var local:=Vector2(float(menu.size.x)*0.5,(float(idx)+0.5)*float(menu.size.y)/float(menu.item_count))
	mouse(menu,local,MOUSE_BUTTON_LEFT);await process_frame
	if menu.visible:mouse(root,Vector2(menu.position)+local,MOUSE_BUTTON_LEFT);await process_frame
	for i in range(90):await process_frame
	var selected:bool=b.skill_research.recipe.base=="QUICKATTACK" and a.skill_research.recipe.base!="QUICKATTACK"
	print("SELECT_STATE ",b.skill_research.recipe," intent=",g.player_intent," menu_visible=",menu.visible)
	check(selected,"input selects legal native recipe only on chosen partner")
	if not selected:check(g.building_action(target,"team_select_skill:"+uid+"|QUICKATTACK"),"direct native building transaction diagnostic")
	check(clone(w)!=null,"selected recipe restores")
	g.player_party_refresh();await process_frame
	pick=null
	for slot in g.player_party_row.get_children():
		if slot is VBoxContainer and slot.get_child(0).get_meta("party_uid","")==uid:pick=slot.get_child(0);break
	if is_instance_valid(pick):mouse(root,pick.get_global_rect().get_center(),MOUSE_BUTTON_RIGHT);await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://qa_reports/partner_select_gpu_dec13.png")
	result()
