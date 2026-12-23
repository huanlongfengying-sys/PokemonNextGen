extends "res://tools/qa_legacy_trade_gpu_dec11.gd"
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
func mouse(window:Window,at:Vector2,button:int)->void:
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=at;event.global_position=at;event.button_index=button;event.pressed=pressed
		window.push_input(event,true)
func key(window:Window,code:int)->void:
	for pressed in [true,false]:
		var event:=InputEventKey.new();event.keycode=code;event.pressed=pressed
		window.push_input(event,true)
func shot(name:String)->void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://qa_reports/"+name+".png")
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	if not w.trainers.has(T.PLAYER):T.register(w,T.PLAYER,10)
	var at:Vector2i=g.cell
	var uid:="";var member:=""
	for d in w.DIRS:
		var p:Vector2i=at+d*2
		if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
		uid=w.spawn("HUMAN",p,"MALE",false,[],true)
		if uid!="" and T.trade_owner(w,at,uid)!="":break
		uid=""
	ck(uid!="","native nearby resident")
	if uid=="":quit(1);return
	var other:String=w.HumanNPC.owner(w.animals[uid])
	for d in w.DIRS:
		var p:Vector2i=at+d
		if not w.walkable(p) or w.distance(p,w.pos(w.animals[uid].cell))>3:continue
		member=w.spawn("CATERPIE",p,"FEMALE",false,[],true)
		if member!="":break
	ck(member!="","native companion spawned")
	if member=="":quit(1);return
	var a:Dictionary=w.animals[member]
	T.bind(w,a,T.PLAYER,"POKEBALL",false)
	a.relationships[other]={"affinity":65,"trust":60,"contact_minutes":300,"last_contact":w.minute}
	a.relationships[T.PLAYER]={"affinity":75,"trust":70,"contact_minutes":300,"last_contact":w.minute}
	Partner.note(w,a,T.PLAYER,"joined","测试前已同行")
	var prior:=JSON.stringify([a.uid,a.iv,a.ev,a.birth_aptitude])
	var history:=Partner.count(a,T.PLAYER,"joined")
	g.player_party_refresh();g.ecology_view.sync_actors()
	for i in range(5):await process_frame
	var pick:Button=null
	for slot in g.player_party_row.get_children():
		if slot is VBoxContainer and slot.get_child(0).get_meta("party_uid","")==member:pick=slot.get_child(0);break
	ck(pick!=null,"party slot is visible")
	if pick==null:quit(1);return
	mouse(root,pick.get_global_rect().get_center(),MOUSE_BUTTON_RIGHT)
	await process_frame
	ck(g.ecology_view.formal_inspect_open and g.ecology_view.selected==member,"actual viewport right-click opens partner inspector")
	await shot("partner_inspect_live_dec12_v4")
	g.close_player_panels();await process_frame
	g.ecology_view.sync_actors();await process_frame
	var node:Node2D=g.ecology_view.actors[uid]
	var pos:Vector2=node.get_global_transform_with_canvas()*Vector2(0,-float(node.get_meta("physical_height",0.0))-8)
	var depth=g.native_orbit_depth
	if is_instance_valid(depth) and depth.active:
		var found:=false
		for r in depth.proxies.values()+depth.resident_draw_rows():
			var source:Node=r.source
			while source!=null and not source.has_meta("depth_target"):source=source.get_parent()
			if source==null or source.get_meta("depth_target",{}).get("actor","")!=uid or not r.has("vertices"):continue
			for i in range(0,r.vertices.size(),3):
				var a0:Vector3=depth.pick_vertex(r.vertices[i],r.projected,r)
				var b0:Vector3=depth.pick_vertex(r.vertices[i+1],r.projected,r)
				var c0:Vector3=depth.pick_vertex(r.vertices[i+2],r.projected,r)
				for u in [0.2,0.4,0.6]:
					for v in [0.2,0.4,0.6]:
						if u+v>=1:continue
						var q:Vector3=a0+(b0-a0)*float(u)+(c0-a0)*float(v)
						var screen:Vector2=depth.transform_to_screen*Vector2(q.x,q.y)
						if depth.pick(screen).get("actor","")==uid:pos=screen;found=true;break
					if found:break
				if found:break
			if found:break
	print("HANDOVER_PROBE ",JSON.stringify({"point":[pos.x,pos.y],"selected":g.ecology_view.selected,"picked":g.trainer_pick(pos,false),"member":g.trainer_battle_member(),"expected":member,"offer":T.handover_offer(w,g.cell,member,uid),"ready":g.trainer_input_ready(),"actor_visible":node.is_visible_in_tree(),"inspect":g.ecology_view.formal_inspect_open,"receiver":uid}))
	mouse(root,pos,MOUSE_BUTTON_RIGHT);await process_frame
	var row:=-1
	for i in range(g.trainer_menu_rows.size()):
		if g.trainer_menu_rows[i].kind=="handover":row=i;break
	ck(row>=0 and is_instance_valid(g.trainer_menu) and g.trainer_menu.visible,"actual world click offers consent-based handover")
	print("HANDOVER_ROWS ",g.trainer_menu_rows)
	if row<0:quit(1);return
	await shot("partner_handover_menu_dec12_v4")
	var menu:PopupMenu=g.trainer_menu
	var index:=menu.get_item_index(row)
	if index<0:
		for c in menu.get_children():
			if c is PopupMenu and c.get_item_index(row)>=0:
				for i in range(menu.item_count):
					if menu.get_item_submenu(i)==str(c.name):
						menu.set_focused_item(i);key(menu,KEY_RIGHT);await process_frame;break
				menu=c;index=c.get_item_index(row);break
	ck(index>=0,"handover menu item accessible")
	if index<0:quit(1);return
	var local:=Vector2(float(menu.size.x)*0.5,17.0+25.0*index)
	print("MENU_CLICK ",menu.position," ",menu.size," index=",index," local=",local," embedded=",root.gui_embed_subwindows)
	mouse(root,Vector2(menu.position)+local,MOUSE_BUTTON_LEFT)
	await process_frame
	if menu.visible:
		mouse(menu,local,MOUSE_BUTTON_LEFT);await process_frame
	var dialog:ConfirmationDialog=null
	for c in g.get_children():
		if c is ConfirmationDialog and c.visible:dialog=c;break
	ck(dialog!=null,"keyboard menu selection opens confirmation")
	if dialog==null:quit(1);return
	await shot("partner_handover_confirm_dec12_v4")
	var button:=dialog.get_ok_button()
	var confirm_local:=button.get_global_rect().get_center()
	mouse(root,Vector2(dialog.position)+confirm_local,MOUSE_BUTTON_LEFT)
	await process_frame
	if is_instance_valid(dialog) and dialog.visible:
		mouse(dialog,confirm_local,MOUSE_BUTTON_LEFT)
	await process_frame
	ck(a.trainer_id==other and a.uid not in T.team(w,T.PLAYER) and a.uid in T.team(w,other),"actual confirmation transfers same partner")
	ck(JSON.stringify([a.uid,a.iv,a.ev,a.birth_aptitude])==prior and Partner.count(a,T.PLAYER,"joined")==history and Partner.count(a,other,"joined")==1,"identity and independent experience retained")
	print("PARTNER_HANDOVER_GPU ",JSON.stringify({"checks":count,"failures":fails,"display":DisplayServer.get_name()}))
	g.queue_free();await process_frame;quit(0 if fails.is_empty() else 1)
