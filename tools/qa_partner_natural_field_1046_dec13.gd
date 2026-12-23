extends "res://tools/qa_partner_natural_battle_1039_dec13.gd"
const FIELD_IN="res://qa_reports/partner_natural_battle_1039_dec13.json"
const FIELD_OUT="res://qa_reports/partner_natural_field_1046_dec13.json"
func actor_screen(g,uid:String)->Vector2:
	var pt:=super.actor_screen(g,uid)
	if pt.x>=0:return pt
	var node:Node2D=g.ecology_view.actors.get(uid)
	if not is_instance_valid(node):return Vector2(-1,-1)
	var center:Vector2=node.get_global_transform_with_canvas()*Vector2(0,-float(node.get_meta("physical_height",0))-8)
	for off in [Vector2.ZERO,Vector2(0,-8),Vector2(0,8),Vector2(8,0),Vector2(-8,0)]:
		var q:Vector2=center+off
		if root.get_visible_rect().has_point(q) and g.trainer_pick(q,false)==uid:return q
	return Vector2(-1,-1)
func harvest(g)->bool:
	if not await open_field(g):return false
	var rows:Array=g.fieldwork.rows
	print("FIELD_LEADS ",g.cell," ",rows.map(func(r):return [r.kind,r.id,r.distance]))
	var i:int=g.trainer_menu_rows.find_custom(func(row):return row.kind=="field" and str(row.value).is_valid_int() and int(row.value)<rows.size() and rows[int(row.value)].kind=="fruit")
	if i<0:g.trainer_menu.hide();return false
	await select_menu(g,i);await settle(g,0.5)
	if await open_field(g):
		rows=g.fieldwork.rows
		i=g.trainer_menu_rows.find_custom(func(row):return row.kind=="field" and str(row.value).is_valid_int() and int(row.value)<rows.size() and rows[int(row.value)].kind=="fruit" and rows[int(row.value)].distance<=1)
		if i>=0:await select_menu(g,i);await settle(g,0.5)
		if g.trainer_menu.visible:g.trainer_menu.hide()
	var bag=T.bag(g.ecology,T.PLAYER)
	return bag.counts.keys().any(func(id):return g.ecology.Entities.Berries.wild_food(id) and bag.quantity(id)>0)
func feed(g,uid:String)->bool:
	key(root,KEY_TAB);await settle(g)
	if not g.player_bag_open():return false
	var view=g.player_bag_view
	await click(g,view.tabs[4])
	if view.list.item_count>0:
		await click(g,view.action)
		var menu:PopupMenu=view.item_targets
		for j in range(menu.item_count):
			var row:Dictionary=menu.get_item_metadata(j)
			if row.uid!=uid or row.mode!="feed" or not menu.visible:continue
			var rect:Rect2=menu.get_item_rect(j) if menu.has_method("get_item_rect") else Rect2(0,6+j*29,menu.size.x,29)
			mouse(menu,rect.get_center(),MOUSE_BUTTON_LEFT);await settle(g)
			if menu.visible:mouse(root,Vector2(menu.position)+rect.get_center(),MOUSE_BUTTON_LEFT);await settle(g)
			break
	key(root,KEY_TAB);await settle(g)
	return true
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(FIELD_IN));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var w=g.ecology;var a:Dictionary=w.animals[uid];var old_dist:int=w.distance(g.cell,w.pos(a.cell));var old_company:=Partner.count(a,T.PLAYER,"company")
	var slot:=party_slot(g,uid)
	if slot==null:quit(5);return
	await click(g,slot.get_child(0))
	# Rest and wait for the original follower, not a teleported companion.
	await click(g,g.hud_more_button)
	if is_instance_valid(g.hud_more) and g.hud_more.visible:
		var i:int=g.hud_more.get_item_index(1)
		if i>=0:
			var menu:PopupMenu=g.hud_more;var rect:Rect2=menu.get_item_rect(i) if menu.has_method("get_item_rect") else Rect2(0,6+i*29,menu.size.x,29)
			mouse(menu,rect.get_center(),MOUSE_BUTTON_LEFT);await settle(g)
			if menu.visible:mouse(root,Vector2(menu.position)+rect.get_center(),MOUSE_BUTTON_LEFT);await settle(g)
	key(root,KEY_3)
	var until:=Time.get_ticks_msec()+22000
	while Time.get_ticks_msec()<until and a.alive and (w.distance(g.cell,w.pos(a.cell))>3 or g.player_survival.energy<55):await process_frame
	key(root,KEY_1);await settle(g)
	print("FOLLOW_REST ",JSON.stringify({"before_distance":old_dist,"distance":w.distance(g.cell,w.pos(a.cell)),"player":g.cell,"actor":a.cell,"minute":w.minute,"energy":g.player_survival.energy,"mode":a.trainer_mode,"hunger":a.hunger}))
	if a.alive and a.hp>0:
		key(root,KEY_J);await settle(g)
		var origin:Vector2i=g.cell
		for off in [Vector2i.ZERO,Vector2i(-5,0),Vector2i(-10,0),Vector2i(-10,7),Vector2i(-3,7)]:
			if not a.alive or a.hp<=0:break
			if off!=Vector2i.ZERO:
				if not is_instance_valid(g.trainer_menu):
					if await open_field(g):g.trainer_menu.hide();await process_frame
				await walk(g,origin+off);await settle(g)
			if await harvest(g):await feed(g,uid);break
		var base_serial:int=w.totals.battle_serial
		var started:=await try_challenge(g,uid)
		var result:Dictionary={}
		if started:
			var end:=Time.get_ticks_msec()+16000
			while Time.get_ticks_msec()<end and a.alive and a.hp>0:
				await process_frame
				for e in w.recent_events("battle_action"):
					if e.uid==uid and int(e.data.serial)>base_serial and w.Realtime.Program.same_recipe(e.data.get("program",{}),a.skill_research.recipe) and e.data.damage>0:result=e.data;break
				if not result.is_empty() or w.duel_of(uid)=="" or w.Vitals.percent(a)<20:break
		print("FIELD_BATTLE ",JSON.stringify({"started":started,"receipt":result}))
	print("FIELD_RESULT ",JSON.stringify({"uid":uid,"alive":a.alive,"minute":w.minute,"hp":a.hp,"energy":a.energy,"hunger":a.hunger,"distance":w.distance(g.cell,w.pos(a.cell)),"company_before":old_company,"company":Partner.count(a,T.PLAYER,"company"),"food":Partner.count(a,T.PLAYER,"food"),"skill_research":a.skill_research}))
	await shot("natural_field_1046")
	write_journal(g,uid,FIELD_OUT)
	quit(0 if a.alive else 1)
