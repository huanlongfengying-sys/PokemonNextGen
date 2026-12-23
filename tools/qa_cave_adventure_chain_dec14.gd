extends "res://tools/qa_cave_max_wild_dec13.gd"
## Original production scene only. Three distinct true surface encounters
## require native cave return paths; no underground fake duel, no saved QA.
func surface_walk_to(game,target:Vector2i)->bool:
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	for step in range(14):
		var here:Vector2i=w.pos(player.cell)
		if here==target:return true
		var candidates:Array=[]
		for d:Vector2i in w.DIRS:
			var next:Vector2i=here+d
			if w.distance(next,target)>=w.distance(here,target):continue
			candidates.append(next)
		var queued:bool=false
		for next:Vector2i in candidates:
			if w.Motor.queue_ground(w,player,next,"crawl"):queued=true;break
		if not queued:return false
		for motion_tick in range(800):
			if not player.has("rt_walk"):break
			w.Motor.advance_walk(w,player,2)
		game.native_avatar.sync_view(game)
		if player.has("rt_walk"):return false
	return w.pos(player.cell)==target

func capture_live(game,cave:Dictionary)->Dictionary:
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	var guard:String=str(cave.expedition.guardian)
	var sid:String=real_guardian_engage(game,cave)
	if sid=="" or not w.duels.has(sid):return {"ok":false,"reason":"no_native_session"}
	var form:Dictionary=Special.state(w,w.animals[guard])
	if form.get("kind","")!="dynamax" or float(form.get("scale",0.0)) not in Special.SCALE_OPTIONS:return {"ok":false,"reason":"no_native_max","form":form}
	if not real_capture_approach(game,guard):return {"ok":false,"reason":"cannot_reach_capture_range"}
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	if not bag.add("MASTERBALL"):return {"ok":false,"reason":"no_item_space"}
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	var token:Dictionary=w.Trainer.begin_throw(w,w.Trainer.PLAYER,w.pos(player.cell),guard,"MASTERBALL")
	if not token.get("ok",false):return token
	var contact:Dictionary=w.Trainer.ball_contact(w,token,token.origin,token.aim)
	var caught:Dictionary=w.Trainer.settle_throw(w,token,contact.get("uid","")==guard)
	game.native_avatar.sync_view(game)
	return {"ok":caught.get("ok",false) and caught.get("caught",false) and w.Trainer.owned(w.animals[guard],w.Trainer.PLAYER),"uid":guard,"session":sid,"form":form,"settled":cave.expedition.get("boss_result",""),"rewarded":cave.expedition.get("boss_rewarded",false),"reason":caught.get("reason","")}

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	var cave:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="adventure":cave=c;break
	check(not cave.is_empty() and not player.is_empty(),"original Adventure cave and native avatar exist")
	if cave.is_empty() or player.is_empty():root.remove_child(game);game.free();result();return
	var mouth:Vector2i=w.pos(cave.portals[0].surface)
	check(stand(game,mouth) and game.mountain_portal(),"enter original cave via legal native portal")
	var goals:Array=cave.expedition.goals.duplicate(true)
	var visited:bool=true
	for cell in goals:
		if not travel(game,cave,w.pos(cell)):visited=false;break
	check(visited and cave.expedition.get("rewarded",false),"four actual paid cave stages grant only original one-time crystal")
	if not visited:root.remove_child(game);game.free();result();return
	var first_supply:int=w.Trainer.bag(w,w.Trainer.PLAYER).quantity("POKEBALL")
	var seen:Dictionary={};var all_rounds:bool=true
	for round_idx in range(X.ADVENTURE_CHIEFS.size()):
		if round_idx>0:
			check(surface_walk_to(game,mouth),"native paid surface walk returns for round %d"%(round_idx+1))
			check(game.mountain_portal() and player.has("underground"),"actual cave reentry after prior real capture")
			check(cave.expedition.get("adventure_rounds",[]).size()==round_idx and cave.expedition.get("boss_result","")=="caught","past chief's original ownership and paid result survive reentry")
			check(travel(game,cave,w.pos(goals[round_idx])),"physical original cave motor visits next chamber to release wild chief")
			var new_uid:String=str(cave.expedition.get("guardian",""))
			check(new_uid!="" and not seen.has(new_uid) and cave.expedition.get("boss_result","")=="" and cave.expedition.get("adventure_rounds",[]).size()==round_idx,"round %d has a distinct original wild UID, no pre-paid victory"%(round_idx+1))
			check(X.valid(cave),"wave transition retains canonical cave save rules")
			check(game.apply_snapshot(game.snapshot()),"round %d preparation survives real native snapshot"%(round_idx+1))
			w=game.ecology;player=game.native_avatar.body(game);cave=w.caves[cave.id]
			check(travel(game,cave,w.pos(cave.portals[0].inside)) and game.mountain_portal(),"paid return cave route exits to next original surface arena")
		else:
			check(travel(game,cave,w.pos(cave.portals[0].inside)) and game.mountain_portal(),"first chief appears at original surface exit")
		var capture:Dictionary=capture_live(game,cave)
		if not capture.get("ok",false):print("ADVENTURE_CHAIN_CAPTURE_DIAG ",JSON.stringify(capture))
		check(capture.get("ok",false) and capture.get("rewarded",false) and capture.get("settled","")=="caught","real native Max/capture/finite payout for round %d"%(round_idx+1))
		if not capture.get("ok",false):all_rounds=false;break
		seen[capture.uid]=true
		check(cave.expedition.get("adventure_rounds",[]).size()==round_idx+1 and cave.expedition.get("adventure_rounds",[])[round_idx].guardian==capture.uid,"round %d unique guardian and once-only receipt stored beside original cave"%(round_idx+1))
		check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity("DYNAMAXCANDYXL")==round_idx+2,"one limited XL candy per genuinely completed chief, plus initial crystal")
		check(game.apply_snapshot(game.snapshot()),"round %d capture result and paid bag persist in formal snapshot"%(round_idx+1))
		w=game.ecology;player=game.native_avatar.body(game);cave=w.caves[cave.id]
		check(w.Trainer.owned(w.animals[capture.uid],w.Trainer.PLAYER) and cave.expedition.get("adventure_rounds",[]).size()==round_idx+1,"old UID stays owned after reloading next stage")
	check(all_rounds and seen.size()==X.ADVENTURE_CHIEFS.size(),"three distinct, truly fought and caught original wild guardians")
	if all_rounds:
		check(surface_walk_to(game,mouth) and game.mountain_portal(),"fourth entry allowed after completing all finite bosses")
		check(travel(game,cave,w.pos(goals[2])),"returning to old visited chamber uses original motor")
		check(cave.expedition.get("adventure_rounds",[]).size()==3 and cave.expedition.get("boss_rewarded",false),"all completed encounters remain terminal, no fourth boss")
		check(travel(game,cave,w.pos(cave.portals[0].inside)) and game.mountain_portal(),"fourth time exiting original cave")
		game.native_avatar.sync_view(game)
		check(w.duel_of(player.uid)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("POKEBALL")==first_supply and X.valid(cave),"no repeat surface fight, no duplicated waypoint supplies or rewards")
		var completed:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
		check(game.apply_snapshot(game.snapshot()),"final three-stage campaign saved only in original cave journal")
		w=game.ecology;cave=w.caves[cave.id]
		check(cave.expedition.get("adventure_rounds",[]).size()==3 and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==completed,"reloaded completed Adventure remains finite")
	print("CAVE_ADVENTURE_CHAIN ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
