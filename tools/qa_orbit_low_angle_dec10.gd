extends "res://tools/qa_building_orbit_dec10.gd"
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
	check(p.x>=0,"native clear site")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER);bag.add("ECO_BUILD_WALL",2);bag.add("ECO_BUILD_FLOOR",2);w.trainers[T.PLAYER].bag=bag.snapshot()
	var wall:=install(g,"WALL",p+Vector2i.DOWN,p+Vector2i(1,1));var floor:=install(g,"FLOOR",p,p+Vector2i.RIGHT);stand(g,p)
	check(not wall.is_empty() and not floor.is_empty(),"native paid wall and floor")
	if wall.is_empty() or floor.is_empty():result();return
	g.orbit_capture(true);g.orbit_set_pose(0.0,1.0);await process_frame
	var before:Dictionary=w.snapshot();var max_center:=0.0;var max_inverse:=0.0
	for pitch in [1.0,0.70,0.35,0.20,0.12]:
		for yaw in [0.0,1.57,3.14,4.71]:
			g.orbit_set_pose(yaw,pitch);await process_frame;await RenderingServer.frame_post_draw
			max_center=maxf(max_center,g.player.get_global_transform_with_canvas().origin.distance_to(root.get_visible_rect().size*0.5))
			var raw:=Vector2(81.0,47.0);max_inverse=maxf(max_inverse,H.plane_unproject(w,H.plane_project(w,raw)).distance_to(raw))
			var d=g.native_orbit_depth
			check(is_equal_approx(H.view_pitch(w),pitch) and is_instance_valid(d) and d.active and d.camera.far>16000.0,"shared projection and depth at pitch %.2f yaw %.2f"%[pitch,yaw])
			var n:=volume(g,wall);V.project_faces(w,n);var aligned:bool=n.get_child_count()>0
			for f in n.get_children():
				if not f.visible:continue
				var points:Array=f.get_meta("world_face")
				for j in range(points.size()):
					var v:Vector3=points[j];var expected:=H.plane_project(w,Vector2(v.x,v.y))-Vector2(0,v.z+H.foot_offset(w))
					aligned=aligned and expected.distance_to(f.polygon[j])<0.001
			check(aligned,"building geometry remains aligned at low angle")
			if yaw==0.0 or pitch==0.12:await shot("orbit_low_dec10_"+str(pitch)+"_"+str(yaw))
	check(max_center<1.0 and max_inverse<0.001,"player remains centered and world inverse remains exact")
	check(w.snapshot()==before,"orbit does not change native world")
	# Isolate the injected input from physical desktop mouse movement.
	g.orbit_capture(true);g.orbit_set_pose(0.0,1.0);g.orbit_mouse_delta(Vector2(0,2000));g.orbit_flush_input()
	check(is_equal_approx(g.orbit_pitch,H.MIN_VIEW_PITCH),"mouse reaches near-horizontal limit")
	g.orbit_mouse_delta(Vector2(0,-2000));g.orbit_flush_input()
	check(is_equal_approx(g.orbit_pitch,1.0),"mouse returns to top down")
	var noon:Color=g.orbit_backdrop.color
	w.minute=0;g.refresh_climate_visual()
	check(noon.get_luminance()>g.orbit_backdrop.color.get_luminance()*2.0,"actual climate changes exposed sky between noon and midnight")
	w.minute=720;g.refresh_climate_visual()
	# Verify the real far terrain from a native eastern edge, not a flat
	# background painted to hide the end of the active region.
	var edge:=Vector2i(-1,-1)
	for y in range(w.map_height/2-20,w.map_height/2+20):
		for x in range(w.map_width-4,w.map_width-1):
			if stand(g,Vector2i(x,y)):edge=g.cell;break
		if edge.x>=0:break
	check(edge.x>=0,"actual eastern edge on native terrain")
	if edge.x>=0:
		g.orbit_set_pose(-PI/2.0,H.MIN_VIEW_PITCH);g.region_surface_tick(1.0)
		var id:=H.Atlas.key(H.Atlas.point(g.region_active)+Vector2i.RIGHT)
		check(g.region_surface_wanted.has(id),"near-horizontal inverse viewport requests the actual region ahead")
		var deadline:=Time.get_ticks_msec()+65000
		while Time.get_ticks_msec()<deadline:
			g.pump_region_background(0.25);await process_frame
			if g.region_surface_nodes.has(id) and g.region_surface_nodes[id].remaining.is_empty():break
		var strip:Node2D=g.region_surface_nodes.get(id)
		check(is_instance_valid(strip) and strip.remaining.is_empty() and strip.mesh.triangles>0,"real adjacent terrain reaches the near-horizontal viewport")
		if is_instance_valid(strip):
			await process_frame;await RenderingServer.frame_post_draw
			var d=g.native_orbit_depth;var im:Image=d.buffer.get_texture().get_image();var samples:=0;var filled:=0
			# Dense samples of the actual visible strip; retain the original
			# minimum sample count and 95% GPU opacity gate after culling.
			var seen_pixels:Dictionary={}
			for y in range(strip.render_region.position.y,strip.render_region.end.y):
				for x in range(strip.render_region.position.x+3,strip.render_region.end.x):
					var q:=Vector2i(x,y);var raw:Vector2=(Vector2(q)*32.0+Vector2(16,16))*strip.region_scale+strip.region_offset-Vector2(16,16)
					var at:Vector2=d.transform_to_screen*(H.plane_project(w,raw)+Vector2(16,16-H.display_height(strip.world,q)))
					var px:=Vector2i(at)
					if px.x<8 or px.y<8 or px.x>=im.get_width()-8 or px.y>=im.get_height()-8:continue
					if seen_pixels.has(px):continue
					seen_pixels[px]=true
					samples+=1;filled+=int(im.get_pixelv(px).a>0.9)
			print("LOW_ORBIT_FAR_PIXELS ",filled,"/",samples)
			check(samples>20 and float(filled)/samples>=0.95,"actual adjacent ground samples are opaque GPU pixels, not backdrop")
			await shot("orbit_low_far_final_dec11")
	print("LOW_ORBIT_RESULT ",count-failed,"/",count," center=",max_center," inverse=",max_inverse," min_degrees=",rad_to_deg(asin(H.MIN_VIEW_PITCH)))
	root.remove_child(g);g.free();result()
