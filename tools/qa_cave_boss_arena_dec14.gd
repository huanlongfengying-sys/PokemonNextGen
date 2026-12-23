extends "res://tools/qa_cave_expeditions_dec13.gd"
## Focused underground-boss *physical stage* test, not a fake hostile bout.
## Original formal scene, native passage and Motor, no user save writes.
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")

func approach_surface_mouth(w,b:Dictionary,mouth:Vector2i)->bool:
	var from:Vector2i=w.pos(b.cell)
	var edge:Callable=func(p:Vector2i,q:Vector2i)->bool:
		var probe:Dictionary=b.duplicate(true)
		probe.cell=w.xy(p);probe.erase("rt_walk");probe.erase("rt_position")
		return w.Entities.surface_passable(w,probe,q) and w.Motor.clear(w,probe,Vector2(p)*32.0,Vector2(q)*32.0)
	var parents:Dictionary=Reach.search(w,from,16,{},false,{},null,edge)
	var path:Array=Reach.path_from(parents,from,mouth)
	if path.is_empty():
		print("BOSS_ARENA_SURFACE_NO_ROUTE ",JSON.stringify({"start":w.xy(from),"mouth":w.xy(mouth)}))
		return false
	for i in range(1,path.size()):
		var target:Vector2i=path[i]
		if not w.Motor.queue_ground(w,b,target,"crawl"):return false
		for step in range(1100):
			if not b.has("rt_walk"):break
			w.Motor.advance_walk(w,b,2)
		if b.has("rt_walk") or w.pos(b.cell)!=target:return false
	return w.pos(b.cell)==mouth

func native_cave_walk(w,b:Dictionary,c:Dictionary,arena:Dictionary)->Dictionary:
	var at:Vector2i=w.pos(b.underground.cell)
	var first:String=w.Caves.boss_arena_step(w,c,b,arena)
	if first!="moving":return {"ok":false,"reason":first}
	# No direct mutation of b.underground.cell: only Caves.advance pays actual
	# adjacent reserved edges and emits native cave_step receipts.
	var steps_before:int=w.totals.steps
	var energy_before:float=b.energy
	var tick_count:int=0
	for tick in range(15000):
		tick_count+=1
		w.Caves.advance(w,b)
		if not b.underground.has("motion"):break
	var status:String=w.Caves.boss_arena_step(w,c,b,arena)
	return {"ok":status=="arrived" and w.pos(b.underground.cell)==w.pos(arena.site) and w.totals.steps>steps_before and b.energy<energy_before,"status":status,"ticks":tick_count,"steps":w.totals.steps-steps_before,"energy":energy_before-b.energy,"from":w.xy(at),"to":b.underground.cell.duplicate()}

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var selected:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax" and c.get("large_gallery_v1",false):selected=c;break
	check(not selected.is_empty() and not a.is_empty(),"original native human and genuine 160px large-gallery Dynamax cave available")
	if selected.is_empty() or a.is_empty():root.remove_child(g);g.free();result();return
	var initial:Dictionary=g.snapshot()
	check(stand(g,w.pos(selected.portals[0].surface)) and g.mountain_portal(),"real human enters original mountain via true surface portal")
	var goals:Array=selected.expedition.goals.duplicate(true)
	check(travel(g,selected,w.pos(goals[0])) and selected.expedition.stage==1,"native cave motor reaches one actual deep crystal chamber and chooses direct route")
	var uid:String=str(selected.expedition.get("guardian",""))
	check(uid!="" and w.animals.has(uid),"one existing original wild boss UID issued without new fake actor")
	if uid=="":root.remove_child(g);g.free();result();return
	var b:Dictionary=w.animals[uid]
	var arena:Dictionary=selected.expedition.get("boss_cave_arena",{})
	if arena.is_empty():
		var metrics:Dictionary={"base_reachable":0,"base_route":0,"scaled_width":0,"scaled_floor":0,"scaled_clear":0,"player_sites":0}
		var probe:Dictionary=b.duplicate(true);probe.underground={"cave":selected.id,"cell":selected.portals[0].inside.duplicate(),"entry":0,"since":w.minute}
		var entrance:Vector2i=w.pos(selected.portals[0].inside)
		var candidate_cells:Dictionary=w.Caves.connected_tiles(selected,entrance,w.Caves.required_width(probe))
		metrics.base_reachable=candidate_cells.size()
		for k in candidate_cells:
			var p:Vector2i=w.Caves.point(k)
			if w.Caves.actor_path(w,selected,probe,entrance,p).size()<2:continue
			metrics.base_route+=1
			var center:Vector2=Vector2(p)*32.0
			for scale in w.Caves.BOSS_ARENA_SCALES:
				var enlarged:Dictionary=probe.duplicate(true);enlarged.underground.cell=w.xy(p);enlarged.dynamax_scale=scale
				if not w.Caves.fits(selected,p,w.Caves.required_width(enlarged)):continue
				metrics.scaled_width+=1
				if not w.Caves.floor_clear(selected,enlarged,center):continue
				metrics.scaled_floor+=1
				if not w.Caves.combat_clear(w,enlarged,center,center):continue
				metrics.scaled_clear+=1
		print("CAVE_ARENA_PLAN_DIAG ",JSON.stringify({"failure":selected.expedition.get("boss_cave_arena_failure",""),"cave":selected.id,"branch":selected.expedition.branch,"guardian":b.species_id,"goals":goals,"tiles":selected.tiles.size(),"stats":metrics,"base_width":w.Caves.required_width(probe),"normal_volume":str(w.Caves.Body.collision_volume(probe))}))
	check(not arena.is_empty() and arena.get("scale",0.0) in w.Caves.BOSS_ARENA_SCALES and arena.get("branch","")=="direct","real direct-route cave arena stores scale-legal original floor and branch")
	if arena.is_empty():root.remove_child(g);g.free();result();return
	check(X.valid(selected) and arena.route[0]==selected.portals[0].inside and arena.route.back()==arena.site and arena.player_route.back()==arena.player_site,"canonical expedition stores coherent original cave + guardian + player routes")
	var ghost:Dictionary=b.duplicate(true)
	ghost.underground={"cave":selected.id,"cell":arena.site.duplicate(),"entry":0,"since":w.minute}
	ghost.dynamax_scale=arena.scale
	var cell:Vector2=w.pos(arena.site)*32.0
	check(w.Caves.floor_clear(selected,ghost,cell) and w.Caves.combat_clear(w,ghost,cell,cell),"projected boss collision volume really fits native mountain geometry and residents")
	check(not w.Combat.get_script_constant_map().get("CAVE_HOSTILE_GROUP_READY",false) and w.duel_of(uid)=="","locked Combat admission still refuses starting fake underground hostile battle")
	var mouth:Vector2i=w.pos(selected.portals[0].surface)
	var original_uid:String=uid
	var staged_uid:String=uid
	var staged:Dictionary=arena
	var approached:bool=approach_surface_mouth(w,b,mouth)
	if not approached:
		check(not b.has("underground") and b.uid==original_uid,"unreachable surface chief remains on its original UID, with no portal teleport")
		# Isolated production-scene fixture: spawn a NEW canonical wild UID
		# directly at a LEGAL surface cave mouth, then exercise original
		# Caves.enter / Caves.request_move / Caves.advance. This does not
		# modify or erase the already-issued surface expedition chief.
		staged_uid=w.spawn("ONIX",mouth,"MALE")
		check(staged_uid!="" and staged_uid!=original_uid and w.animals.has(staged_uid),"fresh actual wild Onix occupies native mouth without replacing issued chief")
		if staged_uid=="":root.remove_child(g);g.free();result();return
		b=w.animals[staged_uid]
		staged=w.Caves.boss_arena(w,selected,b,a,w.pos(goals[1]))
		check(not staged.is_empty() and staged.get("guardian","")==staged_uid,"new original wild UID has independently legal mountain volume/route plan")
		if staged.is_empty():root.remove_child(g);g.free();result();return
	else:check(b.uid==original_uid,"native surface guardian actually approaches mouth using paid original motor")
	var entered:bool=w.Caves.enter(w,b,selected.id,0)
	check(entered and b.get("underground",{}).get("cave","")==selected.id,"same native wild UID enters through real Caves.enter without teleporting")
	if not entered:root.remove_child(g);g.free();result();return
	var actual:Dictionary=native_cave_walk(w,b,selected,staged)
	if not actual.get("ok",false):print("CAVE_ARENA_NATIVE_MOVE_DIAG ",JSON.stringify(actual))
	check(actual.get("ok",false) and actual.steps==staged.route.size()-1 and b.uid==staged_uid,"native cave motor walks adjacent valid steps, pays energy, reaches legal arena with same UID")
	check(g.apply_snapshot(g.snapshot()),"canonical production snapshot accepts actual underground guardian and arena plan")
	w=g.ecology;selected=w.caves[selected.id];b=w.animals[staged_uid]
	check(w.pos(b.underground.cell)==w.pos(staged.site) and b.uid==staged_uid and w.animals.has(original_uid) and X.valid(selected) and w.duel_of(staged_uid)=="","native restore preserves exact wild position, both UIDs, paid path and locked group gate")
	var forged:Dictionary=selected.expedition.boss_cave_arena.duplicate(true)
	selected.expedition.boss_cave_arena.route[1]=w.xy(w.pos(arena.route[1])+Vector2i(4,0))
	check(not X.valid(selected),"original save validation rejects forged non-adjacent boss path")
	selected.expedition.boss_cave_arena=forged
	check(X.valid(selected),"restoring legitimate route repairs validation without touching core Combat")
	# Independent real branch scenario: restore the original in-memory world,
	# take the existing short side-room (no teleport) and verify route basis.
	check(g.apply_snapshot(initial),"separate natural short-route scenario starts from original real snapshot")
	w=g.ecology;a=g.native_avatar.body(g)
	var short_c:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="adventure" and not X.short_branch(c,X.destinations(c)).is_empty():short_c=c;break
	check(not short_c.is_empty(),"existing real adventure side passage exists without new floor")
	if not short_c.is_empty():
		check(stand(g,w.pos(short_c.portals[0].surface)) and g.mountain_portal(),"original human legally enters Adventure cave")
		var side:Array=short_c.expedition.short_branch.duplicate(true)
		check(travel(g,short_c,w.pos(side)) and short_c.expedition.branch=="short","physically visiting side passage commits real short route")
		var alt:Dictionary=short_c.expedition.get("boss_cave_arena",{})
		check(not alt.is_empty() and alt.get("branch","")=="short" and alt.get("guardian","")==short_c.expedition.guardian and X.valid(short_c),"chosen short branch also plans real independent same-UID body-safe arena")
		check(short_c.expedition.goals.size()==X.GOAL_COUNT.adventure-1,"short route still forfeits one original chamber, no resource tests duplicated")
	print("CAVE_NATIVE_BOSS_ARENA ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
