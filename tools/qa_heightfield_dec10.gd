extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func native_walk(g,d:Vector2i)->bool:
	var direction:int=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	if not g.request_step(direction,true):return false
	for i in range(1200):
		g.ecology.advance_realtime(0.05);g.native_avatar.sync_view(g)
		if not g.busy:return true
	return false
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	# This fixture asserts TileMap offsets and face layers. The default
	# orbit mesh has its own geometry and material proof.
	g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	check(H.enabled(w),"fresh production map enables persistent height")
	if not H.enabled(w):result();return
	var grid:PackedByteArray=H.grid(w)
	var highest:int=0;var lowest:int=255
	for value in grid:highest=maxi(highest,value);lowest=mini(lowest,value)
	check(grid.size()==w.map_width*w.map_height and highest>8 and lowest==0,"actual non-flat compact heightmap")
	check(w.ground_path is H.GroundGrid,"formal AStar uses height edge costs")
	var cliffs:=0;var slopes:=0;var falls:=0
	var slope_from:=Vector2i(-1,-1);var slope_to:=Vector2i(-1,-1)
	var cliff_from:=Vector2i(-1,-1);var cliff_to:=Vector2i(-1,-1)
	var waterfall:=Vector2i(-1,-1)
	for value in w.water_cells.values():
		var p:Vector2i=w.pos(value)
		if H.waterfall_drop(w,p)>H.MAX_WALK_RISE:
			falls+=1
			if waterfall.x<0:waterfall=p
	for y in range(3,w.map_height-3):
		for x in range(3,w.map_width-3):
			var p:=Vector2i(x,y)
			for d in [Vector2i.RIGHT,Vector2i.DOWN]:
				var q:Vector2i=p+d
				var diff:=H.height(w,q)-H.height(w,p)
				if absi(diff)>H.MAX_WALK_RISE:cliffs+=1
				elif absi(diff)==H.STEP:slopes+=1
				else:continue
				if absi(diff)>H.MAX_WALK_RISE and cliff_from.x>=0 or absi(diff)==H.STEP and slope_from.x>=0:continue
				if not w.walkable(p) or not w.walkable(q) or w.region_id(p)!=w.region_id(q) or w.resource_at(p)!="" or w.resource_at(q)!="":continue
				if not w.SpatialMotion.player_clear(w,p,q):continue
				if absi(diff)>H.MAX_WALK_RISE and cliff_from.x<0:
					cliff_from=p if diff>0 else q;cliff_to=q if diff>0 else p
				elif absi(diff)==H.STEP and slope_from.x<0:
					slope_from=p if diff>0 else q;slope_to=q if diff>0 else p
	print("HEIGHT_COUNTS max=",highest," cliffs=",cliffs," slopes=",slopes," falls=",falls)
	check(cliffs>0 and slopes>0 and slope_from.x>=0 and cliff_from.x>=0,"naturally generated cliffs and reachable slope")
	check(waterfall.x>=0,"naturally generated water drop")
	if cliff_from.x<0 or slope_from.x<0:result();return
	check(H.slope_speed(w,slope_from,slope_to)<1 and H.slope_speed(w,slope_to,slope_from)>1,"uphill and downhill speeds differ")
	check(not H.edge_allowed(w,cliff_from,cliff_to),"cliff edge forbidden to ordinary foot movement")
	var route:Array=w.route(cliff_from,cliff_to)
	check(route.is_empty() or (route.size()>1 and H.path_allowed(w,[cliff_from]+route)),"native AStar never returns a cliff crossing")
	var f:=Vector3(cliff_from.x*32.0,cliff_from.y*32.0,0);var t:=Vector3(cliff_to.x*32.0,cliff_to.y*32.0,0)
	check(not H.clear_segment(w,f,t),"physical terrain rejects swept cliff edge")
	check(H.absolute(w,t).z-H.absolute(w,f).z>H.MAX_WALK_RISE,"world-space point carries true terrain elevation")
	if waterfall.x>=0:
		var bank:=Vector2i(-1,-1)
		for radius in range(1,12):
			for dy in range(-radius,radius+1):
				for dx in range(-radius,radius+1):
					var q:=waterfall+Vector2i(dx,dy)
					if w.inside(q) and w.region_id(q)==w.region_id(waterfall) and w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):
						bank=q;break
				if bank.x>=0:break
			if bank.x>=0:break
		check(bank.x>=0 and stand(g,bank),"camera at natural waterfall bank")
		if bank.x>=0:
			await process_frame
			g.camera.reset_smoothing()
			await process_frame
			g.ecology_view.refresh_sections()
			g.ecology_view.sync_water_state()
			var fl:TileMapLayer=g.ecology_view.height_waterfall_layer
			check(is_instance_valid(fl) and fl.get_cell_source_id(waterfall)>=0,"natural waterfall has rendered tile")
			if is_instance_valid(fl) and fl.get_cell_source_id(waterfall)>=0:
				var source=fl.tile_set.get_source(fl.get_cell_source_id(waterfall))
				check(source.texture.get_image().get_used_rect().has_area(),"waterfall atlas contains visible pixels")
			check(is_instance_valid(fl) and fl.get_used_cells().all(func(p):return g.ecology_view.camera_cells().has_point(p)),"waterfall tiles stay inside camera cells")
			# Inspection lighting only: keep simulation minute and weather
			# unchanged; restore the normal night tint after the capture.
			var tint:Color=g.climate_ambient.color
			g.climate_ambient.color=Color.WHITE
			await capture("heightfield_dec10_falls_daylight")
			g.climate_ambient.color=tint
			await capture("heightfield_dec10_falls")
	check(stand(g,slope_from) and g.activate_native_avatar(),"native player at natural slope")
	if not g.native_avatar.active():result();return
	g.input_enabled=true
	var a:Dictionary=g.player_native_actor()
	a.energy=100.0;g.native_avatar.publish(g)
	var z:float=w.Motor.world_point3(w,a).z
	check(native_walk(g,slope_to-slope_from) and g.cell==slope_to and is_equal_approx(w.Motor.world_point3(w,a).z,z+float(H.STEP)),"actual physical player climbs to higher support")
	check(g.player.position.distance_to(H.project(w,w.Motor.point3(w,a)))<0.01,"player and height projection share physical coordinate")
	var terrain:TileMapLayer=g.ecology_view.get_node("Terrain")
	var tile_data:=terrain.get_cell_tile_data(slope_to)
	check(tile_data!=null and tile_data.texture_origin.y==H.display_height(w,slope_to),"actual ground atlas uses Godot inverse offset")
	var center:Vector2=H.project_cell(w,slope_to,Vector2(16,16))
	check(H.pick(w,center)==slope_to,"projected tile center resolves to real cell")
	check(native_walk(g,slope_from-slope_to) and g.cell==slope_from and is_equal_approx(w.Motor.world_point3(w,a).z,z),"actual player descends to original support")
	if waterfall.x>=0:
		var down:=H.down(w,waterfall)
		var flow:Vector2=w.Entities.water_current(w,waterfall)
		print("FALL_FLOW ",waterfall," direction=",down," flow=",flow," basin=",w.Entities.Basins.id_at(w,waterfall)," medium=",w.Entities.Basins.medium(w,waterfall)," split=",w.totals.get("regional_water_v2",false))
		check(flow.dot(Vector2(down))>0.0 and H.height(w,waterfall)>H.height(w,waterfall+down),"natural water current follows measured local fall")
		check(g.ecology_view.texture("height_waterfall")!=null and g.ecology_view.texture("height_cliff")!=null,"original cliff and waterfall art loads")
	# Fixture positioning only; crossing itself must execute the ordinary
	# input, reservation, physical motor, route and energy transaction.
	a.cell=w.xy(cliff_from);a.erase("rt_position");a.energy=100.0
	w._rebuild_geometry();g.native_avatar.sync_view(g);g.native_avatar.publish(g)
	check(g.cell==cliff_from and H.can_climb(w,a),"native human at real cliff with grasping parts")
	var energy:float=a.energy
	var d:=cliff_to-cliff_from
	var direction:int=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	var admitted:bool=g.request_step(direction,true)
	check(not admitted and not a.has("rt_space") and g.cell==cliff_from,"ordinary manual input rejects cliff")
	admitted=g.native_avatar.step_input(g,d,true)
	check(admitted and a.get("rt_space",{}).get("action")=="surface_cross","explicit climbing primitive remains available")
	if admitted:
		for i in range(1200):
			w.advance_realtime(0.05);g.native_avatar.sync_view(g)
			if not a.has("rt_space"):break
		check(g.cell==cliff_to and not a.has("rt_space") and a.energy<energy,"real cliff climb completes with paid physical travel")
		g.camera.reset_smoothing();await process_frame;g.ecology_view.refresh_sections()
		var face_layer:TileMapLayer=g.ecology_view.height_faces
		check(is_instance_valid(face_layer) and not face_layer.get_used_cells().is_empty(),"cliff faces use original art in active terrain layer")
		var tint:Color=g.climate_ambient.color;g.climate_ambient.color=Color.WHITE
		await capture("heightfield_dec10_climb")
		g.climate_ambient.color=tint
		check(not g.request_step(2 if d.y<0 else 8 if d.y>0 else 4 if d.x>0 else 6,false),"ordinary input does not step off cliff")
	# Test an actual biological body without grip at the now-empty upper
	# edge, after moving the human away from the landing cell.
	var landing:=cliff_from;var upper:=cliff_to
	var away:=Vector2i(-1,-1)
	for off:Vector2i in w.DIRS:
		var q:=landing+off*5
		if q!=upper and w.walkable(q) and w.resource_at(q)=="" and w.SpatialMotion.player_clear(w,q,q):away=q;break
	check(away.x>=0,"free fall fixture landing and separate player body")
	if away.x>=0:
		a.cell=w.xy(away);a.erase("rt_position");w._rebuild_geometry();g.native_avatar.sync_view(g)
		var uid:String=w.spawn("ODDISH",upper,"MALE",false,[],true)
		check(uid!="" and not H.can_climb(w,w.animals.get(uid,{})),"actual non-climbing biological body")
		if uid!="":
			var falling:Dictionary=w.animals[uid];falling.energy=100.0
			var hp:float=w.Vitals.percent(falling)
			var queued:bool=w.Motor.queue_surface(w,falling,landing)
			check(queued,"fall uses the same spatial motion route")
			if not queued:
				var orig:Vector3=w.Motor.point3(w,falling)
				var end:=Vector3(landing.x*32,landing.y*32,0)
				var fall_route:Array=w.Motor.route3(w,falling,orig,end,"","surface_cross",w.resources)
				print("FALL_ADMISSION ",{"cell":falling.cell,"origin":orig,"route":fall_route,"ordinary":w.Motor.ordinary_space(w,falling),"clear":w.Motor.route3_clear(w,falling,fall_route),"attached":falling.attached,"energy":falling.energy,"space":falling.get("rt_space",{})})
			if queued:
				for i in range(1600):
					w.Motor.advance_space(w,falling)
					if not falling.has("rt_space"):break
				check(w.pos(falling.cell)==landing and w.Vitals.percent(falling)<hp and w.events.any(func(e):return e.kind=="surface_landing" and e.uid==uid),"actual fall lands and pays damage once")
	check(g.apply_snapshot(g.snapshot()),"canonical production snapshot restores")
	w=g.ecology
	check(H.enabled(w) and H.grid(w)==grid,"heightmap identical after restoring canonical state")
	root.remove_child(g);g.free();result()
