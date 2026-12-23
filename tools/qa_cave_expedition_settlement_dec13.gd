extends "res://tools/qa_cave_expeditions_dec13.gd"
## One true formal scene; no persistent user save. Exercises original combat,
## paid cave walking, real ball contact, canonical trainer bag and restore.
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	check(w!=null and w.initialized and not a.is_empty(),"real formal scene and player avatar")
	if a.is_empty():root.remove_child(g);g.free();result();return
	var sites:Dictionary={}
	for cave in w.caves.values():
		var mode:String=X.mode(cave)
		if mode!="" and not sites.has(mode):sites[mode]=cave
	check(sites.has("tera") and sites.has("dynamax"),"real Tera and Dynamax mountain sites")
	if not sites.has("tera") or not sites.has("dynamax"):root.remove_child(g);g.free();result();return
	var c:Dictionary=sites.tera
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"native physical entrance to Tera cave")
	var walked:=true
	for goal in c.expedition.goals:
		if not travel(g,c,w.pos(goal)):walked=false;break
	check(walked and c.expedition.rewarded,"paid complete cave traverse and legitimate crystal reward")
	check(travel(g,c,w.pos(c.portals[0].inside)) and g.mountain_portal(),"native cave exit engages guardian")
	var sid:String=w.duel_of(a.uid)
	check(sid!="" and c.expedition.get("boss_session","")==sid and c.expedition.get("boss_attempts",0)==1,"first real hostile session stored by canonical cave")
	if sid=="":root.remove_child(g);g.free();result();return
	check(g.apply_snapshot(g.snapshot()),"active native boss session persists through formal restore")
	w=g.ecology;a=g.native_avatar.body(g);c=w.caves[sites.tera.id];sid=w.duel_of(a.uid)
	check(sid==c.expedition.boss_session and w.duels.has(sid),"restored boss session still owns both original actors")
	var before_boss:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
	w.Combat.finish(w,sid,"interrupted")
	g.native_avatar.sync_view(g)
	check(c.expedition.get("boss_result","")=="" and not c.expedition.boss_started and c.expedition.get("boss_session","")=="" and not c.expedition.get("boss_rewarded",false),"interrupted original battle gives no fabricated victory")
	check(w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==before_boss and X.challenge(w,a,c)=="","no duplicate reward or instant forced battle on retreat")
	check(X.valid(c) and g.apply_snapshot(g.snapshot()),"failed retreat and cooldown survive canonical formal restore")
	w=g.ecology;a=g.native_avatar.body(g);c=w.caves[sites.tera.id]
	# Two complete native ecology minutes, not an artificial test clock stamp.
	for minute_step in range(X.RETRY_MINUTES):
		w.tick()
		for slice_step in range(1200):
			if not w.biology_pending():break
			w.advance_biology()
	check(w.minute>=c.expedition.boss_retry_at,"natural world clock releases temporary retry cooldown")
	g.native_avatar.sync_view(g)
	var retry_sid:String=w.duel_of(a.uid)
	if retry_sid=="":
		var guardian_actor:Dictionary=w.animals.get(c.expedition.guardian,{})
		print("CAVE_RETRY_DIAG ",JSON.stringify({"player":a.get("cell",[]),"guardian":guardian_actor.get("cell",[]),"hero_hp":a.hp,"guard_hp":guardian_actor.get("hp",-1),"hero_energy":a.energy,"guard_energy":guardian_actor.get("energy",0),"guard_custody":guardian_actor.get("custody",""),"guard_activity":guardian_actor.get("activity",""),"guard_status":guardian_actor.get("status",""),"guard_attached":guardian_actor.get("attached",""),"guard_underground":guardian_actor.has("underground"),"guard_grounded":w.Defense.grounded(guardian_actor) if not guardian_actor.is_empty() else false,"guard_mobile":w.Profiles.mobile(guardian_actor) if not guardian_actor.is_empty() else false,"guard_supported":w.Realtime.supported(guardian_actor) if not guardian_actor.is_empty() else false,"guard_human_hostile":w.get_meta("human_hostile_uid",""),"guard_dependent":w.Birds.dependent(guardian_actor) if not guardian_actor.is_empty() else false,"guard_water":w.Realtime.AirSkill.Water.submerged(guardian_actor) if not guardian_actor.is_empty() else false,"can_see":w.Realtime.connected_pair(w,a,guardian_actor) if not guardian_actor.is_empty() else false,"direct":w.Realtime.Command.directly_controlled(w,a),"is_ready":w.Realtime.Group.live_member(w,a),"guard_ready":w.Realtime.Group.live_member(w,guardian_actor) if not guardian_actor.is_empty() else false,"boss":c.expedition,"biology":w.biology_pending()}))
	check(retry_sid!="" and retry_sid!=sid and c.expedition.get("boss_attempts",0)==2,"after failed retreat player reencounters same native guardian")
	if retry_sid!="":
		check(c.expedition.guardian in w.duels[retry_sid].ids and w.duels[retry_sid].get("hostile",false),"retry uses unchanged canonical opponent and hostile battle")
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		check(bag.add("MASTERBALL"),"fixture stocks one real imported Master Ball")
		w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
		var thrown:Dictionary=w.Trainer.throw_ball(w,w.Trainer.PLAYER,w.pos(a.cell),c.expedition.guardian,"MASTERBALL")
		check(thrown.get("ok",false) and thrown.get("caught",false),"original paid ball flight contacts wild guardian and captures")
		g.native_avatar.sync_view(g)
		check(c.expedition.get("boss_result","")=="caught" and not c.expedition.get("boss_started",false),"capture receipt settles actual encounter once")
		var boss_type:String=str(c.expedition.get("boss_tera_type",""))
		var actual_shard:String=boss_type+"TERASHARD"
		var expected_shards:int=2+(3 if boss_type=="ROCK" else 0)
		check(c.expedition.get("boss_rewarded",false) and boss_type!="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(actual_shard)==expected_shards,"capture pays exactly one native wild guardian matching-type shard reward")
		var once:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
		for n in range(3):g.native_avatar.sync_view(g)
		check(once==w.Trainer.bag(w,w.Trainer.PLAYER).snapshot() and X.valid(c),"capture cannot duplicate boss reward on repeated view sync")
		var forged_cave:Dictionary=c.duplicate(true)
		forged_cave.expedition.boss_result=""
		check(not X.valid(forged_cave),"saved paid boss reward cannot coexist with an unproved result")
		check(g.apply_snapshot(g.snapshot()) and g.ecology.caves[c.id].expedition.get("boss_result","")=="caught","captured boss and awarded stock restore in actual formal snapshot")
	await capture("cave_expedition_settlement_dec13")
	root.remove_child(g);g.free()
	var duel_game=load("res://runtime/formal_ecology.tscn").instantiate()
	duel_game.autosave_enabled=false;duel_game.ecology_clock_enabled=false;duel_game.input_enabled=false
	root.add_child(duel_game);await process_frame
	w=duel_game.ecology;a=duel_game.native_avatar.body(duel_game)
	c={}
	for candidate in w.caves.values():
		if X.mode(candidate)=="adventure":c=candidate;break
	check(not c.is_empty(),"actual Dynamax Adventure location for knockout acceptance")
	if c.is_empty():root.remove_child(duel_game);duel_game.free();result();return
	check(stand(duel_game,w.pos(c.portals[0].surface)) and duel_game.mountain_portal(),"adventure route starts through actual mountain mouth")
	walked=true
	for waypoint in c.expedition.goals:
		if not travel(duel_game,c,w.pos(waypoint)):walked=false;break
	check(walked and c.expedition.rewarded,"four paid adventure chambers and resource claim")
	check(travel(duel_game,c,w.pos(c.portals[0].inside)) and duel_game.mountain_portal(),"guardian joins true native realtime duel on exit")
	sid=w.duel_of(a.uid)
	check(sid!="" and c.expedition.boss_session==sid,"original hostile encounter records session before victory")
	if sid!="":
		var guard:String=c.expedition.guardian
		var b:Dictionary=w.animals[guard]
		# Dedicated trained-player acceptance fixture. The ordinary Level 10
		# avatar cannot reliably survive a Raticate's real Take Down; prove the
		# knockout route with canonical level-based stats, not fabricated hits.
		w.individual.update_level(a,45);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0;a.energy=100.0
		check(a.hp>36 and w.individual.stats(a).HP==a.hp,"trained human uses original level and HP progression")
		var attempts:=0
		var first_order:Dictionary=w.Realtime.Command.issue_direct(w,a.uid,"move","TACKLE",guard)
		check(first_order.get("ok",false),"native human physical command accepted against guardian")
		for tick_index in range(2400):
			if not w.duels.has(sid):break
			if tick_index>0 and tick_index%60==0:
				var order:Dictionary=w.Realtime.Command.issue_direct(w,a.uid,"move","TACKLE",guard)
				if order.get("ok",false):attempts+=1
			w.Realtime.fixed_step(w)
		var defeated:bool=not w.duels.has(sid) and b.hp<=0 and a.hp>0
		if not defeated:
			var battle_hits:Array=w.events.filter(func(e):return e.kind=="hit" and e.data.get("session","")==sid)
			var battle_ends:Array=w.events.filter(func(e):return e.kind=="group_conflict_ended" and e.data.get("session","")==sid)
			print("CAVE_VICTORY_DIAG ",JSON.stringify({"hero_hp":a.hp,"guardian_hp":b.hp,"hero_energy":a.energy,"guardian_energy":b.energy,"hero_cell":a.cell,"guardian_cell":b.cell,"hits":battle_hits.size(),"last_hit":battle_hits.back() if not battle_hits.is_empty() else {},"last_end":battle_ends.back() if not battle_ends.is_empty() else {},"orders_accepted":attempts,"session_alive":w.duels.has(sid),"session_rt":w.duels.get(sid,{}).get("rt",{}).get("ending",""),"serial":w.duels.get(sid,{}).get("turn",-1)}))
		check(defeated,"native hit/knockout physically defeats wild guardian")
		var stuffed=w.Trainer.bag(w,w.Trainer.PLAYER)
		var occupied:int=stuffed.quantity("DYNAMAXCANDYXL")
		check(stuffed.add("DYNAMAXCANDYXL",999-occupied),"in-memory original bag reaches legitimate finite item-stack capacity")
		w.trainers[w.Trainer.PLAYER].bag=stuffed.snapshot()
		duel_game.native_avatar.sync_view(duel_game)
		if c.expedition.get("boss_result","")!="won":
			var decisive:Array=w.events.filter(func(e):return e.kind in ["hit","group_conflict_ended"] and e.data.get("session","")==sid)
			print("CAVE_WIN_SETTLE_DIAG ",JSON.stringify({"boss":c.expedition,"guardian_hp":b.hp,"hero_hp":a.hp,"decisive":decisive.slice(-12)}))
		check(c.expedition.get("boss_result","")=="won" and not c.expedition.get("boss_rewarded",false) and w.Trainer.bag(w,w.Trainer.PLAYER).quantity("DYNAMAXCANDYXL")==999,"actual knockout settles while full inventory defers payment without losing reward")
		var cleared=w.Trainer.bag(w,w.Trainer.PLAYER)
		check(cleared.remove("DYNAMAXCANDYXL",999-occupied),"player legitimately frees original bag capacity")
		w.trainers[w.Trainer.PLAYER].bag=cleared.snapshot()
		duel_game.native_avatar.sync_view(duel_game)
		check(c.expedition.get("boss_rewarded",false),"unclaimed victory prize collected once after freeing native bag")
		var prize:Dictionary=w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()
		check(int(prize.get("DYNAMAXCANDYXL",0))==2,"adventure crystal plus guardian victory each pay one native XL candy")
		for rep in range(3):duel_game.native_avatar.sync_view(duel_game)
		check(prize==w.Trainer.bag(w,w.Trainer.PLAYER).snapshot() and X.valid(c),"knockout branch does not double-settle")
		check(duel_game.apply_snapshot(duel_game.snapshot()),"victory receipt and original bag survive real formal restore")
		check(duel_game.ecology.caves[c.id].expedition.get("boss_result","")=="won","victory remains terminal after reload")
	await capture("cave_expedition_victory_dec13")
	root.remove_child(duel_game);duel_game.free()
	var branch_game=load("res://runtime/formal_ecology.tscn").instantiate()
	branch_game.autosave_enabled=false;branch_game.ecology_clock_enabled=false;branch_game.input_enabled=false
	root.add_child(branch_game);await process_frame
	w=branch_game.ecology;a=branch_game.native_avatar.body(branch_game)
	var offered:Dictionary={}
	for cave in w.caves.values():
		if X.mode(cave)=="" or not stand(branch_game,w.pos(cave.portals[0].surface)):continue
		if not branch_game.mountain_portal():continue
		if not cave.expedition.get("short_branch",[]).is_empty():offered=cave;break
		branch_game.mountain_portal()
	check(not offered.is_empty(),"a real generated cave offers a disjoint short optional branch")
	if not offered.is_empty():
		var original_goals:int=offered.expedition.goals.size()
		var short_cell:Vector2i=w.pos(offered.expedition.short_branch)
		check(travel(branch_game,offered,short_cell),"choose shortcut by actually walking to its side alcove")
		check(offered.expedition.branch=="short" and offered.expedition.stage==1 and offered.expedition.goals.size()==original_goals-1 and X.valid(offered),"real shorter route skips exactly one deep site without teleports")
		var remaining:Array=offered.expedition.goals.duplicate(true)
		var all_reached:=true
		for idx in range(1,remaining.size()):
			if not travel(branch_game,offered,w.pos(remaining[idx])):all_reached=false;break
		check(all_reached and offered.expedition.rewarded and X.valid(offered),"shortcut awards only after physical completion")
		var shortcut_bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		var decreased:String="ROCKTERASHARD" if offered.expedition.mode=="tera" else "DYNAMAXCANDY" if offered.expedition.mode=="dynamax" else "DRAGONTERASHARD"
		check(shortcut_bag.quantity(decreased)==int(X.REWARDS[offered.expedition.mode][decreased])-1,"short route conserves travel but forfeits one finite resource")
		check(w.recent_events("cave_expedition_branch").any(func(e):return e.data.get("cave","")==offered.id and e.data.get("branch","")=="short"),"choice has real originating-cave receipt")
		check(branch_game.apply_snapshot(branch_game.snapshot()) and branch_game.ecology.caves[offered.id].expedition.branch=="short","shortcut choice persists in canonical formal snapshot")
	if not offered.is_empty():
		branch_game.orbit_center();branch_game.camera.force_update_scroll();await process_frame
		branch_game.cave_view.sync(0.0);branch_game.sync_native_orbit_depth()
	await capture("cave_expedition_branch_dec13")
	print("CAVE_EXPEDITION_SETTLEMENT ",count-failed,"/",count)
	root.remove_child(branch_game);branch_game.free();result()
