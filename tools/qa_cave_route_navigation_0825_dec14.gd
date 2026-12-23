extends "res://tools/qa_cave_expeditions_dec13.gd"
# Navigation and biological guardian duty; no fake enemy session or reward.
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var hero:Dictionary=g.native_avatar.body(g)
	var baseline:Dictionary=g.snapshot()
	var side_cave:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)!="" and not X.short_branch(c,X.destinations(c)).is_empty():side_cave=c;break
	check(not side_cave.is_empty(),"real branch cave")
	if not side_cave.is_empty():
		check(stand(g,w.pos(side_cave.portals[0].surface)) and g.mountain_portal(),"actual branch cave portal")
		var side_marks:Array=X.route_markers(side_cave)
		check(side_marks.size()==2 and side_marks[0].kind=="goal" and side_marks[1].kind=="branch" and side_marks[0].cell!=side_marks[1].cell,"both genuine routes advertised")
		check(travel(g,side_cave,w.pos(side_marks[1].cell)),"actual side branch traversal")
		check(side_cave.expedition.branch=="short" and X.route_markers(side_cave).size()==1,"choice removes competing marker")
		check(g.apply_snapshot(baseline),"isolated second real cave scenario")
		w=g.ecology;hero=g.native_avatar.body(g)
	var cave:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax" and c.get("large_gallery_v1",false):cave=c;break
	check(not cave.is_empty(),"real wide cave")
	if cave.is_empty():result();return
	check(stand(g,w.pos(cave.portals[0].surface)) and g.mountain_portal(),"actual native portal")
	var marks:Array=X.route_markers(cave)
	check(not marks.is_empty() and marks[0].kind=="goal","genuine next waypoint advertised")
	var goal:Vector2i=w.pos(marks[0].cell)
	var route:Array=w.Caves.actor_path(w,cave,hero,w.pos(hero.underground.cell),goal)
	check(route.size()>2,"native path exists")
	if route.size()<3:result();return
	var near:Vector2i=w.pos(route[route.size()-2])
	check(travel(g,cave,near),"actual walk to route marker")
	g.orbit_center();g.camera.force_update_scroll();await process_frame
	g.cave_view.sync(0.0);g.sync_native_orbit_depth()
	check(is_instance_valid(g.cave_view.expedition_light) and g.cave_view.expedition_light.enabled,"visible original main crystal")
	check(g.cave_view.marker_tint(cave,"branch")!=g.cave_view.marker_tint(cave,"goal"),"distinct side-route marker tint")
	if not DisplayServer.get_name()=="headless":await capture("cave_navigation_branch_0825_dec14")
	check(travel(g,cave,goal),"native walk to first waypoint")
	check(cave.expedition.stage==1 and X.route_markers(cave).size()==1 and X.route_markers(cave)[0].kind=="goal","first choice retires alternate marker, preserves next route")
	var uid:String=cave.expedition.get("guardian","")
	check(uid!="" and w.animals.has(uid) and cave.expedition.get("boss_venue","")=="interior","actual issued underground guardian")
	if uid=="" or not w.animals.has(uid) or cave.expedition.get("boss_venue","")!="interior":result();return
	var boss:Dictionary=w.animals[uid]
	check(X.description(cave,w.pos(hero.underground.cell)).contains("1/2"),"guardian does not hide incomplete route guidance")
	var arena:Dictionary=cave.expedition.boss_cave_arena
	for t in range(16000):
		if not boss.underground.has("motion"):break
		w.advance_actor_motion(boss)
	# Actual normal biological decision, with no player movement.
	boss.hunger=15;boss.thirst=15;boss.sleep_pressure=0
	w.Caves.tick_actor(w,boss)
	check(cave.expedition.get("boss_arena_arrived",false) and w.pos(boss.underground.cell)==w.pos(arena.site),"normal biology marks actual same-UID arrival")
	var steps:int=w.totals.steps
	for i in range(3):w.Caves.tick_actor(w,boss)
	check(not boss.underground.has("motion") and w.totals.steps==steps and w.pos(boss.underground.cell)==w.pos(arena.site),"rested guardian holds legal floor without render-frame movement")
	check(w.recent_events("cave_expedition_boss_arena_arrived").filter(func(e):return e.uid==uid).size()==1,"arrival event not duplicated")
	boss.thirst=90
	w.Caves.tick_actor(w,boss)
	check(not cave.expedition.get("boss_arena_arrived",false),"urgent natural need clears readiness")
	check(boss.uid==uid and w.animals.has(uid),"no despawn or clone for urgent needs")
	# Let the native need route progress before the player traverses the next leg.
	for t in range(16000):
		if not boss.get("underground",{}).has("motion"):break
		w.advance_actor_motion(boss)
	# The pending crystal is still the same original waypoint. Do not fake reward.
	var final_goal:Vector2i=w.pos(cave.expedition.goals.back())
	hero.energy=11.0
	check(travel(g,cave,final_goal),"native remaining expedition leg")
	check(cave.expedition.stage==cave.expedition.goals.size() and not cave.expedition.rewarded,"low-energy core stays unpaid")
	check(X.route_markers(cave)==[{"kind":"core","cell":cave.expedition.goals.back()}],"unclaimed core remains a visible goal")
	g.orbit_center();g.camera.force_update_scroll();await process_frame
	g.cave_view.sync(0.0);g.sync_native_orbit_depth()
	check(is_instance_valid(g.cave_view.expedition_light) and g.cave_view.expedition_light.enabled and g.cave_view.expedition_light.color==g.cave_view.marker_tint(cave,"core"),"native core glow retained after last discovery")
	if not DisplayServer.get_name()=="headless":await capture("cave_navigation_unpaid_core_0825_dec14")
	check(g.apply_snapshot(g.snapshot()),"native snapshot with pending core and living guardian")
	w=g.ecology;cave=w.caves[cave.id];hero=g.native_avatar.body(g)
	check(X.reward_pending(cave,hero),"pending core cell compares actual tile after JSON restore")
	hero.energy=95.0
	check(X.visit(w,hero)!="" and cave.expedition.rewarded,"actual paid native core collection")
	var next:Array=X.route_markers(cave)
	check(next.size()==1 and next[0].kind=="arena" and w.pos(next[0].cell)==w.pos(arena.player_site),"only after collection guide toward actual original arena")
	check(cave.expedition.guardian==uid and X.valid(cave),"same canonical guardian, valid cave record")
	check(g.apply_snapshot(g.snapshot()),"actual navigation state survives snapshot")
	print("CAVE_ROUTE_NAVIGATION_NEW ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
