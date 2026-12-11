extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true;g.region_travel_worker_enabled=false;g.region_async_enabled=false
	root.add_child(g);await process_frame
	var anchor:Dictionary=g.ecology.snapshot()
	if anchor.has("trainers"):anchor.trainers.erase("trainer:player")
	var w=g.RegionSession.create_at_epoch("-1,-1",720*96)
	check(w!=null,"actual generated coast")
	if w==null:result();return
	g.ecology=w;g.region_active="-1,-1";g.region_visited={"-1,-1":true,"3,3":true};g.region_dormant={"3,3":g.RegionSession.encode(anchor)};g.region_epoch=g.RegionSession.snapshot_clock(anchor)
	var start:=Vector2i(-1,-1);var direction:=Vector2i.ZERO
	for y in range(5,w.map_height-5):
		for x in range(5,w.map_width-5):
			var p:=Vector2i(x,y)
			if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
			for d in w.DIRS:
				var q:Vector2i=p+d
				if w.Entities.liquid_at(w,q) and w.Entities.Basins.medium(w,q)=="marine" and w.Entities.Heightfield.edge_allowed(w,p,q) and w.SpatialMotion.player_clear(w,p,q):
					start=p;direction=d;break
			if start.x>=0:break
		if start.x>=0:break
	check(start.x>=0,"actual walkable shore beside ocean")
	if start.x<0:result();return
	check(g.load_map(w.region_id(start),start,2) and g.activate_native_avatar(),"native avatar at shoreline")
	if not g.native_avatar.active():result();return
	var a:Dictionary=g.native_avatar.body(g);var uid:String=a.uid;a.energy=100.0;g.native_avatar.publish(g)
	var before:float=a.energy;var target:=start+direction
	check(not g.player_nav_route(target).is_empty(),"actual mouse navigation route into water")
	var d:int=6 if direction.x>0 else 4 if direction.x<0 else 2 if direction.y>0 else 8
	check(g.request_step(d,true),"normal input begins swim")
	for i in range(1200):
		w.Motor.advance_walk(w,a);g.native_avatar.sync_view(g)
		if not g.busy:break
	check(g.cell==target and a.energy<before and a.activity=="swim","paid swim reaches ocean cell")
	var saved:Dictionary=g.snapshot()
	var loaded:bool=g.apply_snapshot(saved)
	check(loaded,"full formal snapshot reload while swimming")
	if not loaded:
		print("MARINE_RESTORE_DIAGNOSTIC ",g.RegionSession.restore_native("-1,-1",saved.ecology)!=null," envelope ",g.RegionSession.validate_envelope(saved.regional_world,saved.ecology))
		result();return
	w=g.ecology;a=g.native_avatar.body(g)
	check(a.uid==uid and g.cell==target,"same swimmer restored")
	var back:int=10-d
	check(g.request_step(back,true),"ordinary return from water")
	for i in range(1200):
		w.Motor.advance_walk(w,a);g.native_avatar.sync_view(g)
		if not g.busy:break
	check(g.cell==start,"actual landfall")
	var edge:=Vector2i(-1,-1);var exit_dir:=Vector2i.ZERO
	for delta in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		for i in range(4,(w.map_height if delta.x!=0 else w.map_width)-4):
			var q:Vector2i=w.RegionalMigration.edge_cell(w,a,delta,i)
			if w.Entities.surface_swimming(w,a,q) and w.SpatialMotion.player_clear(w,q,q):
				edge=q;exit_dir=delta;break
		if edge.x>=0:break
	check(edge.x>=0,"actual open marine boundary")
	if edge.x>=0:
		# Isolated placement fixture at the real boundary, not a production warp.
		# Cross-region admission itself must use the ordinary control transaction.
		a.cell=w.xy(edge);a.erase("rt_position");a.erase("rt_walk");a.activity="swim";w.motion_grid.clear();w.motion_index_cache={}
		g.native_avatar.sync_view(g)
		var destination:String=g.RegionAtlas.neighbor(g.region_active,exit_dir)
		var exit_key:=6 if exit_dir.x>0 else 4 if exit_dir.x<0 else 2 if exit_dir.y>0 else 8
		var moved:bool=g.request_step(exit_key,true)
		check(moved,"ordinary player input crosses marine boundary")
		for i in range(100):
			if g.region_pending.is_empty():break
			g.pump_region_travel();await process_frame
		check(g.region_active==destination and g.native_avatar.uid==uid and g.ecology.Entities.surface_swimming(g.ecology,g.native_avatar.body(g),g.cell),"same identity arrives in actual neighboring sea")
		if g.region_active==destination:check(g.apply_snapshot(g.snapshot()),"canonical multiregion swim save restores")
	root.remove_child(g);g.free();await process_frame
	result()
