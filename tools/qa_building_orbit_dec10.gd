extends "res://tools/qa_building_vertical_dec10.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const V=preload("res://runtime/ecology/ecology_building_orbit.gd")
func volume(g,r:Dictionary)->Node2D:
	if r.is_empty() or not g.ecology_view.plants.has(r.id):return null
	return g.ecology_view.plants[r.id].get_parent().get_node_or_null("BuildingVolume")
func shot(name:String)->void:
	await process_frame;await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://qa_reports/"+name+".png")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual()
	var p:=site(g)
	check(p.x>=0,"clear formal building site")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER)
	for key in ["WALL","ROOF","FLOOR","DOOR","STAIRS","PLATFORM","RAMP","LADDER"]:bag.add("ECO_BUILD_"+key,3)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var wall:=install(g,"WALL",p,p+Vector2i.DOWN)
	var door:=install(g,"DOOR",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var roof:=install(g,"ROOF",p+Vector2i.DOWN,p+Vector2i(1,1))
	var floor:=install(g,"FLOOR",p+Vector2i.DOWN,p+Vector2i(1,1))
	var stairs:=install(g,"STAIRS",p+Vector2i(0,2),p+Vector2i(0,3))
	var deck:=install(g,"PLATFORM",p+Vector2i(1,2),p+Vector2i(1,3))
	var ramp:=install(g,"RAMP",p+Vector2i(2,2),p+Vector2i(2,3))
	var ladder:=install(g,"LADDER",p+Vector2i(3,2),p+Vector2i(3,3))
	var structures:=[wall,door,roof,stairs,deck,ramp,ladder]
	check(structures.all(func(r):return not r.is_empty()) and not floor.is_empty(),"paid native construction of house and elevated chain")
	if structures.any(func(r):return r.is_empty()):result();return
	stand(g,p+Vector2i(1,1));g.orbit_capture(true);g.orbit_set_pose(0.29,0.74);g.ecology_view.sync_actors(false)
	await process_frame;await process_frame
	check(structures.all(func(r):return is_instance_valid(volume(g,r))),"real textured multi-face nodes in production view")
	if structures.any(func(r):return not is_instance_valid(volume(g,r))):result();return
	var before:Dictionary=w.snapshot();var signatures:Dictionary={}
	for i in range(8):
		g.orbit_set_pose(float(i)*TAU/8.0+0.21,0.74);await process_frame
		var all_ok:=true
		for r in structures:
			var node:=volume(g,r);V.project_faces(w,node);var old_key:Variant=node.get_meta("geometry_key")
			var visible_faces:=0;var signs:Array=[]
			for face:Polygon2D in node.get_children():
				if not face.visible:continue
				visible_faces+=1;signs.append(face.get_meta("normal"))
				var src:Array=face.get_meta("world_face")
				for j in range(src.size()):
					var z:Vector3=src[j];var expected:=H.plane_project(w,Vector2(z.x,z.y))-Vector2(0,z.z+16)
					all_ok=all_ok and face.polygon[j].distance_to(expected)<0.001
				all_ok=all_ok and face.texture!=null
			all_ok=all_ok and visible_faces>=2
			if signatures.has(r.id):all_ok=all_ok and signatures[r.id].key==old_key
			else:signatures[r.id]={"key":old_key,"faces":[]}
			if r.id==wall.id and signs not in signatures[r.id].faces:signatures[r.id].faces.append(signs)
		check(all_ok,"all structural faces rotate, cull and retain cached geometry angle "+str(i))
		if i in [0,2,4,6]:await shot("building_orbit_volume_dec10_"+str(i))
	check(signatures[wall.id].faces.size()>=4,"wall exposes different world faces on opposite sides")
	check(w.snapshot()==before,"camera rotation does not change building ledger")
	var wall_node:=volume(g,wall);var roof_node:=volume(g,roof);var deck_node:=volume(g,deck)
	check(wall_node.get_children().any(func(f):return f.get_meta("world_face").any(func(z):return z.z==V.ROOF_LEVEL)),"wall top aligns with roof elevation")
	check(roof_node.get_children().any(func(f):return f.get_meta("world_face").all(func(z):return z.z==V.ROOF_LEVEL)),"roof is elevated horizontal plane")
	check(deck_node.get_children().any(func(f):return f.get_meta("world_face").all(func(z):return z.z==32.0)),"walkable deck top at native support height")
	check(stand(g,p+Vector2i.DOWN),"native player enters roofed floor")
	g.ecology_view.refresh_roof_visibility(g.cell);check(is_equal_approx(volume(g,roof).modulate.a,0.22),"roof cutaway reveals actual interior")
	await shot("building_orbit_interior_dec10")
	check(stand(g,p+Vector2i(1,1)),"ground doorway approach")
	check(not w.walkable(w.pos(door.cell)),"closed door retains physical blockage")
	check(g.building_action(door,"door"),"actual door operation")
	g.refresh_building(door.id)
	check(w.walkable(w.pos(door.cell)) and volume(g,door)!=null,"open door no collision and updated geometry")
	check(stand(g,p+Vector2i(0,3)),"stairs ground approach")
	var a:Dictionary=g.native_avatar.body(g)
	check(g.building_action(stairs,"deck") and a.has("rt_space"),"native ascent queued")
	if a.has("rt_space"):
		var high:float=await travel(g,a)
		check(a.attached==stairs.id and high>32.0,"physical ascent completes")
		check(g.native_avatar.step_input(g,Vector2i.RIGHT),"native upstairs step")
		await travel(g,a)
		check(a.attached==deck.id and w.Motor.point3(w,a).z>32.0,"native body on upper deck")
		g.orbit_set_pose(2.12,0.72);await shot("building_orbit_upper_dec10")
		check(g.native_avatar.step_input(g,Vector2i.RIGHT),"native upper ramp step");await travel(g,a)
		check(g.native_avatar.step_input(g,Vector2i.DOWN),"native ramp descent");await travel(g,a)
		check(a.attached=="" and w.Motor.point3(w,a).z==0.0,"returns to ground")
	check(stand(g,p+Vector2i(1,3)),"lower deck approach")
	check(g.native_avatar.step_input(g,Vector2i.UP),"native lower deck entry")
	for i in range(6000):
		if not a.has("rt_walk"):break
		w.Motor.advance_walk(w,a)
	g.native_avatar.sync_view(g)
	check(a.attached=="" and w.pos(a.cell)==w.pos(deck.cell) and w.Motor.point3(w,a).z==0.0,"walk beneath deck without ascending")
	await shot("building_orbit_under_dec10")
	check(clone(w)!=null,"canonical building and actor restore")
	print("BUILDING_ORBIT_RESULT ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
