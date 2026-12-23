extends "res://tools/qa_cave_expeditions_dec13.gd"
## Production-scene-only acceptance. This test never persists a user journal.
const Special=preload("res://runtime/ecology/ecology_special_battle.gd")
func real_guardian_engage(game,cave:Dictionary)->String:
	var w=game.ecology
	var player:Dictionary=game.native_avatar.body(game)
	var guard:String=str(cave.expedition.get("guardian",""))
	if guard=="" or not w.animals.has(guard):return ""
	var b:Dictionary=w.animals[guard]
	# The only progress mechanism is the original Motor.advance_walk,
	# with swept collisions, native stamina and real cell-entry receipts.
	for tick in range(9000):
		var sid:String=w.duel_of(player.uid)
		if sid!="":return sid
		if b.has("rt_walk"):w.Motor.advance_walk(w,b,3)
		if not b.has("rt_walk") or tick%25==0:game.native_avatar.sync_view(game)
	return ""
func real_capture_approach(game,guard:String)->bool:
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	var target:Dictionary=w.animals[guard]
	for attempt in range(3):
		if w.Trainer.capture_reason(w,w.Trainer.PLAYER,w.pos(player.cell),target)=="":return true
		var delta:Vector2i=w.pos(target.cell)-w.pos(player.cell)
		var choices:Array=[Vector2i(0,signi(delta.y)),Vector2i(signi(delta.x),0)]
		var started:bool=false
		for d:Vector2i in choices:
			if d==Vector2i.ZERO:continue
			if w.Realtime.Command.direct_step(w,player.uid,d):started=true;break
		if not started:return false
		var sid:String=w.duel_of(player.uid)
		if sid=="":return false
		var session:Dictionary=w.duels[sid]
		for tick in range(600):
			var motor:Dictionary=session.rt.motors[player.uid]
			if not motor.has("direct_motion"):break
			w.Realtime.Command.drive_direct(w,session,player,motor,1.0/60.0)
		game.native_avatar.sync_view(game)
	return w.Trainer.capture_reason(w,w.Trainer.PLAYER,w.pos(player.cell),target)==""
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	check(w!=null and w.initialized and not player.is_empty(),"real formal scene and original player")
	if player.is_empty():root.remove_child(game);game.free();result();return
	var sites:Dictionary={}
	for cave in w.caves.values():
		var kind:String=X.mode(cave)
		if kind in ["dynamax","adventure"] and not sites.has(kind):sites[kind]=cave
	check(sites.has("dynamax") and sites.has("adventure"),"original Kanto caves provide both actual modes")
	if not sites.has("dynamax") or not sites.has("adventure"):root.remove_child(game);game.free();result();return
	var successes:int=0;var failures:int=0
	for kind in ["dynamax","adventure"]:
		var cave:Dictionary=w.caves[sites[kind].id]
		check(stand(game,w.pos(cave.portals[0].surface)) and game.mountain_portal(),"%s authentic entrance"%kind)
		cave=w.caves[sites[kind].id]
		var all_walked:bool=true
		for destination in cave.expedition.goals:
			if not travel(game,cave,w.pos(destination)):all_walked=false;break
		check(all_walked and cave.expedition.get("rewarded",false),"%s original paid cave exploration"%kind)
		if not all_walked:break
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		if kind=="dynamax":
			check(bag.quantity("DYNAMAXBANDS")==1 and cave.expedition.get("band_granted",false),"first real Max crystal gives exactly one usable native Dynamax Band")
			check(game.apply_snapshot(game.snapshot()),"actual finite band and cave grant flag persist")
			w=game.ecology;player=game.native_avatar.body(game);cave=w.caves[cave.id]
		else:
			check(bag.quantity("DYNAMAXBANDS")==1 and not cave.expedition.get("band_granted",false),"Adventure does not duplicate previously earned Band")
		check(travel(game,cave,w.pos(cave.portals[0].inside)) and game.mountain_portal(),"%s exits via authentic paid cave motor"%kind)
		var sid:String=real_guardian_engage(game,cave)
		check(sid!="" and w.duels.has(sid) and cave.expedition.get("boss_session","")==sid,"%s original hostile duel exists before wild Max activation"%kind)
		if sid=="":break
		var guard:String=str(cave.expedition.guardian)
		var actor:Dictionary=w.animals[guard]
		var form:Dictionary=Special.state(w,actor)
		var scale:float=float(form.get("scale",0.0))
		var activated:bool=form.get("kind","")=="dynamax" and scale in Special.SCALE_OPTIONS and is_equal_approx(float(actor.get("dynamax_scale",1.0)),scale)
		if activated:
			successes+=1
			check(cave.expedition.get("boss_max_scale",0.0)==scale and cave.expedition.get("boss_max_failure","")=="","%s live native Max has 1.5-3.0x collision-approved body"%kind)
			if kind=="dynamax":
				var origin_events:Array=w.recent_events("cave_expedition_guardian").filter(func(e):return e.uid==guard and e.data.get("cave","")==cave.id)
				var route_events:Array=w.recent_events("cave_expedition_boss_ground_found").filter(func(e):return e.uid==guard and e.data.get("cave","")==cave.id)
				var origin_cell:Array=origin_events.back().data.surface if not origin_events.is_empty() else []
				var route:Dictionary=route_events.back().data if not route_events.is_empty() else {}
				var moved:bool=not origin_events.is_empty() and not route_events.is_empty() and origin_cell!=actor.cell and route.get("route",[]).size()>0
				if not moved:print("MAX_GROUND_PROOF_DIAG ",JSON.stringify({"original":origin_cell,"current":actor.cell,"route":route}))
				check(moved,"same wild Onix actually walks an original paid route, changes cell without teleporting")
			print("MAX_GUARDIAN_SPACE ",kind," accepted_scale=",scale," guardian=",guard)
			check(w.recent_events("cave_expedition_boss_max").any(func(e):return e.uid==guard and e.data.get("session","")==sid and is_equal_approx(float(e.data.get("scale",0.0)),scale)),"%s actual session and scale have native activation receipt"%kind)
		else:
			failures+=1
			check(cave.expedition.get("boss_max_scale",-1.0)==0.0 and cave.expedition.get("boss_max_failure","")=="no_space","%s physical geometry refuses Max with exact no_space reason"%kind)
			print("MAX_GUARDIAN_SPACE ",kind," refused=",cave.expedition.get("boss_max_failure","")," guardian=",guard)
			check(w.recent_events("cave_expedition_boss_form_rejected").any(func(e):return e.uid==guard and e.data.get("session","")==sid and e.data.get("kind","")=="dynamax"),"%s failed geometry has explicit original-session receipt"%kind)
		check(game.apply_snapshot(game.snapshot()),"%s native session form or failure status persists after formal restore"%kind)
		w=game.ecology;player=game.native_avatar.body(game);cave=w.caves[cave.id];actor=w.animals[guard]
		check((Special.state(w,actor).get("kind","")=="dynamax")==activated and is_equal_approx(float(cave.expedition.get("boss_max_scale",0.0)),scale if activated else 0.0),"%s restored active combat body and Max proof agree"%kind)
		w.Combat.finish(w,sid,"interrupted")
		game.native_avatar.sync_view(game)
		check(cave.expedition.get("boss_result","")=="" and not cave.expedition.get("boss_rewarded",false) and not cave.expedition.get("boss_started",false),"%s interrupted Max never grants false victory rewards"%kind)
		var before_retry:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
		check(X.challenge(w,player,cave)=="" and before_retry==w.Trainer.bag(w,w.Trainer.PLAYER).snapshot(),"%s retreat cannot bypass cooldown or duplicate rewards"%kind)
		check(game.apply_snapshot(game.snapshot()),"%s interrupted Max cooldown and guardian survive real snapshot"%kind)
		w=game.ecology;player=game.native_avatar.body(game);cave=w.caves[cave.id];actor=w.animals[guard]
		for minute_step in range(X.RETRY_MINUTES):
			w.tick()
			for budget_step in range(1200):
				if not w.biology_pending():break
				w.advance_biology()
		check(w.minute>=int(cave.expedition.boss_retry_at),"%s cooldown passes using actual ecology minutes"%kind)
		game.native_avatar.sync_view(game)
		var retry_sid:String=real_guardian_engage(game,cave)
		check(retry_sid!="" and retry_sid!=sid and cave.expedition.guardian==guard and cave.expedition.boss_attempts==2,"%s original wild guardian is reencountered after retreat"%kind)
		if retry_sid=="":break
		var retry_form:Dictionary=Special.state(w,actor)
		check(cave.expedition.get("boss_session","")==retry_sid and w.duels.has(retry_sid) and guard in w.duels[retry_sid].ids,"%s retry is a new real native hostile session"%kind)
		check(retry_form.get("kind","")=="dynamax" or cave.expedition.get("boss_max_failure","")!="","%s retry makes actual native Max attempt or records refusal"%kind)
		check(real_capture_approach(game,guard),"%s approach uses paid native realtime direct motion and original capture range"%kind)
		var inventory=w.Trainer.bag(w,w.Trainer.PLAYER)
		check(inventory.add("MASTERBALL"),"%s one real imported capture item for test"%kind)
		w.trainers[w.Trainer.PLAYER].bag=inventory.snapshot()
		# The production TrainerBallFlight uses these very same three native
		# stages and default settle_throw(..., legacy_dodge=false): real 3D
		# trajectory collision already accounts for dodging. Legacy synchronous
		# Trainer.throw_ball adds a separate random dodge and is NOT the UI path.
		var token:Dictionary=w.Trainer.begin_throw(w,w.Trainer.PLAYER,w.pos(player.cell),guard,"MASTERBALL")
		var contact:Dictionary=w.Trainer.ball_contact(w,token,token.origin,token.aim) if token.get("ok",false) else {}
		var thrown:Dictionary=w.Trainer.settle_throw(w,token,contact.get("uid","")==guard) if token.get("ok",false) else token
		if not thrown.get("ok",false) or not thrown.get("caught",false):
			print("MAX_CAPTURE_DIAG ",kind," ",JSON.stringify({"result":thrown,"contact":contact,"reason":w.Trainer.capture_reason(w,w.Trainer.PLAYER,w.pos(player.cell),actor),"player":player.cell,"guardian":actor.cell,"form":Special.state(w,actor)}))
		check(thrown.get("ok",false) and thrown.get("caught",false) and w.Trainer.owned(actor,w.Trainer.PLAYER),"%s real trainer ball captures the same wild guardian"%kind)
		game.native_avatar.sync_view(game)
		var crystal_quantity:int=2 if kind=="dynamax" else 1
		var candy:String="DYNAMAXCANDY" if kind=="dynamax" else "DYNAMAXCANDYXL"
		check(cave.expedition.get("boss_result","")=="caught" and cave.expedition.get("boss_rewarded",false),"%s true capture settles exactly one boss victory"%kind)
		check(w.Trainer.bag(w,w.Trainer.PLAYER).quantity(candy)==crystal_quantity+1,"%s original finite crystal stock and capture reward both paid"%kind)
		var paid_inventory:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
		for repeat in range(3):game.native_avatar.sync_view(game)
		check(paid_inventory==w.Trainer.bag(w,w.Trainer.PLAYER).snapshot() and X.valid(cave),"%s capture cannot repeat candy or Band reward"%kind)
		check(game.apply_snapshot(game.snapshot()),"%s captured wild guardian and earned stock persist on actual formal snapshot"%kind)
		w=game.ecology;player=game.native_avatar.body(game);cave=w.caves[cave.id]
		check(cave.expedition.get("boss_result","")=="caught" and cave.expedition.get("boss_rewarded",false) and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==paid_inventory,"%s persisted capture outcome and native items preserved"%kind)
	print("CAVE_MAX_WILD actual_success=",successes," actual_no_space=",failures)
	print("CAVE_MAX_WILD ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
