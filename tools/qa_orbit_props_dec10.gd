extends "res://tools/qa_building_orbit_dec10.gd"
const Surface=preload("res://runtime/ecology/ecology_region_surface.gd")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
	check(p.x>=0,"real clear furniture site")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER);var keys:=["TABLE","BED","CHAIR","GENERATOR","PIPE","MAT"]
	for key in keys:bag.add("ECO_BUILD_"+key,2)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var placed:Array=[]
	for i in range(keys.size()):
		var at:=p+Vector2i(i%3,2*(i/3));var r:=install(g,keys[i],at,at+Vector2i.DOWN)
		check(not r.is_empty(),"native paid placement "+keys[i]);if not r.is_empty():placed.append(r)
	if placed.size()!=keys.size():result();return
	stand(g,p+Vector2i(1,1));g.orbit_capture(true);g.orbit_set_pose(0.43,0.76);g.ecology_view.sync_actors(false);await process_frame
	var before:Dictionary=w.snapshot();var depth=g.native_orbit_depth
	for i in range(4):
		g.orbit_set_pose(0.43+i*PI/2.0,0.76);g.sync_native_orbit_depth();await process_frame
		var ok:=true
		for r in placed:
			var n:=volume(g,r)
			if n==null:ok=false;continue
			var submitted:Array=depth.proxies.values().filter(func(f):return f.source==n or is_instance_valid(f.source) and f.source.get_parent()==n)
			ok=ok and submitted.size()>0 and submitted.all(func(f):return f.texture!=null and f.vertices.size()>=3)
		check(ok,"shared geometry for six real furnishings at angle "+str(i))
		await shot("shared_props_dec10_"+str(i))
	check(w.snapshot()==before,"visual geometry does not mutate native building state")
	var area:=Rect2i(p-Vector2i.ONE*2,Vector2i.ONE*8)
	var payload:=Surface.capture(w,Surface.rect_data(area));var strip:=Surface.new();g.ecology_view.add_child(strip)
	check(strip.initialize(g.ecology_view,payload,Vector2(224,0),Vector2.ONE),"read-only preview initializes real building and body records")
	strip.pose(g.orbit_yaw,g.orbit_pitch)
	check(strip.structures.size()>=placed.size() and strip.bodies.any(func(r):return r.id==g.native_avatar.uid),"nonempty preview has placed structure IDs and actual human UID")
	g.native_orbit_depth.sync({"fixture":strip});var remote_ok:=true
	for row in strip.structures:
		var n:Node2D=row.node.get_node_or_null("BuildingVolume")
		if n!=null:remote_ok=remote_ok and depth.proxies.values().any(func(f):return f.source==n or is_instance_valid(f.source) and f.source.get_parent()==n)
	check(remote_ok and strip.bodies.all(func(r):return depth.proxies.has(r.node.get_instance_id())),"remote buildings and real bodies use same depth renderer")
	strip.free();g.sync_native_orbit_depth()
	print("SHARED_PROPS_RESULT ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
