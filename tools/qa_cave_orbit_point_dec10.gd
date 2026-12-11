extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g);var choice:Dictionary={}
	w.minute=720;g.refresh_climate_visual()
	for c in w.caves.values():
		if c.kind!="mountain":continue
		for e in c.portals:
			if not e.open or e.get("aquatic",false) or e.width<w.Caves.required_width(a) or w.Caves.occupied(w,c.id,w.pos(e.inside)):continue
			if not stand(g,w.pos(e.surface)):continue
			var moved:=false
			for d in [Vector2(6,3),Vector2(-6,3),Vector2(3,-6),Vector2(-3,-6)]:
				if not w.Motor.queue_ground_point(w,a,w.Motor.point(a)+d):continue
				for k in range(1000):
					if not a.has("rt_walk"):break
					w.Motor.advance_walk(w,a)
				moved=a.has("rt_position");break
			if not moved:continue
			g.native_avatar.sync_view(g)
			var before:float=a.energy
			if not g.mountain_portal():continue
			check(a.has("rt_walk") and not g.orbit_grid_intent.is_empty(),"portal queues paid grid alignment instead of teleport")
			for k in range(1000):
				if not a.has("rt_walk"):break
				w.Motor.advance_walk(w,a)
			g.native_avatar.sync_view(g);g.orbit_pump_grid_intent()
			check(a.energy<before and g.orbit_grid_intent.is_empty(),"grid alignment pays energy and consumes intent")
			if a.has("underground"):choice=e;break
		if not choice.is_empty():break
	check(not choice.is_empty() and a.has("underground"),"native human enters real cave portal")
	if not a.has("underground"):result();return
	g.input_enabled=true;g.orbit_capture(true)
	var start:Vector2=w.Motor.point(a);var heading:=Vector2.ZERO
	for i in range(32):
		var d:=Vector2.RIGHT.rotated(float(i)*TAU/32.0+0.11)
		if w.Caves.combat_clear(w,a,start,start+d*16.0):heading=d;break
	check(heading!=Vector2.ZERO,"legal continuous cave heading")
	if heading==Vector2.ZERO:result();return
	g.orbit_set_pose(PI/2.0-heading.angle(),0.77)
	var energy:float=a.energy
	check(g.orbit_walk(Vector2.DOWN) and a.underground.has("point_goal"),"screen-relative point job admitted")
	if not a.underground.has("point_goal"):result();return
	var target:Vector2=w.Motor.unpack(a.underground.point_goal)
	check(target.distance_to(start+heading*16.0)<0.001,"exact noncardinal input target")
	var error:=0.0
	for i in range(6000):
		if not a.underground.has("point_goal"):break
		w.Caves.advance(w,a)
		if i%8==0:
			g.native_avatar.sync_view(g);g.orbit_set_pose(g.orbit_yaw+0.02,0.77);await process_frame
			error=maxf(error,g.player.get_global_transform_with_canvas().origin.distance_to(root.get_visible_rect().size*0.5))
	g.native_avatar.sync_view(g)
	check(not g.busy and w.Motor.point(a).distance_to(target)<0.001,"actual paid cave motion completes at exact point")
	check(a.energy<energy and error<0.01,"energy cost and centered moving camera")
	for i in range(30):w.Caves.advance(w,a)
	check(w.Motor.point(a).distance_to(target)<0.001,"idle player does not snap to tile center")
	var snap:Dictionary=g.snapshot();var uid:String=a.uid
	check(g.apply_snapshot(snap),"formal cave snapshot accepted")
	w=g.ecology;a=w.animals[uid]
	check(w.Motor.point(a).distance_to(target)<0.001,"restored exact cave position")
	await process_frame;g.sync_native_orbit_depth()
	if DisplayServer.get_name()!="headless":
		var depth=g.native_orbit_depth
		check(is_instance_valid(depth) and depth.active and depth.underground and is_instance_valid(g.cave_view.depth_terrain),"same native depth renderer owns cave surfaces")
		if is_instance_valid(depth) and is_instance_valid(g.cave_view.depth_terrain):
			check(g.cave_view.depth_terrain.triangles>0 and depth.proxies.has(g.cave_view.actors[uid].get_node("Sprite").get_instance_id()),"cave wall triangles and human sprite submitted together")
	await capture("cave_orbit_point_dec10")
	print("CAVE_POINT_RESULT ",count-failed,"/",count," center_error=",error)
	root.remove_child(g);g.free();result()
