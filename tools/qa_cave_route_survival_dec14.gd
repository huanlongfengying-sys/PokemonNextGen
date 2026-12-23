extends "res://tools/qa_cave_expeditions_dec13.gd"
## New, isolated world-water/party and native legacy surface-admission checks.
## Every drop comes from Caves' canonical regional river/seep stocks.

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var hero:Dictionary=game.native_avatar.body(game)
	check(not hero.is_empty() and w.initialized,"actual original single formal world and native player, autosave off")
	if hero.is_empty():root.remove_child(game);game.free();result();return
	var starting_scene:Dictionary=game.snapshot()
	var chosen:Dictionary={};var source_kind:String=""
	var wetlands:int=0
	for c in w.caves.values():
		if X.mode(c)=="" or not c.get("mountain_expansion_v2",false):continue
		w.Caves.seep(w,c)
		if int(c.get("seep_stock",0))>0:
			wetlands+=1
			if chosen.is_empty():chosen=c;source_kind="seep"
		if c.has("river") and int(c.river.get("stock",0))>0:
			wetlands+=1
			if chosen.is_empty():chosen=c;source_kind="river"
	print("NATIVE_CAVE_HYDRO_SOURCES ",JSON.stringify({"available":wetlands,"sample":chosen.get("id",""),"type":source_kind}))
	check(not chosen.is_empty(),"at least one original region-backed cave source contains actual water stock")
	if chosen.is_empty():root.remove_child(game);game.free();result();return
	var mouth:Vector2i=w.pos(chosen.portals[0].surface)
	check(stand(game,mouth) and game.mountain_portal(),"real player enters the existing wet mountain, no cave teleport")
	var spring:Vector2i=w.pos(chosen.portals[0].inside)
	if source_kind=="river":
		var banks:Array=chosen.river.get("banks",[])
		var nearest:Vector2i=spring;var best_len:int=2147483647
		for k in banks:
			var at:Vector2i=w.Caves.point(k)
			var route:Array=w.Caves.actor_path(w,chosen,hero,spring,at)
			if not route.is_empty() and route.size()<best_len:best_len=route.size();nearest=at
		check(travel(game,chosen,nearest),"player physically reaches original riverbank through native cave motor")
	else:check(w.pos(hero.underground.cell).distance_to(spring)<=1,"player physically stands at original cave seep beside real entry")
	var partner:String=""
	# Native companion must be independently present in the same cave, and
	# contact-distance to the human; no inventory-only water refills.
	if source_kind=="seep":
		var withdrawn:bool=false
		var restore_site:Vector2i=spring
		for d:Vector2i in w.Caves.DIRS:
			var p:Vector2i=spring+d*2
			if w.Caves.actor_path(w,chosen,hero,spring,p).size()<3:continue
			if not travel(game,chosen,p):continue
			withdrawn=true;restore_site=spring+d;break
		check(withdrawn,"native human walks two legal cave steps to clear wildlife entrance without teleport")
		var body:String=w.spawn("PIKACHU",mouth,"MALE")
		if body!="":
			var companion:Dictionary=w.animals[body]
			w.Trainer.bind(w,companion,w.Trainer.PLAYER,"POKEBALL",false)
			var arrived:bool=w.Caves.enter(w,companion,chosen.id,0)
			if arrived:partner=body
			else:print("CAVE_COMPANION_ENTER_DIAG ",JSON.stringify({"uid":body,"at":companion.cell,"mouth":w.xy(mouth),"hero":hero.underground,"owns":w.Trainer.owned(companion,w.Trainer.PLAYER),"surface_ready":w.Caves.surface_ready(w,companion),"width":w.Caves.required_width(companion)}))
		if partner!="":check(travel(game,chosen,restore_site),"human returns to legal adjacent source tile, sharing bank with actual cave companion")
	if partner!="":
		w.animals[partner].thirst=64.0
	check(partner!="" or source_kind=="river","original partner can enter real cave by same native mouth, or river-only source uses player")
	hero.thirst=72.0
	var before_thirst:float=hero.thirst
	var before_river:int=int(chosen.get("river",{}).get("stock",0))
	var before_seep:int=int(chosen.get("seep_stock",0))
	var before_companion:float=w.animals[partner].thirst if partner!="" else 0.0
	var source:Dictionary=w.Caves.native_party_water(w,hero,chosen)
	var total:int=source.values().reduce(func(acc,n):return int(acc)+int(n),0)
	check(source.has(hero.uid) and total>0 and hero.thirst<before_thirst,"actual player drinks finite regional cave water, reducing original thirst")
	check((before_river-int(chosen.get("river",{}).get("stock",0)))+(before_seep-int(chosen.get("seep_stock",0)))==total,"all consumed party water exactly debited from original seep/river stock")
	if partner!="":
		check(source.has(partner) and w.animals[partner].thirst<before_companion,"true owned non-stored party Pokémon also draws from same original source")
	var once:Dictionary=w.Caves.native_party_water(w,hero,chosen)
	check(once.is_empty() or once.values().reduce(func(acc,n):return int(acc)+int(n),0)<=int(chosen.get("seep_stock",0))+int(chosen.get("river",{}).get("stock",0))+total,"second physical visit never duplicates water beyond actual regional stock")
	check(w.recent_events("cave_native_party_water").any(func(e):return e.uid==hero.uid and e.data.get("cave","")==chosen.id),"single canonical party-water event identifies actual cave, actor and debited stock")
	check(game.apply_snapshot(game.snapshot()),"existing formal journal persists original regional hydration and resource conservation")
	w=game.ecology;hero=game.native_avatar.body(game);chosen=w.caves[chosen.id]
	check(w.animals.has(hero.uid) and hero.thirst<before_thirst and w.Caves.valid_world(w,w.caves,w.animals,w.resources,w.water_cells,w.minute,w.next_uid,w.totals),"original cave source and actor hydration survive canonical snapshot validation")
	# An informative branch decision uses original cave geometry and real
	# unstable rock / water depth, without altering stock or moving actors.
	var branch_c:Dictionary={};var fork:Array=[]
	for cave in w.caves.values():
		if X.mode(cave)!="adventure":continue
		var original:Array=X.destinations(cave)
		var side:Array=X.short_branch(cave,original)
		if original.is_empty() or side.is_empty():continue
		if w.Caves.path(cave,w.pos(cave.portals[0].inside),w.pos(original[0]),32.0).is_empty():continue
		branch_c=cave;fork=side;break
	check(not branch_c.is_empty(),"original mountain world offers an actual connected Adventure fork")
	if not branch_c.is_empty():
		check(X.ensure(branch_c,w.minute) and X.valid(branch_c),"original cave route and branch ledger use real geology, no virtual dungeon")
		var entrance:Vector2i=w.pos(branch_c.portals[0].inside)
		var primary:Array=w.Caves.path(branch_c,entrance,w.pos(branch_c.expedition.goals[0]),32.0)
		var alternate:Array=w.Caves.path(branch_c,entrance,w.pos(fork),32.0)
		var tooltip:String=X.description(branch_c,entrance)
		var risk:Dictionary=X.route_risk(branch_c,primary)
		check(not primary.is_empty() and not alternate.is_empty() and int(risk.steps)==primary.size()-1,"route-risk hints derive original physical paths and rock tiles")
		check(tooltip.contains("深入约%d步"%(primary.size()-1)) and tooltip.contains("近路约%d步"%(alternate.size()-1)) and tooltip.contains("少一处补给及晶核收益"),"player sees actual travel-cost versus finite reward before selecting a branch")
		check(X.valid(branch_c) and game.apply_snapshot(game.snapshot()),"new route information changes no source ledger and survives original journal validator")
	# Historical boss admission is READ-ONLY while inspecting an old record.
	# Only the existing player-at-mouth surface challenge may later initiate
	# actual Motor.queue_ground steps; no automatic old-UID relocation.
	check(game.apply_snapshot(starting_scene),"restore untouched in-memory formal world to inspect an old surface guardian independently")
	w=game.ecology;hero=game.native_avatar.body(game)
	var old_c:Dictionary={}
	for cave in w.caves.values():
		if X.mode(cave)=="dynamax":old_c=cave;break
	check(not old_c.is_empty(),"native old-version Dynamax cave is available to validate surface migration opt-in")
	if not old_c.is_empty():
		var old_mouth:Vector2i=w.pos(old_c.portals[0].surface)
		check(stand(game,old_mouth),"player genuinely stands at original cave mouth before old-guardian route inspection")
		check(X.ensure(old_c,w.minute),"old expedition record uses original canonical cave, not duplicate route ledger")
		var old_uid:String=""
		for distance in [4,5,6,7,8,3]:
			if old_uid!="":break
			for offset in [Vector2i(distance,0),Vector2i(-distance,0),Vector2i(0,distance),Vector2i(0,-distance),Vector2i(distance,1),Vector2i(-distance,1)]:
				var cell:Vector2i=old_mouth+offset
				if not w.inside(cell) or not w.walkable(cell) or w.resource_at(cell)!="":continue
				old_uid=w.spawn("ONIX",cell,"MALE")
				if old_uid!="":break
		check(old_uid!="","original native wild Onix was issued on true surface without reusing a UID")
		if old_uid!="":
			var old:Dictionary=w.animals[old_uid]
			old.energy=95.0;old.hunger=15.0;old.thirst=15.0
			var legacy:Dictionary=old_c.expedition
			legacy.guardian=old_uid;legacy.guardian_issued=true;legacy.branch="direct";legacy.stage=legacy.goals.size();legacy.finished=w.minute;legacy.rewarded=true
			legacy.erase("boss_venue");legacy.erase("boss_cave_arena");legacy.erase("boss_cave_arena_failure")
			var before:Vector2i=w.pos(old.cell)
			var inspect:Dictionary=hero.duplicate(true)
			inspect.underground={"cave":old_c.id,"cell":old_c.portals[0].inside.duplicate(),"entry":0,"since":w.minute}
			var hint:String=X.legacy_surface_hint(w,inspect,old_c)
			check(hint.contains("旧档守卫") and w.pos(old.cell)==before and not old.has("underground"),"read-only old-save route preview cannot move, teleport, replace or reset the historical surface chief")
			var planned:Array=X.max_ground_route(w,hero,old,old_c)
			var original_scale:float=X.Special.projected_scale(w,old)
			if original_scale>1.0:
				var retained:String=X.prepare_max_ground(w,hero,old,old_c)
				check(retained=="" and not old.has("rt_walk") and w.pos(old.cell)==before,"already-legal legacy wild chief can battle at its original surface position, no unnecessary movement")
			elif not planned.is_empty():
				var reason:String=X.prepare_max_ground(w,hero,old,old_c)
				if reason!="moving" or not old.has("rt_walk"):print("LEGACY_MOUTH_ADMISSION_DIAG ",JSON.stringify({"reason":reason,"start":w.xy(before),"route":planned,"scale":original_scale,"motion":old.get("rt_walk",{})}))
				check(reason=="moving" and old.has("rt_walk"),"original legacy guardian is admitted into the EXISTING paid surface-motor route only on explicit cave-mouth confrontation")
				var advanced:bool=false
				for tick in range(1300):
					if not old.has("rt_walk"):break
					w.Motor.advance_walk(w,old,2)
					if w.pos(old.cell)!=before:advanced=true;break
				check(advanced and not old.has("underground") and old.uid==old_uid,"existing surface guardian actually moves by real motor edge, retaining UID and its surface battle identity")
			else:check(w.pos(old.cell)==before and not old.has("underground"),"unreachable original surface guardian remains exactly in place, never a forced cave warp")
	print("CAVE_ROUTE_SURVIVAL ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
