extends "res://tools/qa_formal_buildings_dec09.gd"
## Formal scene, real caves and paid native cave motor. Autosave disabled.
const X=preload("res://runtime/ecology/ecology_cave_expeditions.gd")
func travel(g,c:Dictionary,target:Vector2i)->bool:
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var route:Array=w.Caves.path(c,w.pos(a.underground.cell),target,w.Caves.required_width(a))
	if route.is_empty():return false
	for i in range(1,route.size()):
		var step:Vector2i=w.pos(route[i])
		w.Caves.request_move(w,a,step)
		for tick in range(700):
			if not a.underground.has("motion"):break
			w.Caves.advance(w,a)
		g.native_avatar.sync_view(g)
		if w.pos(a.underground.cell)!=step:return false
	return true
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	check(w!=null and w.initialized and not a.is_empty(),"real formal world and native human")
	if w==null or a.is_empty():root.remove_child(g);g.free();result();return
	var sites:Dictionary={}
	for c in w.caves.values():
		var m:String=X.mode(c)
		if m!="" and not sites.has(m):sites[m]=c
	check(sites.has("dynamax") and sites.has("tera") and sites.has("adventure"),"three destinations drawn from real Kanto mountain topology")
	var ready:=0
	for m in sites:
		var c:Dictionary=sites[m]
		var goals:Array=X.destinations(c)
		var route_ok:bool=not goals.is_empty()
		for goal in goals:
			route_ok=route_ok and not w.Caves.path(c,w.pos(c.portals[0].inside),w.pos(goal),32.0).is_empty()
		check(route_ok and goals.size()==int(X.GOAL_COUNT[m]),m+" reachable nonvirtual expedition stops")
		if route_ok:ready+=1
	if not sites.has("dynamax") or ready<3:root.remove_child(g);g.free();result();return
	var c:Dictionary=sites.dynamax
	var entrance:Vector2i=w.pos(c.portals[0].surface)
	check(stand(g,entrance),"controlled legal surface approach to actual portal")
	check(g.mountain_portal() and a.get("underground",{}).get("cave","")==c.id,"formal Z portal uses native cave entry")
	if a.get("underground",{}).get("cave","")!=c.id:root.remove_child(g);g.free();result();return
	check(c.has("expedition") and X.valid(c),"native discovery creates validated canonical cave route")
	var initial:int=c.expedition.stage
	var starting_energy:float=a.energy
	var goals:Array=c.expedition.goals.duplicate(true)
	check(not X.visit(w,a).contains("已抵达") and int(c.expedition.stage)==initial,"no progress remotely from entrance")
	var first_route:Array=w.Caves.path(c,w.pos(a.underground.cell),w.pos(goals[0]),w.Caves.required_width(a))
	if first_route.size()>=3:
		check(travel(g,c,w.pos(first_route[first_route.size()-2])),"native avatar walks to crystal viewing range")
		g.orbit_center();g.camera.force_update_scroll();await process_frame
		g.cave_view.sync(0.0);g.sync_native_orbit_depth()
		check(is_instance_valid(g.cave_view.expedition_light) and g.cave_view.expedition_light.enabled,"visible crystal uses bounded native cave light")
		check(g.message_label.text.contains("约1格"),"player hint tracks actual walked distance, not entrance position")
		await capture("cave_expeditions_active_dec13")
	var all_walked:=true
	for target in goals:
		var goal:Vector2i=w.pos(target)
		# No teleport: this is the paid adjacent-edge cave motor.
		if not travel(g,c,goal):all_walked=false;break
		if not all_walked:break
	check(all_walked and int(c.expedition.stage)==goals.size(),"all expedition markers require real paid cave walking")
	check(c.expedition.finished>=0 and a.energy<starting_energy and X.description(c,w.pos(a.underground.cell)).contains("已采集"),"finite stamina, persistent clear state and player text")
	var after_candy:RefCounted=w.Trainer.bag(w,w.Trainer.PLAYER)
	check(c.expedition.get("rewarded",false) and after_candy!=null and after_candy.quantity("DYNAMAXCANDY")==2,"actual one-time Dynamax Candy delivered to original player bag")
	check(c.expedition.get("guardian_issued",false) and c.expedition.get("guardian","")!="" and w.animals.has(c.expedition.guardian) and not w.animals[c.expedition.guardian].has("underground") and w.distance(w.pos(w.animals[c.expedition.guardian].cell),w.pos(c.portals[0].surface))>=3,"native wild guardian materialized beside cave without sealing exit")
	check(X.valid(c),"completed cave remains structurally valid")
	var receipt_count:=0
	for e in w.events:
		if e.kind=="cave_expedition_complete" and e.uid==a.uid:receipt_count+=1
	check(receipt_count==1 and X.visit(w,a)=="","one-time completion receipt, no repeat rewards")
	var snap:Dictionary=g.snapshot()
	check(g.apply_snapshot(snap),"formal in-memory native snapshot accepts expedition")
	if g.ecology!=null:
		check(g.ecology.caves[c.id].expedition.stage==goals.size(),"completed expedition survives true native restore")
	# Complete the two other categories in the SAME formal in-memory scene.
	for m in ["tera","adventure"]:
		w=g.ecology;a=g.native_avatar.body(g)
		var here:Dictionary=w.caves.get(a.underground.cave,{})
		check(travel(g,here,w.pos(here.portals[0].inside)),m+" return journey uses cave motor")
		check(g.mountain_portal() and not a.has("underground"),m+" native cave exit")
		var boss_sid:String=w.duel_of(a.uid)
		check(boss_sid!="" and here.expedition.get("boss_started",false),m+" real native boss confrontation starts on cave exit")
		if boss_sid!="":
			check(w.duels[boss_sid].get("hostile",false) and here.expedition.guardian in w.duels[boss_sid].ids,m+" original hostile battle session owns wild cave guardian")
			if m=="tera":
				g.ecology_view.sync_actors()
				await capture("cave_expedition_boss_dec13")
			w.Combat.finish(w,boss_sid,"interrupted")
			if w.biology_pending():w.advance_biology()
			g.native_avatar.sync_view(g)
		c=w.caves[sites[m].id]
		check(stand(g,w.pos(c.portals[0].surface)),m+" legal surface entrance pose")
		var entered:bool=g.mountain_portal()
		if not entered or a.get("underground",{}).get("cave","")!=c.id:
			print("CAVE_REENTRY_DIAG ",JSON.stringify({"kind":m,"entered":entered,"actual":a.get("underground",{}),"busy":g.busy,"fighting":g.native_avatar.fighting(),"biology":w.biology_pending(),"at":g.cell,"player":a.cell,"map":g.map_id,"portal":w.Caves.portal_at(w,g.cell,true),"surface_ready":w.Caves.surface_ready(w,a),"energy":a.energy,"status":a.status,"rt_pos":a.has("rt_position"),"rt_walk":a.has("rt_walk"),"direct":w.Realtime.Command.directly_controlled(w,a)}))
		check(entered and a.get("underground",{}).get("cave","")==c.id,m+" actual native cave entry")
		if not a.has("underground"):break
		var initial_energy:float=a.energy
		var completed:=true
		for target in c.expedition.goals:
			if not travel(g,c,w.pos(target)):completed=false;break
		# Live world drains its biological boundary before committing inventory.
		if w.biology_pending():w.advance_biology()
		g.native_avatar.sync_view(g)
		check(completed and c.expedition.stage==X.GOAL_COUNT[m] and X.valid(c),m+" complete via real physical exploration")
		check(a.energy<initial_energy,m+" paid native travel energy")
		var bag:RefCounted=w.Trainer.bag(w,w.Trainer.PLAYER)
		if m=="tera":
			check(c.expedition.get("rewarded",false) and bag.quantity("TERAORB")==1 and bag.quantity("ROCKTERASHARD")==3,"real reusable Tera Orb and three finite crystal shards")
			check(preload("res://runtime/ecology/ecology_special_battle.gd").has_orb(w,w.Trainer.PLAYER),"native Tera combat recognizes the legitimately earned Orb")
		else:check(c.expedition.get("rewarded",false) and bag.quantity("DYNAMAXCANDYXL")==1 and bag.quantity("DRAGONTERASHARD")==2,"rare native adventure reward in player bag")
		var before_repeat:Dictionary=bag.snapshot()
		check(X.visit(w,a)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).snapshot()==before_repeat,"finite cave resource cannot be claimed a second time")
		check(g.apply_snapshot(g.snapshot()),m+" formal journal restore validity")
	await capture("cave_expeditions_dec13")
	print("CAVE_EXPEDITIONS_REAL_SCENE ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
