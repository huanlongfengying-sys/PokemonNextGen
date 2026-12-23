extends "res://tools/qa_cave_adventure_chain_dec14.gd"
## Focused new native economy loop only: physically reachable fork, finite
## mushroom-to-soup, actual boss-earned Watt, paid piece and new wild UID.
## No surface battle regression assertions and no production save writes.

func find_mode(w,name:String)->Dictionary:
	for c in w.caves.values():
		if X.mode(c)==name:return c
	return {}

func alcove(w,c:Dictionary,from:Vector2i)->Vector2i:
	var locations:Array=[]
	for k in c.tiles:
		if c.tiles[k].get("room","")!="alcove":continue
		var p:Vector2i=w.Caves.point(k)
		if not w.Caves.path(c,from,p,32.0).is_empty():locations.append(p)
	locations.sort_custom(func(a,b):return a.distance_squared_to(from)<b.distance_squared_to(from))
	return locations[0] if not locations.is_empty() else Vector2i(-999,-999)

func capture_guard(game,cave:Dictionary)->bool:
	var w=game.ecology;var a:Dictionary=game.native_avatar.body(game)
	var sid:String=real_guardian_engage(game,cave)
	if sid=="" or not w.duels.has(sid):return false
	var uid:String=str(cave.expedition.guardian)
	if not real_capture_approach(game,uid):return false
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if not bag.add("MASTERBALL",1):return false
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	var token:Dictionary=w.Trainer.begin_throw(w,w.Trainer.PLAYER,w.pos(a.cell),uid,"MASTERBALL")
	if not token.get("ok",false):return false
	var hit:Dictionary=w.Trainer.ball_contact(w,token,token.origin,token.aim)
	var settled:Dictionary=w.Trainer.settle_throw(w,token,hit.get("uid","")==uid)
	game.native_avatar.sync_view(game)
	return settled.get("caught",false) and w.Trainer.owned(w.animals[uid],w.Trainer.PLAYER) and cave.expedition.get("boss_rewarded",false)

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var a:Dictionary=game.native_avatar.body(game)
	var adventure:Dictionary=find_mode(w,"adventure")
	var den:Dictionary=find_mode(w,"dynamax")
	check(not a.is_empty() and not adventure.is_empty() and not den.is_empty(),"two original cave varieties, native actor, single formal journal")
	if a.is_empty() or adventure.is_empty() or den.is_empty():root.remove_child(game);game.free();result();return
	var catalog=w.individual.catalog
	check(["WISHINGPIECE","MAXMUSHROOMS","MAXSOUP","ECO_WATT"].all(func(id):return catalog.has_record("items",id)),"all 4 goods are registered in one canonical trainer item catalog")
	var initial:Dictionary=game.snapshot()
	check(stand(game,w.pos(adventure.portals[0].surface)) and game.mountain_portal(),"visit real adventure via original paid portal")
	var goals:Array=adventure.expedition.goals.duplicate(true)
	var first_stock:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity("MAXMUSHROOMS")
	for i in range(3):
		check(travel(game,adventure,w.pos(goals[i])) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("MAXMUSHROOMS")==first_stock+i+1,"distinct physical chamber %d pays one finite real Max Mushroom"%(i+1))
	check(travel(game,adventure,w.pos(goals[3])) and adventure.expedition.get("rewarded",false),"deep Adventure route completes original crystal without free mushrooms")
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(bag.quantity("ECO_WATT")==40 and bag.quantity("MAXMUSHROOMS")+3*bag.quantity("MAXSOUP")==first_stock+3,"deep route awards finite Watt and exactly 3 mushrooms or their prepared soup")
	var site:Vector2i=alcove(w,adventure,w.pos(a.underground.cell))
	check(site.x!=-999 and travel(game,adventure,site),"original nonvirtual mountain alcove is physically reachable as a soup station")
	bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if bag.quantity("MAXSOUP")==0:X.cave_workshop(w,a,adventure)
	check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity("MAXSOUP")==1 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("MAXMUSHROOMS")==first_stock,"3 original mushrooms genuinely debit into one imported Max Soup")
	a.hunger=45.0;a.energy=40.0;a.thirst=30.0
	var untouched:String=X.cave_workshop(w,a,adventure)
	check(untouched=="" and a.energy==40.0 and a.hunger==45.0 and a.thirst==30.0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("MAXSOUP")==1,"visiting natural alcove cannot consume soup reserved for native Gmax training")
	check(game.apply_snapshot(game.snapshot()),"finite mushroom source and prepared unconsumed soup persist in original native journal")
	w=game.ecology;a=game.native_avatar.body(game);adventure=w.caves[adventure.id]
	check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_WATT")==40 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("MAXSOUP")==1 and X.valid(adventure),"reloaded inventory retains prepared Gmax soup, no repeated cooking")
	# The shorter route is the other original side alcove, not test teleport.
	check(game.apply_snapshot(initial),"restore isolated original start to compare real short branch")
	w=game.ecology;a=game.native_avatar.body(game);adventure=find_mode(w,"adventure")
	check(stand(game,w.pos(adventure.portals[0].surface)) and game.mountain_portal(),"re-enter unmodified cave topology to examine alternate branch")
	var side:Array=adventure.expedition.get("short_branch",[])
	check(not side.is_empty(),"existing real side chamber is a legal route choice")
	if not side.is_empty():
		check(travel(game,adventure,w.pos(side)) and adventure.expedition.get("branch","")=="short" and adventure.expedition.goals.size()==3,"walking the side route really drops a deeper paid chamber")
		var remaining:Array=adventure.expedition.goals.duplicate(true)
		for j in range(1,remaining.size()):
			if not travel(game,adventure,w.pos(remaining[j])):break
		check(adventure.expedition.get("rewarded",false) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("MAXMUSHROOMS")==first_stock+2,"short route sacrifices one real mushroom cache, preserving different economic outcome")
		check(X.valid(adventure),"short route cave geometry/ledger persists native structural validation")
	# Original scene reset; reward proof for Watts comes ONLY from a true capture.
	check(game.apply_snapshot(initial),"restore original scene for a genuine paid den-capture Watt source")
	w=game.ecology;a=game.native_avatar.body(game);den=find_mode(w,"dynamax")
	check(stand(game,w.pos(den.portals[0].surface)) and game.mountain_portal(),"original den portal used for actual Watt earning")
	var walked:bool=true
	for goal in den.expedition.goals:
		if not travel(game,den,w.pos(goal)):walked=false;break
	check(walked and den.expedition.get("rewarded",false) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_WATT")==100,"legitimate cave crystal pays finite 100 Watt")
	if not walked:root.remove_child(game);game.free();result();return
	check(travel(game,den,w.pos(den.portals[0].inside)) and game.mountain_portal(),"paid original cave exit starts genuine wild boss confrontation")
	var previous_uid:String=str(den.expedition.guardian)
	var captured:bool=capture_guard(game,den)
	check(captured and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_WATT")==220,"real wild capture pays precisely 120 extra Watt; no fabricated victory")
	if not captured:
		print("WATT_CAPTURE_DIAG ",JSON.stringify({"result":den.expedition.get("boss_result"),"guardian":previous_uid,"watt":w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_WATT")}))
		root.remove_child(game);game.free();result();return
	var den_mouth:Vector2i=w.pos(den.portals[0].surface)
	var arrived:bool=surface_walk_to(game,den_mouth)
	if arrived and w.Motor.point(a).distance_to(Vector2(den_mouth)*32.0)>0.01:
		arrived=w.Motor.queue_ground_point(w,a,Vector2(den_mouth)*32.0)
		if arrived:
			for tick in range(900):
				if not a.has("rt_walk"):break
				w.Motor.advance_walk(w,a,2)
			arrived=not a.has("rt_walk") and w.Motor.point(a).distance_to(Vector2(den_mouth)*32.0)<0.01
			game.native_avatar.sync_view(game)
	check(arrived and game.mountain_portal() and a.has("underground"),"native surface steps and fractional-point motor return captured body to exact legal den mouth")
	if not a.has("underground"):
		print("DEN_REENTRY_DIAG ",JSON.stringify({"hero":a.cell,"mouth":den.portals[0].surface,"in_duel":w.duel_of(a.uid),"wild":w.animals[previous_uid].get("custody","unknown")}))
		root.remove_child(game);game.free();result();return
	check(travel(game,den,w.pos(den.expedition.goals[0])),"physically revisit first shrine to spend original Watt")
	bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(bag.quantity("ECO_WATT")==40 and bag.quantity("WISHINGPIECE")==1 and w.recent_events("cave_watt_exchanged").any(func(e):return e.data.get("cave","")==den.id),"180 native Watt exchanged for exactly one imported Wishing Piece at real shrine")
	check(travel(game,den,w.pos(den.expedition.goals.back())),"physically return to deepest core to activate paid Wishing Piece")
	var next_uid:String=str(den.expedition.guardian)
	check(next_uid!="" and next_uid!=previous_uid and w.animals.has(next_uid) and w.animals[next_uid].get("custody","")=="wild" and w.Trainer.owned(w.animals[previous_uid],w.Trainer.PLAYER),"piece spawns a fresh legitimate wild UID without changing the owned original")
	check(den.expedition.get("wishing_uses",0)==1 and den.expedition.get("wish_history",[]).size()==1 and den.expedition.wish_history[0].guardian==previous_uid and den.expedition.get("boss_result","")=="" and not den.expedition.get("boss_rewarded",true),"finite cave history preserves old paid capture but does not invent new win")
	check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity("WISHINGPIECE")==0 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_WATT")==40 and X.ignite_wishing_piece(w,a,den)=="","Wishing Piece and Watt are each debited once; no double summon at same core")
	check(game.apply_snapshot(game.snapshot()),"reignited real guardian, old ownership, currencies and cave all survive native snapshot")
	w=game.ecology;den=w.caves[den.id]
	check(X.valid(den) and den.expedition.get("wishing_uses",0)==1 and w.Trainer.owned(w.animals[previous_uid],w.Trainer.PLAYER) and w.animals.has(next_uid) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("ECO_WATT")==40,"original journal restores paid piece source with no phantom guardians or money")
	print("CAVE_DEN_ECONOMY ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
