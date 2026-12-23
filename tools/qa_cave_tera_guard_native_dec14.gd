extends "res://tools/qa_cave_issued_uid_dec14.gd"
## Tera boss issuance is a NEW test, not the previous Dynamax 26/26 run.
## Only native production movement and actual snapshot; no fabricated fight.

func wide_tera(w)->Dictionary:
	for cave in w.caves.values():
		if X.mode(cave)=="tera" and cave.get("large_gallery_v1",false) and not X.destinations(cave).is_empty():return cave
	return {}

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var player:Dictionary=game.native_avatar.body(game)
	var c:Dictionary=wide_tera(w)
	check(not c.is_empty() and not player.is_empty(),"single original formal world contains a real 160px Terra mountain and original human")
	if c.is_empty():root.remove_child(game);game.free();result();return
	var clean:Dictionary=game.snapshot()
	var cave_id:String=c.id
	check(stand(game,w.pos(c.portals[0].surface)) and game.mountain_portal(),"original human crosses legitimate surface-to-cave portal")
	var goals:Array=c.expedition.goals.duplicate(true)
	check(travel(game,c,w.pos(goals[0])) and int(c.expedition.stage)==1,"physical first original Tera crystal issues ONE real canonical wild chief")
	var uid:String=str(c.expedition.get("guardian",""))
	check(uid!="" and w.animals.has(uid) and c.expedition.guardian_issued,"real official Terra boss UID is allocated in same canonical expedition")
	if uid=="":root.remove_child(game);game.free();result();return
	var boss:Dictionary=w.animals[uid]
	var arena:Dictionary=c.expedition.get("boss_cave_arena",{})
	if arena.is_empty() or c.expedition.get("boss_venue","")!="interior":print("TERA_GUARD_ARENA_DIAG ",JSON.stringify({"cave":c.id,"venue":c.expedition.get("boss_venue",""),"reason":c.expedition.get("boss_cave_arena_failure",""),"species":boss.species_id,"boss_cell":boss.cell,"goal":goals[0],"large_gallery":c.get("large_gallery_v1",false)}))
	check(c.expedition.get("boss_venue","")=="interior" and not arena.is_empty() and arena.get("scale",-1.0)==1.0 and arena.get("guardian","")==uid,"one original Tera chief selects valid 1.0x actual-body venue, not fake Dynamax scale")
	if arena.is_empty() or not boss.has("underground"):root.remove_child(game);game.free();result();return
	check(boss.species_id=="GEODUDE" and boss.underground.cave==cave_id and w.pos(boss.underground.cell)==w.pos(c.portals[0].inside) and not boss.has("dynamax_scale"),"original Geodude passed real Caves.enter and remains normal-size wild body with unchanged UID")
	check(w.recent_events("cave_entered").any(func(e):return e.uid==uid and e.data.get("cave","")==cave_id) and w.recent_events("cave_expedition_boss_entered").any(func(e):return e.uid==uid and e.data.get("site",[])==arena.site),"native original portal and arena issue receipts identify the SAME Tera chief UID")
	check(X.valid(c) and arena.route.front()==c.portals[0].inside and arena.route.back()==arena.site and arena.player_route.back()==arena.player_site,"actual 1x body/dual-route venue passes canonical cave journal validation")
	check(X.interior_hostile_preflight(w,player,c).get("reason","")=="not_at_stands" and not X.interior_hostile_preflight(w,player,c).get("ok",false),"read-only hostile admission rejects a distant player before any fake combat")
	# Wild physiological needs are authoritative, not disabled for a boss.
	var old_hunger:float=boss.hunger
	boss.hunger=86.0
	var stationary:Array=boss.underground.cell.duplicate()
	check(w.Caves.update_expedition_guard(w,boss,c)=="needs" and boss.underground.cell==stationary and not c.expedition.get("boss_arena_arrived",false),"real wild hunger vetoes arena assignment instead of teleporting an immortal boss")
	boss.hunger=old_hunger
	var energy:float=boss.energy
	var previous_steps:int=w.totals.steps
	var ticks:int=0
	for i in range(17000):
		if boss.underground.has("motion"):
			w.advance_actor_motion(boss);ticks+=1
		else:
			var state:String=w.Caves.update_expedition_guard(w,boss,c)
			if state=="arrived" or state in ["route_blocked","space_changed","needs","inactive"]:break
	var arrive:String=w.Caves.update_expedition_guard(w,boss,c)
	if arrive!="arrived":print("TERA_GUARD_NATIVE_MOVE_DIAG ",JSON.stringify({"status":arrive,"uid":uid,"arena":arena.site,"cell":boss.get("underground",{}),"ticks":ticks,"energy":boss.energy,"reason":c.expedition.get("boss_cave_arena_failure","")}))
	check(arrive=="arrived" and w.pos(boss.underground.cell)==w.pos(arena.site) and ticks>0 and w.totals.steps>previous_steps and boss.energy<energy,"same chief travels through original adjacent cave motor steps, paying real energy, arrives at actual chosen arena")
	check(c.expedition.boss_arena_arrived and w.recent_events("cave_expedition_boss_arena_arrived").any(func(e):return e.uid==uid and e.data.get("cave","")==cave_id),"production cave tick records real arrived state exactly for original boss UID")
	var candidate:Dictionary=boss.duplicate(true)
	check(w.Caves.floor_clear(c,candidate,Vector2(w.pos(arena.site))*32.0) and w.Caves.combat_clear(w,candidate,Vector2(w.pos(arena.site))*32.0,Vector2(w.pos(arena.site))*32.0),"original actual-size Terra guardian passes native floor and neighbor body clearance")
	var reached:bool=travel(game,c,w.pos(arena.player_site))
	check(reached and w.pos(player.underground.cell)==w.pos(arena.player_site) and w.pos(boss.underground.cell)==w.pos(arena.site),"original human physically walks to recorded stand without moving wild boss UID")
	var allowed:Dictionary=X.interior_hostile_preflight(w,player,c)
	if allowed.get("reason","")!="core_group_gate":print("TERA_HOSTILE_PREFLIGHT_DIAG ",JSON.stringify(allowed))
	check(not allowed.get("ok",false) and allowed.get("physical",false) and allowed.get("reason","")=="core_group_gate" and allowed.get("guardian","")==uid and allowed.get("cave","")==cave_id,"physical same-cave hostile readiness is real, yet locked Combat group validator prevents illegal starting")
	check(w.Combat.get_script_constant_map().get("CAVE_HOSTILE_GROUP_READY",false)==false and w.duel_of(uid)=="" and w.duel_of(player.uid)=="" and not c.expedition.boss_started and c.expedition.boss_session=="","original core cave-group hostile gate stays disabled, no fabricated session or unauthorized battle")
	check(X.claim_boss(w,player,c)=="" and not c.expedition.boss_rewarded and c.expedition.boss_result=="","unproven wild battle cannot grant any victory or boss inventory reward")
	check(game.apply_snapshot(game.snapshot()),"native formal snapshot restores real cave stage and arrived Tera chief without fabricated combat receipt")
	w=game.ecology;player=game.native_avatar.body(game);c=w.caves[cave_id];boss=w.animals[uid]
	check(X.valid(c) and c.expedition.guardian==uid and c.expedition.boss_venue=="interior" and c.expedition.boss_arena_arrived and w.pos(boss.underground.cell)==w.pos(arena.site) and not boss.has("dynamax_scale"),"actual production load keeps exact UID, wild physiological body and cave arena position")
	check(X.interior_hostile_preflight(w,player,c).get("reason","")=="core_group_gate","after formal reload, actual enemy readiness retains physical proof without bypassing combat owner")
	# Pre-feature old Tera records must never get swept into new cave behavior.
	check(game.apply_snapshot(clean),"restore independent original formal state for legacy old-surface chief scenario")
	w=game.ecology;player=game.native_avatar.body(game);c=wide_tera(w)
	check(stand(game,w.pos(c.portals[0].surface)) and game.mountain_portal(),"old-surface Tera scenario still uses native legitimate entry")
	var at_mouth:Vector2i=w.pos(c.portals[0].surface)
	var legacy_uid:String="";var original:Vector2i=at_mouth
	for delta:Vector2i in [Vector2i(4,0),Vector2i(-4,0),Vector2i(0,4),Vector2i(0,-4),Vector2i(3,1),Vector2i(-3,1)]:
		var q:Vector2i=at_mouth+delta
		if not w.inside(q) or not w.walkable(q) or w.resource_at(q)!="":continue
		legacy_uid=w.spawn("GEODUDE",q,"MALE")
		if legacy_uid!="":original=q;break
	check(legacy_uid!="","old-format historical Terra chief remains real original surface UID")
	if legacy_uid!="":
		var past:Dictionary=c.expedition
		past.guardian=legacy_uid;past.guardian_issued=true;past.branch="direct";past.stage=1
		past.erase("boss_venue");past.erase("boss_cave_arena");past.erase("boss_cave_arena_failure")
		check(X.valid(c) and X.update_interior_guardian(w,c)=="surface" and w.pos(w.animals[legacy_uid].cell)==original and not w.animals[legacy_uid].has("underground"),"pre-feature old Tera chief is unchanged on surface; no silent conversion/migration")
		check(game.apply_snapshot(game.snapshot()),"production old-format Tera journal remains loadable without new venue fields")
		w=game.ecology;c=w.caves[c.id]
		check(X.valid(c) and c.expedition.guardian==legacy_uid and not c.expedition.has("boss_venue") and w.pos(w.animals[legacy_uid].cell)==original and not w.animals[legacy_uid].has("underground"),"cross-save legacy Tera guardian retains original UID and exact real surface cell")
	print("CAVE_TERA_GUARD_REAL_NATIVE ",count-failed,"/",count)
	root.remove_child(game);game.free();result()
