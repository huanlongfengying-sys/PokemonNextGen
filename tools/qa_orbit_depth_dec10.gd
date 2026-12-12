extends "res://tools/qa_building_orbit_dec10.gd"
## Actual production GPU comparison. No replacement textures, fake
## collision, persistent save or alternate gameplay scene.
func sample(g,actor:Node2D,faces:Array,mode:int)->Image:
	var d=g.native_orbit_depth
	for row in d.proxies.values():
		row.node.visible=(row.source==actor and mode!=1) or (row.source in faces and mode!=2)
	await process_frame;await RenderingServer.frame_post_draw
	return d.buffer.get_texture().get_image()
func compare(both:Image,wall:Image,body:Image)->Dictionary:
	var overlap:=0;var wall_wins:=0;var body_wins:=0
	for y in range(both.get_height()):
		for x in range(both.get_width()):
			var a:=wall.get_pixel(x,y);var b:=body.get_pixel(x,y)
			if a.a<0.95 or b.a<0.95 or absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)<0.12:continue
			var c:=both.get_pixel(x,y);overlap+=1
			var dw:=absf(a.r-c.r)+absf(a.g-c.g)+absf(a.b-c.b)
			var db:=absf(b.r-c.r)+absf(b.g-c.g)+absf(b.b-c.b)
			if dw<0.035:wall_wins+=1
			if db<0.035:body_wins+=1
	return {"overlap":overlap,"wall":wall_wins,"body":body_wins}
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
	check(p.x>=0,"actual native wall site")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_WALL",3);w.trainers[T.PLAYER].bag=bag.snapshot()
	var wall:=install(g,"WALL",p+Vector2i.DOWN,p+Vector2i(1,1))
	check(not wall.is_empty() and stand(g,p),"paid native wall and real character behind it")
	if wall.is_empty():result();return
	g.orbit_capture(true);g.orbit_set_pose(0.0,0.74);g.ecology_view.sync_actors(false)
	await process_frame;await RenderingServer.frame_post_draw
	var depth=g.native_orbit_depth
	check(is_instance_valid(depth) and depth.active and depth.buffer.own_world_3d and depth.camera.projection==Camera3D.PROJECTION_ORTHOGONAL,"native 3D viewport and orthographic GPU depth camera in formal scene")
	if not is_instance_valid(depth) or not depth.active:result();return
	# Isolate individual GPU proxies; native batching has its own paired GPU test.
	depth.batch_enabled=false;g.sync_native_orbit_depth()
	var a:Dictionary=g.native_avatar.body(g);var actor:Sprite2D=g.ecology_view.actors[a.uid].get_node("Sprite")
	check(depth.proxies.has(actor.get_instance_id()) and actor.visibility_layer==depth.MASK and (root.canvas_cull_mask&depth.MASK)==0,"live source sprite uses native depth without duplicate canvas draw")
	var before:Dictionary=w.snapshot()
	g.set_process(false)
	for i in range(2):
		g.orbit_set_pose(float(i)*PI,0.74);g.sync_native_orbit_depth()
		var faces:Array=volume(g,wall).get_children().filter(func(f):return depth.proxies.has(f.get_instance_id()))
		check(faces.size()>=2,"native wall surfaces submitted at angle "+str(i))
		var both:=await sample(g,actor,faces,0);var wall_only:=await sample(g,actor,faces,1);var actor_only:=await sample(g,actor,faces,2)
		var receipt:=compare(both,wall_only,actor_only)
		print("DEPTH_GPU_PIXEL_RECEIPT ",i," ",JSON.stringify(receipt))
		var winner:int=receipt.wall if i==0 else receipt.body
		check(receipt.overlap>=20 and winner>=receipt.overlap*0.7,"real opaque pixels obey camera-relative depth at angle "+str(i))
		# Query the exact same isolated pair and pixel centers as the GPU
		# captures. Compare a distributed set, including opaque outlines.
		for row in depth.proxies.values():row.node.visible=row.source==actor or row.source in faces
		var matched:=0;var tested:=0
		for y in range(both.get_height()/2-80,both.get_height()/2+40,3):
			for x in range(both.get_width()/2-40,both.get_width()/2+40,3):
				var wc:=wall_only.get_pixel(x,y);var ac:=actor_only.get_pixel(x,y);var bc:=both.get_pixel(x,y)
				if wc.a<0.95 or ac.a<0.95 or absf(wc.r-ac.r)+absf(wc.g-ac.g)+absf(wc.b-ac.b)<0.12:continue
				var hit:Dictionary=depth.pick(Vector2(x,y));var expected_wall:=bc.is_equal_approx(wc)
				if not expected_wall and not bc.is_equal_approx(ac):continue
				tested+=1;matched+=int(hit.get("resource","")==wall.id if expected_wall else hit.get("actor","")==a.uid)
		print("DEPTH_PICK_RECEIPT ",i," ",matched,"/",tested)
		check(tested>=10 and matched==tested,"pixel-backed picking follows same frontmost geometry at angle "+str(i))
		both.save_png("res://qa_reports/native_depth_overlap_dec10_"+str(i)+".png")
		g.sync_native_orbit_depth()
	check(w.snapshot()==before,"GPU depth and orbit do not mutate canonical simulation")
	g.set_process(true);await process_frame;await shot("native_depth_formal_dec10")
	print("NATIVE_DEPTH_RESULT ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
