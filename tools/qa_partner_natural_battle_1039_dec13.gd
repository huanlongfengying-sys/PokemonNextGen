extends "res://tools/qa_partner_natural_mastery_1028_dec13.gd"
const BATTLE_IN="res://qa_reports/partner_natural_battle_1034_dec13.json"
const BATTLE_OUT="res://qa_reports/partner_natural_battle_1039_dec13.json"
func actor_screen(g,uid:String)->Vector2:
	var depth=g.native_orbit_depth
	if not is_instance_valid(depth) or not depth.active:return Vector2(-1,-1)
	for row in depth.proxies.values()+depth.resident_draw_rows():
		if not row.has("vertices") or not is_instance_valid(row.source):continue
		var node:Node=row.source;var owner:Dictionary={}
		while node!=null and node!=depth.view:
			if node.has_meta("depth_target"):owner=node.get_meta("depth_target");break
			node=node.get_parent()
		if owner.get("actor","")!=uid:continue
		for j in range(0,row.vertices.size(),3):
			var v:Vector3=(depth.pick_vertex(row.vertices[j],row.projected,row)+depth.pick_vertex(row.vertices[j+1],row.projected,row)+depth.pick_vertex(row.vertices[j+2],row.projected,row))/3.0
			var test:Vector2=depth.transform_to_screen*Vector2(v.x,v.y)
			if root.get_visible_rect().has_point(test) and depth.pick(test).get("actor","")==uid:return test
	return Vector2(-1,-1)
func try_challenge(g,uid:String)->bool:
	var w=g.ecology;var a:Dictionary=w.animals[uid]
	var candidates:Array=[]
	for other in g.ecology_view.actors:
		var b:Dictionary=w.animals.get(other,{})
		if b.is_empty() or other==uid or not b.alive or b.hp<=0 or b.is_egg or b.species_id=="HUMAN" or b.custody!="wild" or not w.visible_body(b) or w.duel_of(other)!="" or w.distance(g.cell,w.pos(b.cell))>7 or not w.Defense.detectable(w,g.cell,b):continue
		if not w.Realtime.Command.hear(w,T.PLAYER,g.cell,a):continue
		if w.Profiles.hunts(b) and int(b.level)>int(a.level):continue
		var at:=actor_screen(g,other)
		if at.x<0:continue
		candidates.append({"uid":other,"screen":at,"distance":w.distance(g.cell,w.pos(b.cell))})
	candidates.sort_custom(func(x,y):return x.distance<y.distance)
	for c in candidates:
		if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
		mouse(root,c.screen,MOUSE_BUTTON_RIGHT);await process_frame;await create_timer(0.18).timeout
		if not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible:continue
		var index:int=g.trainer_menu_rows.find_custom(func(r):return r.kind=="world" and r.value=="start")
		if g.trainer_menu_target!=c.uid or index<0:continue
		print("NATURAL_CHALLENGE_MENU ",c.uid," ",w.animals[c.uid].species_id," level=",w.animals[c.uid].level," ",g.trainer_menu_rows.map(func(r):return r.value))
		await select_menu(g,index);await settle(g,0.7)
		if w.duel_of(uid)!="":return true
		print("NATURAL_CHALLENGE_DECLINED ",g.ecology_view.interaction_notice)
	return false
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(BATTLE_IN));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	var loaded:bool=g.apply_snapshot(doc.state);print("NATURAL_BATTLE_RESTORE ",loaded)
	if not loaded:quit(4);return
	var w=g.ecology;var a:Dictionary=w.animals[uid];await settle(g,0.7)
	var slot:=party_slot(g,uid)
	if slot==null:quit(5);return
	await click(g,slot.get_child(0))
	if T.contained(a):key(root,KEY_V);await settle(g)
	for i in range(3):
		if a.trainer_mode=="stay":break
		key(root,KEY_M);await settle(g)
	var until_rest:=Time.get_ticks_msec()+40000
	key(root,KEY_3)
	while Time.get_ticks_msec()<until_rest and a.alive and a.hp>0 and (a.energy<74 or not w.Climate.active(w,a)):
		await process_frame
	key(root,KEY_1);await settle(g)
	print("NATURAL_REST ",w.minute," energy=",a.energy," activity=",a.activity," hunger=",a.hunger," thirst=",a.thirst)
	for i in range(3):
		if a.trainer_mode=="follow":break
		key(root,KEY_M);await settle(g)
	var base_serial:int=w.totals.battle_serial
	var started:=false
	# Explore a visible local transect; no hidden individual coordinates are
	# consulted to route the player. Only rendered, detectable actors qualify.
	var origin:Vector2i=g.cell
	for offset in [Vector2i.ZERO,Vector2i(0,-9),Vector2i(-5,-18),Vector2i(-8,-27),Vector2i(-8,-36),Vector2i(0,-44),Vector2i(9,-44),Vector2i(18,-44),Vector2i(18,-53)]:
		if not a.alive or a.hp<=0:break
		if offset!=Vector2i.ZERO:
			if not is_instance_valid(g.trainer_menu):
				if await open_field(g):g.trainer_menu.hide();await process_frame
			await walk(g,origin+offset);await settle(g)
		if await try_challenge(g,uid):started=true;break
		if w.duel_of(uid)!="":started=true;break
	var result:Dictionary={}
	if started:
		var until:=Time.get_ticks_msec()+20000
		var ordered:=false
		while Time.get_ticks_msec()<until and a.alive and a.hp>0:
			await process_frame
			for e in w.recent_events("battle_action"):
				if e.uid==uid and int(e.data.serial)>base_serial and w.Realtime.Program.same_recipe(e.data.get("program",{}),a.skill_research.recipe) and e.data.get("damage",0)>0:
					result=e.data;break
			if not result.is_empty() or w.duel_of(uid)=="":break
			if not ordered and is_instance_valid(g.trainer_panel) and g.trainer_panel.visible:
				var key_id:String="recipe:"+w.Realtime.Program.recipe_key(a.skill_research.recipe)
				for group in g.trainer_panel_buttons.get_children():
					for btn in group.get_children():
						if btn is Button and btn.get_meta("move_id","")==key_id and not btn.disabled:
							await click(g,btn);ordered=true;break
					if ordered:break
			if w.Vitals.percent(a)<20.0:break
		print("NATURAL_BATTLE_CONTACT ",JSON.stringify(result))
	print("NATURAL_BATTLE_RESULT ",JSON.stringify({"started":started,"hit":not result.is_empty(),"uid":uid,"alive":a.alive,"hp":a.hp,"energy":a.energy,"minute":w.minute,"research":a.skill_research,"level":a.level,"relation":a.relationships.get(T.PLAYER,{})}))
	await shot("natural_battle_1039")
	write_journal(g,uid,BATTLE_OUT)
	quit(0 if not result.is_empty() and a.alive else 1)
