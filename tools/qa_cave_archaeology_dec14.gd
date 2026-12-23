extends "res://tools/qa_cave_expeditions_dec13.gd"
func move_body(w,c:Dictionary,a:Dictionary,target:Vector2i)->bool:
	var route:Array=w.Caves.actor_path(w,c,a,w.pos(a.underground.cell),target)
	if route.is_empty():return false
	for p in route.slice(1):
		w.Caves.request_move(w,a,w.pos(p))
		for tick in range(1000):
			if not a.underground.has("motion"):break
			w.Caves.advance(w,a)
		if w.pos(a.underground.cell)!=w.pos(p):return false
	return true
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var hero:Dictionary=g.native_avatar.body(g)
	var wanted:String="OLDAMBER" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	var choice:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="" or not c.get("mountain_expansion_v2",false):continue
		var distances:Dictionary=X.search(c)
		for key in distances:
			if distances[key]>18 or distances[key]<2:continue
			var p:Vector2i=w.Caves.point(key)
			for d in w.Caves.DIRS:
				var wall:Vector2i=p+d
				if not w.Caves.inside(c,wall) or c.tiles.has(w.Caves.key(wall)):continue
				var fossil:String=X.geological_inclusion(w,c,wall)
				if fossil==wanted:
					choice={"cave":c,"stand":p,"target":wall,"item":fossil};break
			if not choice.is_empty():break
		if not choice.is_empty():break
	check(not choice.is_empty(),"rare inclusion exists in actual solid rock: "+wanted+"")
	if choice.is_empty():root.remove_child(g);g.free();result();return
	var c:Dictionary=choice.cave
	var uid:String=w.spawn("SANDSHREW",w.pos(c.portals[0].surface),"MALE")
	check(uid!="","native burrowing Pokemon spawned at actual mouth")
	if uid=="":root.remove_child(g);g.free();result();return
	var digger:Dictionary=w.animals[uid]
	check(w.Caves.enter(w,digger,c.id,0),"real burrower enters canonical cave")
	if not digger.has("underground"):root.remove_child(g);g.free();result();return
	var moved:bool=move_body(w,c,digger,choice.stand)
	check(moved,"native burrower walks to inclusion-bearing wall")
	if not moved:root.remove_child(g);g.free();result();return
	var generated:int=c.mineral_generated
	digger.energy=95.0;digger.hunger=10.0;digger.thirst=10.0
	for step in range(6):
		w.minute+=5
		if not w.Caves.excavate(w,digger,c.id,choice.target):break
		if c.tiles.has(w.Caves.key(choice.target)):break
	var key:String=w.Caves.key(choice.target)
	check(c.tiles.has(key) and c.mineral_generated==generated+w.Caves.ROCK_UNITS and c.tiles[key].mineral==w.Caves.ROCK_UNITS,"paid excavation creates original finite rock")
	if not c.tiles.has(key):root.remove_child(g);g.free();result();return
	# Return digger through same native mouth, so player has an unobstructed route.
	check(move_body(w,c,digger,w.pos(c.portals[0].inside)) and w.Caves.leave(w,digger,0),"excavator leaves via true cave motor")
	var mouth:Vector2i=w.pos(c.portals[0].surface)
	for d in w.DIRS:
		if w.Motor.queue_ground(w,digger,mouth+d,"crawl"):
			for tick in range(1000):
				if not digger.has("rt_walk"):break
				w.Motor.advance_walk(w,digger,2)
			if w.pos(digger.cell)!=mouth:break
	check(stand(g,mouth) and g.mountain_portal(),"actual human enters same cave")
	if not hero.has("underground"):root.remove_child(g);g.free();result();return
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER);var before:int=bag.quantity(choice.item)
	check(bag.add(choice.item,999-before),"fixture fills canonical rare stack")
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	var consumed:int=c.mineral_consumed
	check(travel(g,c,choice.target) and w.pos(hero.underground.cell)==choice.target,"human physically reaches excavated rare rock")
	check(c.tiles[key].mineral==w.Caves.ROCK_UNITS and c.mineral_consumed==consumed,"full bag does not destroy fossil or debit rock")
	bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.remove(choice.item,999-before);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	hero.energy=90.0
	var hint:String=X.mine_tera_vein(w,hero,c)
	check(hint!="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(choice.item)==before+1,"actual geological inclusion enters canonical bag")
	check(c.tiles[key].mineral==0 and c.mineral_consumed==consumed+w.Caves.ROCK_UNITS and is_equal_approx(hero.energy,80.0),"rock and energy debited exactly")
	check(X.mine_tera_vein(w,hero,c)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(choice.item)==before+1,"depleted rock cannot duplicate fossil")
	check(w.recent_events("cave_fossil_extracted" if wanted=="OLDAMBER" else "cave_inclusion_extracted").size()==1 and w.recent_events("treasure_extracted").any(func(e):return e.data.get("resource","")==c.id+"|"+key),"canonical fossil and regional history receipts")
	var cid:String=c.id
	check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"actual formal JSON roundtrip with excavated rock and fossil")
	w=g.ecology;hero=g.native_avatar.body(g);c=w.caves[cid]
	check(c.tiles[key].mineral==0 and X.mine_tera_vein(w,hero,c)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(choice.item)==before+1,"restored rock cannot produce second fossil")
	check(w.totals.get("world_legacy_v1",[]).any(func(e):return e.kind=="treasure_extracted" and e.get("cave","")==cid and w.pos(e.get("underground_cell",[]))==choice.target and e.get("item","")==wanted),"exact underground provenance survives JSON restore")
	if wanted!="OLDAMBER":root.remove_child(g);g.free();result();return
	# The exact fossil recovered above is the only fossil input to the lab.
	check(travel(g,c,w.pos(c.portals[0].inside)) and g.mountain_portal(),"human carries excavated fossil out through real cave mouth")
	if hero.has("underground"):root.remove_child(g);g.free();result();return
	var site:Dictionary={}
	for y in range(5,w.map_height-5):
		for x in range(5,w.map_width-5):
			var p:=Vector2i(x,y)
			var gp:=p+Vector2i.RIGHT
			var at:=p+Vector2i.DOWN
			var ga:=gp+Vector2i.DOWN
			if not B.safe_cell(w,p,"ECO_BUILD_INCUBATOR") or not B.safe_cell(w,gp,"ECO_BUILD_GENERATOR"):continue
			if not w.walkable(at) or not w.walkable(ga) or w.resource_at(at)!="" or w.resource_at(ga)!="":continue
			if not w.SpatialMotion.landing_clear(w,hero,at) or not w.SpatialMotion.landing_clear(w,hero,ga):continue
			site={"p":p,"gp":gp,"at":at,"ga":ga};break
		if not site.is_empty():break
	check(not site.is_empty(),"valid adjacent lab and power site in original world")
	if site.is_empty():root.remove_child(g);g.free();result();return
	bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	for id in {"ECO_BUILD_INCUBATOR":1,"ECO_BUILD_GENERATOR":1,"ECO_CHARCOAL":4,"POKEBALL":1}:bag.add(id,{"ECO_BUILD_INCUBATOR":1,"ECO_BUILD_GENERATOR":1,"ECO_CHARCOAL":4,"POKEBALL":1}[id])
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	g.player_survival.energy=100.0
	check(stand(g,site.at) and B.place(w,g.player_survival,"ECO_BUILD_INCUBATOR",site.p,site.at),"actual lab placement consumes building stock")
	check(stand(g,site.ga) and B.place(w,g.player_survival,"ECO_BUILD_GENERATOR",site.gp,site.ga),"actual generator placement consumes building stock")
	var lab:Dictionary=B.layer_at(w,site.p,2)
	var power:Dictionary=B.layer_at(w,site.gp,2)
	if lab.is_empty() or power.is_empty():root.remove_child(g);g.free();result();return
	var before_bag:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	var prior_team:int=w.Trainer.team(w,w.Trainer.PLAYER).size()
	check(stand(g,site.at) and not B.operate(w,g.player_survival,lab,site.at,"service:fossil:"+choice.item) and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==before_bag,"unpowered lab rejects without spending recovered fossil")
	check(stand(g,site.ga) and B.operate(w,g.player_survival,power,site.ga,"fuel"),"actual generator burns canonical fuel")
	w.minute+=60;B.power_hourly(w)
	check(B.power_active(w,lab),"real network delivers electricity to lab")
	check(stand(g,site.at) and B.operate(w,g.player_survival,lab,site.at,"service:fossil:"+choice.item),"actual recovered Old Amber revives native Aerodactyl")
	var revived:String=""
	for id in w.Trainer.team(w,w.Trainer.PLAYER):
		if w.animals[id].species_id=="AERODACTYL":revived=id;break
	check(revived!="" and w.Trainer.team(w,w.Trainer.PLAYER).size()==prior_team+1 and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(choice.item)==before,"recovered fossil spent for unique owned individual")
	if revived!="":
		check(w.KantoRules.gender_valid(w.individual.catalog.get_record("species","AERODACTYL"),w.animals[revived].gender),"revival uses valid species gender")
	check(not B.operate(w,g.player_survival,lab,site.at,"service:fossil:"+choice.item),"same paid service interval cannot revive twice")
	check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"complete archaeology to powered lab native restore")
	w=g.ecology
	check(revived!="" and w.animals.has(revived) and w.Trainer.owned(w.animals[revived],w.Trainer.PLAYER) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(choice.item)==before,"same revived UID and spent fossil survive restore")
	check(w.totals.get("world_legacy_v1",[]).any(func(e):return e.kind=="fossil_revived" and e.uid==revived and e.get("species","")=="AERODACTYL" and e.get("resource","")==lab.id),"revival provenance persists with exact individual and powered lab")
	root.remove_child(g);g.free();result()
