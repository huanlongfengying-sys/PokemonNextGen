extends "res://tools/qa_formal_buildings_dec09.gd"
const RSession=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Surface=preload("res://runtime/ecology/ecology_region_surface.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual()
	var at:=Vector2i(-1,-1)
	for y in range(w.map_height/2-20,w.map_height/2+20):
		for x in range(w.map_width-4,w.map_width-1):
			if stand(g,Vector2i(x,y)):at=g.cell;break
		if at.x>=0:break
	check(at.x>=0,"real native edge stand")
	if at.x<0:result();return
	g.orbit_capture(true);g.orbit_set_pose(0.13,0.80);g.region_surface_tick(1.0)
	var id:=RSession.Atlas.key(RSession.Atlas.point(g.region_active)+Vector2i.RIGHT)
	check(g.region_surface_wanted.has(id),"actual visible edge requests only adjacent regional strip")
	var before:Dictionary=w.snapshot();var original_clock:int=RSession.clock(w)
	var deadline:=Time.get_ticks_msec()+65000
	while Time.get_ticks_msec()<deadline:
		g.pump_region_background(0.25)
		await process_frame
		if g.region_surface_nodes.has(id) and g.region_surface_nodes[id].remaining.is_empty():break
	check(g.region_dormant.has(id) and g.region_surface_cache.has(id),"existing worker returns accepted native region snapshot and geometry")
	if not g.region_surface_nodes.has(id):result();return
	var node:Node2D=g.region_surface_nodes[id]
	check(node.remaining.is_empty() and node.mesh.chunks.size()>0 and node.mesh.triangles>0,"neighbor is textured GPU mesh, not void or alternate scene")
	var neighbor:=RSession.restore_native(id,RSession.decode(g.region_dormant[id]),g.region_known_ids())
	check(neighbor!=null,"preview source is independently restorable canonical region")
	if neighbor==null:result();return
	var payload:Dictionary=g.region_surface_cache[id].payload
	var samples:=0;var ok:=true
	for y in range(node.render_region.position.y,node.render_region.end.y,3):
		for x in range(node.render_region.position.x,node.render_region.end.x,3):
			var p:=Vector2i(x,y);var spec:=Terrain.ground_spec(neighbor,p,payload.flags[H.LANDFORMS],payload.flags[H.Atlas.GEOGRAPHY],true)
			ok=ok and H.height(node.world,p)==H.height(neighbor,p) and node.tiles.get_cell_source_id(p)==spec[0] and node.tiles.get_cell_atlas_coords(p)==Vector2i(spec[1],0) and node.tiles.get_cell_alternative_tile(p)==spec[2];samples+=1
	check(ok and samples>10,"preview elevation and material match actual canonical neighbor (%d samples)"%samples)
	var expected:int=0
	for r in neighbor.resources.values():
		if r.kind in ["tree","grass","shrub","rock"] and r.has("environment") and node.render_region.has_point(neighbor.pos(r.cell)) and neighbor.Entities.art(r)!="":expected+=1
	check(node.decor.size()==expected and node.decor.all(func(r):return neighbor.resources.has(r.id)),"static preview vegetation and rocks use authoritative resource IDs")
	check(node.structures.all(func(r):return neighbor.resources.has(r.resource.id)) and node.structures.size()==payload.structures.filter(func(r):return node.render_region.has_point(neighbor.pos(r.resource.cell))).size(),"neighbor structure records and shared visual nodes agree")
	check(node.bodies.size()==payload.bodies.size() and node.bodies.all(func(r):return neighbor.animals.has(r.id)),"neighbor body cards come only from canonical materialized individuals")
	check(is_instance_valid(node.seam),"boundary cliff faces built from both heightfields")
	check(node.mesh.map_offset==Vector2(w.map_width*32,0) and is_equal_approx(node.mesh.map_scale.x,float(w.map_width)/neighbor.map_width),"atlas extent maps consistently across differing regional resolution")
	var rebuilds:int=node.mesh.rebuild_count
	for i in range(4):
		g.orbit_set_pose(float(i)*1.51+0.13,0.80);await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/region_orbit_seam_dec10_"+str(i)+".png")
	check(node.mesh.rebuild_count==rebuilds,"continuous yaw reuses neighbor batches")
	check(g.ecology==w and RSession.clock(w)==original_clock and w.snapshot()==before,"pre-render never mutates active native terrain or time")
	check(stand(g,Vector2i(w.map_width/2,w.map_height/2)),"move well away from regional edge")
	g.region_surface_tick(1.0)
	check(not g.region_surface_nodes.has(id),"remote terrain released outside bounded viewport prefetch")
	print("REGION_SEAM_RESULT ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
