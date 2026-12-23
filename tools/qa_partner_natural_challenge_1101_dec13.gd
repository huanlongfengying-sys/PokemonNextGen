extends "res://tools/qa_partner_natural_field_1046_dec13.gd"
const IN_1101="res://qa_reports/partner_natural_field_1046_dec13.json"
const OUT_1101="res://qa_reports/partner_natural_challenge_1101_dec13.json"
func seek_visible(g,kind:String)->bool:
	if not await open_field(g):return false
	var rows:Array=g.fieldwork.rows
	var index:int=g.trainer_menu_rows.find_custom(func(r):return r.kind=="field" and str(r.value).is_valid_int() and int(r.value)<rows.size() and rows[int(r.value)].kind==kind)
	if index<0:g.trainer_menu.hide();return false
	var r:Dictionary=rows[int(g.trainer_menu_rows[index].value)].duplicate()
	var before:Vector2i=g.cell
	await select_menu(g,index);await settle(g,0.4)
	await wait_walk(g,Time.get_ticks_msec()+20000)
	print("VISIBLE_LEAD ",JSON.stringify({"kind":kind,"id":r.id,"before":str(before),"now":str(g.cell),"distance":g.ecology.distance(g.cell,r.p),"notice":g.ecology_view.interaction_notice}))
	return true
func try_visible(g,uid:String)->bool:
	var w=g.ecology;var a:Dictionary=w.animals[uid]
	var rows:Array=[]
	for other in g.ecology_view.actors:
		var b:Dictionary=w.animals.get(other,{})
		if b.is_empty() or other==uid or not b.alive or b.is_egg or b.hp<=0 or b.custody!="wild" or b.species_id=="HUMAN" or not w.visible_body(b) or w.distance(g.cell,w.pos(b.cell))>10 or not w.Defense.detectable(w,g.cell,b):continue
		if w.Profiles.hunts(b) and b.level>a.level:continue
		var at:=actor_screen(g,other)
		rows.append([other,b.species_id,w.distance(g.cell,w.pos(b.cell)),w.Combat.trainer_challenge_ready(w,b),str(at)])
		if at.x<0 or not w.Combat.trainer_challenge_ready(w,b):continue
		if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
		mouse(root,at,MOUSE_BUTTON_RIGHT);await process_frame;await create_timer(0.2).timeout
		if not is_instance_valid(g.trainer_menu) or not g.trainer_menu.visible:continue
		var index:int=g.trainer_menu_rows.find_custom(func(r):return r.kind=="world" and r.value=="start")
		if index<0 or g.trainer_menu_target!=other:g.trainer_menu.hide();continue
		print("VISIBLE_CHALLENGE ",other," ",b.species_id," player=",g.cell," member=",a.cell," target=",b.cell)
		await select_menu(g,index);await settle(g,0.6)
		await wait_walk(g,Time.get_ticks_msec()+16000)
		if w.duel_of(uid)!="":return true
		print("CHALLENGE_OUTCOME ",g.ecology_view.interaction_notice)
	print("VISIBLE_ACTORS ",JSON.stringify(rows))
	return false
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(IN_1101));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var w=g.ecology;var a:Dictionary=w.animals[uid];var slot:=party_slot(g,uid)
	if slot==null:quit(5);return
	await click(g,slot.get_child(0))
	var before:int=w.totals.battle_serial;var result:Dictionary={};var started:=false
	var origin:Vector2i=g.cell
	for i in range(10):
		if not a.alive or a.hp<=0:break
		print("FIELD_READY ",JSON.stringify({"minute":w.minute,"cell":str(g.cell),"actor":a.cell,"hp":a.hp,"energy":a.energy,"hunger":a.hunger,"thirst":a.thirst,"activity":a.activity,"active":w.Climate.active(w,a),"ready":w.Combat.trainer_challenge_ready(w,a)}))
		if a.hunger>=30.0:
			if await seek_visible(g,"fruit"):
				await seek_visible(g,"fruit")
				var bag=T.bag(w,T.PLAYER)
				if bag.counts.keys().any(func(id):return w.Entities.Berries.wild_food(id) and bag.quantity(id)>0):await feed(g,uid)
			else:
				key(root,KEY_3);await create_timer(3.0).timeout;key(root,KEY_1);await settle(g)
		if a.alive and w.Combat.trainer_challenge_ready(w,a):
			if await try_visible(g,uid):started=true;break
			if await seek_visible(g,"scout"):
				if await try_visible(g,uid):started=true;break
		if is_instance_valid(g.trainer_menu):g.trainer_menu.hide()
		if await open_field(g):g.trainer_menu.hide();await process_frame
		var d:Vector2i=[Vector2i(-8,0),Vector2i(-8,4),Vector2i(0,-8),Vector2i(0,-8),Vector2i(8,0)][i%5]
		await walk(g,g.cell+d);await settle(g)
	if started:
		var end:=Time.get_ticks_msec()+30000;var ordered:=false
		while Time.get_ticks_msec()<end and a.alive and a.hp>0:
			await process_frame
			for e in w.recent_events("battle_action"):
				if e.uid==uid and int(e.data.serial)>before and w.Realtime.Program.same_recipe(e.data.get("program",{}),a.skill_research.recipe) and e.data.get("damage",0)>0:result=e.data;break
			if not result.is_empty() or w.duel_of(uid)=="" or w.Vitals.percent(a)<20.0:break
			if not ordered and is_instance_valid(g.trainer_panel) and g.trainer_panel.visible:
				var id:String="recipe:"+w.Realtime.Program.recipe_key(a.skill_research.recipe)
				for group in g.trainer_panel_buttons.get_children():
					for btn in group.get_children():
						if btn is Button and btn.get_meta("move_id","")==id and not btn.disabled:await click(g,btn);ordered=true;break
					if ordered:break
	print("NATURAL_1101 ",JSON.stringify({"started":started,"receipt":result,"uid":uid,"minute":w.minute,"alive":a.alive,"hp":a.hp,"energy":a.energy,"hunger":a.hunger,"research":a.skill_research,"cell":str(g.cell),"food":Partner.count(a,T.PLAYER,"food"),"company":Partner.count(a,T.PLAYER,"company")}))
	await shot("natural_challenge_1101");write_journal(g,uid,OUT_1101)
	quit(0 if not result.is_empty() else 1)
