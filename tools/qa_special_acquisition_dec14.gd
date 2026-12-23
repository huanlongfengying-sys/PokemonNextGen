extends "res://tools/qa_max_transition_dec14.gd"
# Isolated native production scene. Seed raw material only, never special items.
func make(g,id:String)->bool:
	var w=g.ecology
	var r:Dictionary=g.Equipment.RECIPES[id]
	var before:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	g.player_survival.energy=100.0
	g.open_craft()
	var cv=g.craft_view
	if not is_instance_valid(cv):print("CRAFT_UI_NOT_OPEN ",id);return false
	cv.select_recipe(id);cv.refresh(true)
	if cv.selected!=id or cv.make_button.disabled:print("CRAFT_BLOCK ",id," ",cv.make_button.tooltip_text);return false
	cv.make_button.pressed.emit();g.pump_gear()
	if g.craft_job.is_empty():print("CRAFT_NO_JOB ",id);return false
	var due:int=g.craft_job.started+g.craft_job.duration
	for i in range(5000):
		if g.craft_job.is_empty():break
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
		if i%40==0:await process_frame
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	var ok:bool=g.craft_job.is_empty() and w.minute>=due and bag.quantity(r.out)==int(before.get(r.out,0))+int(r.quantity) and g.player_survival.energy<100.0
	for input in r["in"]:ok=ok and bag.quantity(input)==int(before.get(input,0))-int(r["in"][input])
	cv.hide()
	print("CRAFT_REAL ",id," ",ok," minute ",w.minute," due ",due)
	return ok
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	g.input_enabled=true
	var w=g.ecology;var owner:String=w.Trainer.PLAYER
	var ids:Array=g.Equipment.RECIPES.keys().filter(func(x):return str(x).begins_with("special_"))
	check(ids.size()==41,"41 recipes in existing production registry")
	var native_items:=true
	for id in ids:
		var r:Dictionary=g.Equipment.RECIPES[id]
		native_items=native_items and w.individual.catalog.has_record("items",r.out) and g.Equipment.recipe(id)==r
		for input in r["in"]:native_items=native_items and w.individual.catalog.has_record("items",input)
	check(native_items,"original catalog items and physical materials")
	if "--legendary" in OS.get_cmdline_user_args():
		var raw=w.Trainer.bag(w,owner)
		raw.add("ECO_QUARTZ",12);raw.add("ROCKTERASHARD",9)
		w.trainers[owner].bag=raw.snapshot()
		for id in ["special_stone_mewtwonitex","special_stone_mewtwonitey","special_crystal_mewniumz"]:
			check(await make(g,id),"real paid legendary resonance "+id)
		check(g.apply_snapshot(g.snapshot()),"legendary materials and output persist")
		root.remove_child(g);g.free();result();return
	var den:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax":den=c;break
	if den.is_empty():check(false,"native legal encounter region");result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	check(stand(g,mouth) and g.mountain_portal() and g.mountain_portal(),"existing player entry and exit")
	var bag=w.Trainer.bag(w,owner)
	bag.add("ECO_QUARTZ",15);bag.add("ECO_REFINED_METAL",4);bag.add("ROCKTERASHARD",10)
	w.trainers[owner].bag=bag.snapshot()
	check(bag.quantity("MEGARINGS")==0 and bag.quantity("ZRING")==0 and bag.quantity("CHARIZARDITEX")==0 and bag.quantity("NORMALIUMZ")==0,"no injected special item")
	check(await make(g,"special_mega_ring"),"paid Mega ring through real player crafting queue")
	check(await make(g,"special_stone_charizarditex"),"paid original Charizardite X")
	check(await make(g,"special_z_ring"),"paid original Z ring")
	check(await make(g,"special_crystal_normaliumz"),"paid original Normalium Z")
	var cv=g.craft_view
	g.open_craft();cv=g.craft_view
	if not is_instance_valid(cv):check(false,"craft UI missing");result();return
	cv.select_recipe("special_mega_ring");cv.refresh(true)
	check(cv.make_button.disabled,"reusable key item duplicate refused")
	cv.hide()
	check(g.apply_snapshot(g.snapshot()),"native crafted gear persists")
	w=g.ecology
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	cells.sort_custom(func(a,b):return open_score(w,a)>open_score(w,b))
	var baseline:Dictionary=g.snapshot()
	for kind in ["mega","z_move"]:
		if not g.apply_snapshot(baseline):check(false,"restore crafted baseline");break
		w=g.ecology
		var pair:=actors(w,cells,"CHARIZARD" if kind=="mega" else "RATTATA",owner,"CHANSEY")
		check(pair.size()==2,"native actors "+kind)
		if pair.size()!=2:continue
		var uid:String=pair[0];var foe:String=pair[1];var a:Dictionary=w.animals[uid]
		if kind=="mega":check(w.Trainer.use_party_item(w,owner,uid,"CHARIZARDITEX","held").ok,"equip actually crafted stone")
		var move:String="EMBER" if kind=="mega" else "TACKLE"
		if not a.moves.any(func(x):return x.id==move):
			var unit=w.individual.unit(a);unit.learn_move(move,0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native field encounter")
		var sid:String=w.duel_of(uid)
		if not w.duels.has(sid):continue
		w.Realtime.Command.bind_direct(w,foe)
		if kind=="mega":check(g.trainer_battle_action("mega","","","always",uid).ok and w.Realtime.TransformSkill.shape(a)=="CHARIZARD_1","crafted ring and stone enable original native Mega")
		var order:Dictionary=g.trainer_battle_action("move" if kind=="mega" else kind,move,foe,"always",uid)
		check(order.ok,"actual player attack with crafted equipment")
		var receipt:Dictionary={}
		for tick in range(900):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.uid==uid and e.kind=="battle_action" and e.data.get("session")==sid and e.data.get("move")==move and int(e.data.get("damage",0))>0:
					if kind=="mega" or e.data.get("z_conversion",{}).get("move")=="BREAKNECKBLITZ":receipt=e.data;break
			if not receipt.is_empty():break
		check(not receipt.is_empty(),"native attack hits using crafted equipment "+kind)
		print("CRAFT_COMBAT ",kind," ",receipt.get("damage",0))
		w.Realtime.Command.bind_direct(w,"")
		check(g.apply_snapshot(g.snapshot()),"save after crafted equipment action "+kind)
	root.remove_child(g);g.free();result()
