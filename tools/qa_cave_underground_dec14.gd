extends "res://tools/qa_cave_expeditions_dec13.gd"
## Single formal in-memory scene. Original cave excavation and finite
## minerals, controlled player cave movement and original trainer bag.
## Locked Combat.valid cave+group gating is verified explicitly, never bypassed.

func miner_walk(w,actor:Dictionary,c:Dictionary,target:Vector2i)->bool:
	var route:Array=w.Caves.path(c,w.pos(actor.underground.cell),target,w.Caves.required_width(actor))
	if route.is_empty():return false
	for n in range(1,route.size()):
		var q:Vector2i=w.pos(route[n])
		w.Caves.request_move(w,actor,q)
		if w.pos(actor.underground.cell)!=q and not actor.underground.has("motion"):return false
		for t in range(900):
			if not actor.underground.has("motion"):break
			w.Caves.advance(w,actor)
		if w.pos(actor.underground.cell)!=q:return false
	return true

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	check(not player.is_empty(),"formal native player and in-memory production scene")
	var c:Dictionary={}
	for site in w.caves.values():
		if X.mode(site)=="tera" and site.get("mountain_expansion_v2",false):c=site;break
	check(not c.is_empty(),"real expanded mountain Tera cave has original finite geological ledger")
	if c.is_empty():root.remove_child(game);game.free();result();return
	var mouth:Vector2i=w.pos(c.portals[0].surface)
	# A small native burrower can reach original chamber-wall boundaries.
	# Onix's wide cave footprint can legally occupy only central halls.
	var species:String="SANDSHREW"
	var uid:String=w.spawn(species,mouth,"MALE")
	check(uid!="","native wild rock excavator spawned at legitimate cave mouth")
	if uid=="":root.remove_child(game);game.free();result();return
	var digger:Dictionary=w.animals[uid]
	check(w.Caves.can_dig(digger),"native Sandshrew has true biological digging capability")
	check(w.Caves.enter(w,digger,c.id,0),"real wild excavator enters original cave through legal portal")
	if not digger.has("underground"):root.remove_child(game);game.free();result();return
	var stand:Vector2i=Vector2i(-999,-999);var rock:Vector2i=stand
	var original:Vector2i=w.pos(digger.underground.cell)
	for k in c.tiles:
		var p:Vector2i=w.Caves.point(k)
		if w.Caves.path(c,original,p,w.Caves.required_width(digger)).is_empty():continue
		for d:Vector2i in w.Caves.DIRS:
			var target:Vector2i=p+d
			if w.Caves.inside(c,target) and w.Caves.wall_contact(c,digger,p,target):
				stand=p;rock=target;break
		if stand.x!=-999:break
	if stand.x==-999:print("CAVE_WALL_DIAG ",JSON.stringify({"cave":c.id,"tiles":c.tiles.size(),"species":species,"width":w.Caves.required_width(digger),"origin":w.xy(original)}))
	check(stand.x!=-999,"real untouched mountain wall adjacent to reachable cave floor")
	if stand.x==-999:root.remove_child(game);game.free();result();return
	check(miner_walk(w,digger,c,stand),"wild rock excavator walks paid native cave path to rock wall")
	var first_generated:int=int(c.get("mineral_generated",0))
	var dug:bool=true
	for work in range(6):
		# Controlled test starting clock: native DIG still performs every paid
		# work slice, but unrelated AI cannot walk away mid-tool acceptance.
		w.minute+=5
		if not w.Caves.excavate(w,digger,c.id,rock):
			print("CAVE_DIG_FAILURE ",JSON.stringify({"work":work,"at":digger.underground.get("cell",[]),"target":w.xy(rock),"job":c.dig,"energy":digger.energy,"hunger":digger.hunger,"thirst":digger.thirst}))
			dug=false;break
	check(dug and c.tiles.has(w.Caves.key(rock)) and int(c.tiles[w.Caves.key(rock)].get("mineral",0))==w.Caves.ROCK_UNITS and c.mineral_generated==first_generated+w.Caves.ROCK_UNITS,"six actually paid original dig steps expose exactly 24 native mineral units")
	if not dug:root.remove_child(game);game.free();result();return
	check(miner_walk(w,digger,c,original) and w.Caves.leave(w,digger,0),"wild excavator pays actual return path and exits cave without deletion")
	var cleared:bool=false
	for d:Vector2i in w.DIRS:
		var next:Vector2i=mouth+d
		if not w.Motor.queue_ground(w,digger,next,"crawl"):continue
		for step in range(900):
			if not digger.has("rt_walk"):break
			w.Motor.advance_walk(w,digger,2)
		cleared=w.pos(digger.cell)==next
		if cleared:break
	check(cleared,"wild excavator legally vacates original surface cave mouth with paid native motor")
	var entry:bool=stand_at_cave(game,c,mouth)
	if not entry:print("CAVE_ENTRY_DIAG ",JSON.stringify({"wild_at":digger.cell,"hero":player.cell,"mouth":w.xy(mouth),"clear":w.SpatialMotion.landing_clear(w,player,mouth),"dig":c.dig}))
	check(entry,"native human enters actual excavated cave independently")
	if not entry:root.remove_child(game);game.free();result();return
	var start_energy:float=player.energy
	var vein_key:String=w.Caves.key(rock)
	var material:String=w.SpecialFood.mineral_type(vein_key,c.id)
	var shard_type:String=str(X.VEIN_TYPES.get(material,""));var item:String=shard_type+"TERASHARD"
	var original_bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	var held:int=original_bag.quantity(item)
	check(travel(game,c,rock),"native player physically walks onto original excavated mineral tile")
	check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==held+1 and c.tiles[vein_key].mineral==16 and c.mineral_consumed>=8,"mine physically exposed source once, spend 8 mineral and credit original Tera shard")
	check(player.energy<start_energy-X.VEIN_ENERGY and w.recent_events("cave_tera_vein_mined").any(func(e):return e.uid==player.uid and e.data.get("cell",[])==w.xy(rock) and e.data.get("mineral","")==material),"native payment, physical vein location and real receipt")
	check(game.apply_snapshot(game.snapshot()),"paid ore stock and original player bag persist in formal snapshot")
	w=game.ecology;player=game.native_avatar.body(game);c=w.caves[c.id]
	check(c.tiles[vein_key].mineral==16 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==held+1 and X.valid(c),"loaded mineral conservation and original item provenance remain valid")
	check(X.mine_tera_vein(w,player,c)!="" and c.tiles[vein_key].mineral==8,"another deliberate original mining action debits exactly 8 native units")
	check(X.mine_tera_vein(w,player,c)!="" and c.tiles[vein_key].mineral==0,"third action exhausts real cave mineral source")
	var exact:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	check(X.mine_tera_vein(w,player,c)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==exact,"exhausted native ore cannot produce phantom shards")
	check(game.apply_snapshot(game.snapshot()),"exhausted mineral stock, three finite shard exchanges and player state survive reload")
	w=game.ecology;c=w.caves[c.id]
	check(c.mineral_generated>=c.mineral_consumed and c.tiles[vein_key].mineral==0 and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==exact,"native mineral balance and items still consistent after second reload")
	check(w.Caves.hostile_space(w,[player.uid,player.uid])=="","native underground group admission rejects repeated UID before battle")
	check(w.Caves.hostile_space(w,[player.uid,uid])=="","native underground group admission rejects mixed cave/surface dimensions")
	check(not w.Combat.get_script_constant_map().get("CAVE_HOSTILE_GROUP_READY",false),"partner Combat cave-group validation is still explicitly locked and disabled")
	check(not w.Realtime.Group.start(w,[player.uid,uid],true),"Group does not launch an unpersistable or cross-space fake hostile duel")
	print("CAVE_UNDERGROUND_NATIVE ",count-failed,"/",count)
	root.remove_child(game);game.free();result()

func stand_at_cave(game,c:Dictionary,mouth:Vector2i)->bool:
	return stand(game,mouth) and game.mountain_portal()
