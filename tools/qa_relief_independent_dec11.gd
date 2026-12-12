extends "res://tools/qa_building_orbit_dec10.gd"
const RS=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func fly_job(g,a:Dictionary,dest:Vector2i,band:int,air:bool,label:String)->bool:
	var w=g.ecology;var v=g.ecology_view;var target:Vector3=w.SpatialMotion.location(w,a,dest,band,air)
	if not w.Motor.queue_space(w,a,target,dest,band,air,"fly"):
		print("FLIGHT_REJECT ",label," from=",w.Motor.point3(w,a)," to=",target);return false
	var energy:float=a.energy;var samples:=0;var max_error:=0.0;var max_jump:=0.0;var previous:=H.project_body(w,a,w.Motor.point3(w,a))
	for i in range(3000):
		if not a.has("rt_space"):break
		w.Motor.advance_space(w,a)
		var at:Vector3=w.Motor.point3(w,a);var projected:=H.project_body(w,a,at)
		max_jump=maxf(max_jump,projected.distance_to(previous));previous=projected
		if i%12==0 or not a.has("rt_space"):
			v.sync_actors(false);v.animate_actors(0.0);g.sync_native_orbit_depth();await process_frame
			if v.actors.has(a.uid):
				var node:Node2D=v.actors[a.uid];var row:Dictionary=g.native_orbit_depth.proxies.get(node.get_node("Sprite").get_instance_id(),{})
				if not row.is_empty():
					var foot:Vector2=row.params.get("billboard_foot",Vector2.INF);max_error=maxf(max_error,foot.distance_to(projected));samples+=1
	var ok:bool=not a.has("rt_space") and w.pos(a.cell)==dest and w.SpatialMotion.airborne(a)==air and a.energy<energy
	print("FLIGHT_NATIVE ",label," completed=",ok," samples=",samples," projection_error=",max_error," max_projected_step=",max_jump," energy=",energy-a.energy)
	check(samples>0 and max_error<0.1,"actual moving flyer GPU foot matches motor: "+label)
	check(max_jump<16.0,"no discontinuous visual altitude jump: "+label)
	await shot("relief_independent_"+label+"_dec11")
	return ok
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var top:=Vector2i(147,14);var foot:=Vector2i(147,13)
	check(H.height(w,top)-H.height(w,foot)>H.MAX_WALK_RISE,"real native mountain cliff remains unwalkable")
	check(stand(g,foot+Vector2i(-2,0)) or stand(g,foot+Vector2i(2,0)),"player near native cliff")
	g.orbit_capture(true);g.orbit_set_pose(PI,0.35);await process_frame
	var uid:String=w.spawn("BUTTERFREE",foot,"FEMALE",false,[],true)
	check(not uid.is_empty(),"native flyer created through real admission")
	if not uid.is_empty():
		var a:Dictionary=w.animals[uid];var start:Vector2i=w.pos(a.cell);var heights:PackedByteArray=H.grid(w)
		print("FLIGHT_SITE ",start," cliff=",foot," summit=",top)
		g.ecology_view.refresh_actor_visibility();g.ecology_view.sync_actors(false)
		var took:bool=await fly_job(g,a,start,2,true,"takeoff");check(took,"paid actual takeoff")
		if took:
			var crossed:bool=await fly_job(g,a,top,2,true,"cross");check(crossed,"paid actual flight over cliff")
			if crossed:
				var landed:bool=await fly_job(g,a,top,0,false,"landing");check(landed,"paid actual landing on summit")
		check(H.grid(w)==heights,"flight does not alter canonical terrain")
	var edge:=Vector2i(-1,-1)
	for y in range(w.map_height/2-20,w.map_height/2+20):
		for x in range(w.map_width-4,w.map_width-1):
			if stand(g,Vector2i(x,y)):edge=g.cell;break
		if edge.x>=0:break
	check(edge.x>=0,"real eastern boundary")
	if edge.x>=0:
		g.region_terrain_prefetch_enabled=false;g.clear_region_surfaces();g.orbit_set_pose(-PI/2.0,0.12)
		var id:=H.Atlas.key(H.Atlas.point(g.region_active)+Vector2i.RIGHT);var started:=Time.get_ticks_msec();var first:=-1;var ready:=-1;var gpu_first:=-1
		g.frame_profile_enabled=true
		# Let the actual formal _process perform one upload, rather than
		# manually uploading and then uploading again in that same frame.
		await RenderingServer.frame_post_draw
		var initial_tick:=ceili(float(g.frame_profile.get("region_surface",0))/1000.0)
		if g.region_surface_nodes.has(id) and g.region_surface_nodes[id].mesh.triangles>0:first=initial_tick
		var virgin:Dictionary=g.region_surface_cache.get(id,{}).get("payload",{})
		print("COLD_FRAME_PROFILE ",g.frame_profile," sections=",g.ecology_view.loaded_sections.size()," proxies=",g.native_orbit_depth.proxies.size())
		if first>=0:gpu_first=Time.get_ticks_msec()-started
		root.get_texture().get_image().save_png("res://qa_reports/relief_independent_cold_dec11.png")
		while Time.get_ticks_msec()-started<65000:
			g.pump_region_background(0.25);await process_frame
			if g.region_surface_nodes.has(id):
				var node:Node2D=g.region_surface_nodes[id]
				if first<0 and node.mesh.triangles>0:first=Time.get_ticks_msec()-started
				if node.remaining.is_empty():ready=Time.get_ticks_msec()-started;break
		print("COLD_EDGE first_geometry_ms=",first," first_draw_ms=",gpu_first," initial_tick_ms=",initial_tick," fully_ready_ms=",ready)
		check(ready>=0,"cold neighbor becomes real terrain")
		check(first>=0 and first<250,"cold edge first native mesh generated in under 250ms")
		check(gpu_first>=0 and gpu_first<250,"cold edge first actual GPU draw in under 250ms")
		await shot("relief_independent_loaded_dec11")
		while Time.get_ticks_msec()-started<65000:
			g.pump_region_background(0.25);await process_frame
			if g.region_dormant.has(id) and g.region_surface_nodes.has(id) and g.region_surface_nodes[id].get_meta("surface_source","")==g.region_dormant[id] and g.region_surface_nodes[id].remaining.is_empty():break
		var native:Dictionary=g.region_surface_cache.get(id,{}).get("payload",{})
		check(not virgin.is_empty() and g.region_dormant.has(id) and native.get("heights","")==virgin.get("heights","none"),"terrain-first elevation bytes exactly match actual native discovery")
		if not virgin.is_empty() and not native.is_empty():
			var vb:=Marshalls.base64_to_raw(virgin.specs).decompress_dynamic(32768*5,FileAccess.COMPRESSION_GZIP);var nb:=Marshalls.base64_to_raw(native.specs).decompress_dynamic(32768*5,FileAccess.COMPRESSION_GZIP)
			var area_a:=Rect2i(virgin.area[0],virgin.area[1],virgin.area[2],virgin.area[3]);var area_b:=Rect2i(native.area[0],native.area[1],native.area[2],native.area[3]);var overlap:=area_a.intersection(area_b);var matches:=0
			for y in range(overlap.position.y,overlap.end.y):
				for x in range(overlap.position.x,overlap.end.x):
					var ai:=((y-area_a.position.y)*area_a.size.x+x-area_a.position.x)*5;var bi:=((y-area_b.position.y)*area_b.size.x+x-area_b.position.x)*5
					matches+=int(vb[ai]==nb[bi] and vb[ai+1]==nb[bi+1])
			print("COLD_NATIVE_MATERIALS ",matches,"/",overlap.get_area())
			check(overlap.get_area()>0 and matches==overlap.get_area(),"terrain-first ground and water tiles exactly match discovered terrain")
	print("INDEPENDENT_RELIEF_RESULT ",count-failed,"/",count);root.remove_child(g);g.free();result()
