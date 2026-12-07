extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
var game
var path:="user://nextgen_formal_qa_"+str(Time.get_ticks_usec())+".json"
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; if_failed(ok,label)
	print("PASS " if ok else "FAIL ",label)
func if_failed(ok:bool,label:String)->void:
	if not ok: failures.append(label)
func norm(v:Variant)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game)
func stop()->void:
	root.remove_child(game); game.free()
func route_to(goal:Callable)->Array:
	var rec:Dictionary=game.get_map_data(game.map_id)
	var q:Array[Vector2i]=[game.cell]; var seen:Dictionary={game.cell:null}; var directions:Dictionary={}
	var i:=0
	while i<q.size():
		var p:=q[i]; i+=1
		if goal.call(p):
			var out:Array=[]
			while seen[p]!=null: out.push_front(directions[p]); p=seen[p]
			return [true,out]
		for d in [2,4,6,8]:
			var next:Vector2i=p+game.STEPS[d]
			if seen.has(next) or not game.can_walk(rec,p,d): continue
			if game.map_id!=game.FOREST_ID and not game._door_at(next,1).is_empty(): continue
			seen[next]=p; directions[next]=d; q.append(next)
	return [false,[]]
func follow(route:Array)->bool:
	if not route[0]: return false
	for d in route[1]:
		if not game.request_step(d,false): return false
	return true
func capture(name:String)->void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check(im!=null and im.save_png(ProjectSettings.globalize_path("res://"+name+".png"))==OK,"GPU "+name)
func run()->void:
	# A genuine legacy position-only record. No existing player files touched.
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify({"schema":1,"map":2033,"cell":[13,31],"direction":2})); f.close()
	var before_file:=FileAccess.get_sha256(path)
	start(); await process_frame
	check(game.map_id==2033 and game.ecology.animals.size()==8 and game.snapshot().schema==2,"legacy main save migrates once with new ecology")
	check(FileAccess.get_sha256(path)==before_file and game.autosave_store.revision==1,"legacy file preserved, new unified slot")
	var rec:Dictionary=game.get_map_data(2033)
	var route:=route_to(func(p):
		var target:Dictionary=game.edge_target(rec,p,4)
		return not target.is_empty() and target.map==game.ROAD_ID and p.x==0)
	check(follow(route) and game.request_step(4,false) and game.map_id==2076,"actual walk from Pallet Town into Route 1")
	check(follow(route_to(func(p):return p==game.ROAD_GATE)),"actual passage to original grass gate")
	var road_record:Dictionary=game.get_map_data(2076); var grass:=false
	for z in range(int(road_record.spec.layers)):
		if game.attribute(road_record.spec.terrain_tags,game.tile_id_at(road_record,game.cell,z))==2: grass=true
	check(grass,"portal is on original grass not invented map")
	await capture("nextgen_formal_gate")
	var owner=game.ecology
	check(game.interact() and game.map_id==game.FOREST_ID,"Z enters forest from actual route")
	check(game.ecology==owner and game.ecology_view.world==owner and not game.ecology_view.save_enabled and not game.ecology_view.simulation_enabled,"formal forest uses same owner, no second clock or writer")
	check(game.camera.is_current() and game.player.get_parent()==game.ecology_view.actor_layer,"original player and camera in ecology scene")
	check(game.save_queue.drain(),"unified asynchronous save drains")
	var state:Dictionary=game.snapshot()
	stop(); start(); await process_frame
	check(game.map_id==game.FOREST_ID and norm(game.snapshot())==norm(state),"restart inside forest preserves whole state exactly")
	# Reach an actual animal; observe via the same UI as the real game.
	var route_to_actor:=route_to(func(p):
		for a in game.ecology.animals.values():
			if a.alive and game.ecology.distance(p,game.ecology.pos(a.cell))<=3: return true
		return false)
	check(follow(route_to_actor) and game.interact() and game.ecology.animals.has(game.ecology_view.selected),"walk to and inspect real living individual")
	await capture("nextgen_formal_observer")
	game.ecology_view.hud_canvas.hide(); game.ecology_clock_enabled=true
	var initial_minute:int=game.ecology.minute
	await create_timer(2.6).timeout
	check(game.ecology.minute>=initial_minute+15 and game.ecology_view.world==game.ecology,"real engine clock advances visible ecology")
	await capture("nextgen_formal_life")
	game.ecology_clock_enabled=false
	check(follow(route_to(func(p):
		return p.x==Model.SEAM_X-1 and not game.edge_target(game.get_map_data(game.map_id),p,6).is_empty())),"walk to physical sector seam")
	var seam:Vector2i=game.cell; owner=game.ecology
	check(game.request_step(6,false) and game.map_id==game.POND_ID and game.cell==seam+Vector2i.RIGHT,"one-cell step enters distinct eastern map")
	check(game.ecology==owner and game.ecology_view.render_region==Model.region_rect(game.POND_ID),"eastern renderer uses only own region and same state")
	check(game.ecology_view.actors.keys().all(func(id):return game.ecology_view.render_region.has_point(game.ecology.pos(game.ecology.animals[id].cell))),"visible nodes belong to current map")
	await capture("nextgen_formal_pond")
	check(game.save_queue.drain(),"eastern map saved")
	var eastern:Dictionary=game.snapshot(); stop(); start(); await process_frame
	check(game.map_id==game.POND_ID and norm(game.snapshot())==norm(eastern),"eastern map and whole ecosystem reload")
	check(game.request_step(4,false) and game.map_id==game.FOREST_ID and game.cell==seam,"reciprocal physical sector seam")
	check(follow(route_to(func(p):return p==game.FOREST_GATE)) and game.interact() and game.map_id==2076,"walk back to route through reciprocal gate")
	var away_minute:int=game.ecology.minute
	var prior_ids:Array=game.ecology.animals.keys()
	game.ecology_clock_enabled=true; await create_timer(1.75).timeout; game.ecology_clock_enabled=false
	check(game.ecology.minute>=away_minute+10 and game.ecology_view==null,"offscreen forest advances on main clock")
	var saved:Dictionary=game.snapshot(); check(game.save_queue.drain(),"offscreen snapshot saved")
	stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(saved),"route reload preserves offscreen ecology and player position")
	check(game.interact() and game.map_id==game.FOREST_ID and game.ecology.animals.keys()==prior_ids,"reenter keeps unique identities, no reseed")
	var damaged:Dictionary=game.snapshot(); damaged.ecology.animals[prior_ids[0]].hp=-10
	var good:Dictionary=game.snapshot()
	check(not game.apply_snapshot(damaged) and norm(game.snapshot())==norm(good),"invalid ecology snapshot cannot mutate current world")
	var gate:Vector2i=game.FOREST_GATE
	check(game.ecology.walkable(gate) and not game.can_walk(game.get_map_data(game.FOREST_ID),Vector2i(35,23),6),"forest collision uses real water mask")
	check(game.save_queue.drain(),"last unified commit")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ECOLOGY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
