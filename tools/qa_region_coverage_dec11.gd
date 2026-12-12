extends "res://tools/qa_building_orbit_dec10.gd"
func coverage(g,strip)->Vector2i:
	var d=g.native_orbit_depth;var im:Image=d.buffer.get_texture().get_image();var seen:Dictionary={};var filled:=0
	for y in range(strip.render_region.position.y,strip.render_region.end.y):
		for x in range(strip.render_region.position.x,strip.render_region.end.x):
			var q:=Vector2i(x,y);var raw:Vector2=(Vector2(q)*32.0+Vector2(16,16))*strip.region_scale+strip.region_offset-Vector2(16,16)
			var px:=Vector2i(d.transform_to_screen*(H.plane_project(g.ecology,raw)+Vector2(16,16-H.display_height(strip.world,q))))
			if px.x<8 or px.y<8 or px.x>=im.get_width()-8 or px.y>=im.get_height()-8 or seen.has(px):continue
			seen[px]=true;filled+=int(im.get_pixelv(px).a>0.9)
	return Vector2i(filled,seen.size())
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();g.orbit_capture(true);g.orbit_set_pose(0.0,0.7)
	var edge:=Vector2i(-1,-1)
	for y in range(w.map_height/2-20,w.map_height/2+20):
		for x in range(w.map_width-4,w.map_width-1):
			if stand(g,Vector2i(x,y)):edge=g.cell;break
		if edge.x>=0:break
	check(edge.x>=0,"real eastern edge")
	if edge.x<0:root.remove_child(g);g.free();result();return
	g.region_terrain_prefetch_enabled=false;g.clear_region_surfaces();g.orbit_set_pose(-PI/2.0,0.12)
	g.frame_profile_enabled=true
	var id:=H.Atlas.key(H.Atlas.point(g.region_active)+Vector2i.RIGHT);var start:=Time.get_ticks_msec();var first:=-1;var complete:=-1;var covered:=-1;var first_counts:=Vector2i.ZERO;var last:=Vector2i.ZERO;var frames:=0
	while Time.get_ticks_msec()-start<10000:
		await RenderingServer.frame_post_draw;frames+=1
		var elapsed:=Time.get_ticks_msec()-start;var strip:Variant=g.region_surface_nodes.get(id)
		if is_instance_valid(strip) and strip.mesh.triangles>0:
			last=coverage(g,strip)
			if first<0:
				first=elapsed;first_counts=last;root.get_texture().get_image().save_png("res://qa_reports/region_coverage_first_dec11.png")
				print("COVERAGE_FIRST_PROFILE ",g.frame_profile)
			if covered<0 and last.y>20 and float(last.x)/last.y>=0.95:
				covered=elapsed;root.get_texture().get_image().save_png("res://qa_reports/region_coverage_visible_dec11.png")
			if strip.remaining.is_empty():complete=elapsed;break
		await process_frame
	print("COVERAGE_RECEIPT first=",first," pixels=",first_counts," visible95=",covered," full=",complete," final_pixels=",last," frames=",frames)
	check(first>=0 and first<250,"actual first native draw under 250ms")
	check(covered>=0 and covered<600,"95 percent of real visible ground samples within 600ms")
	check(complete>=0 and last.y>20 and float(last.x)/last.y>=0.95,"complete native strip has opaque GPU ground")
	check(g.ecology==w,"presentation does not replace active ecology")
	var strip:Variant=g.region_surface_nodes.get(id)
	if is_instance_valid(strip):
		var original:Rect2i=strip.render_region;var expanded:Rect2i=original.grow(16).intersection(Rect2i(0,0,strip.world.map_width,strip.world.map_height))
		var existing:Dictionary={};var shared:=0;var native:=0
		for k in strip.mesh.chunks:
			existing[k]=strip.mesh.chunks[k].duplicate()
			for n in existing[k]:
				var row:Dictionary=g.native_orbit_depth.proxies.get(n.get_instance_id(),{})
				if not row.is_empty():native+=1;shared+=int(row.node.mesh==n.mesh)
		check(native>0 and shared==native,"camera depth uses exactly the uploaded terrain mesh")
		if expanded!=original:
			g.region_surface_wanted[id].area=expanded;g.region_surface_clock=10.0;g.region_surface_tick(0.0)
			var preserved:bool=g.region_surface_nodes.get(id)==strip and strip.render_region.encloses(expanded)
			for k in existing:preserved=preserved and strip.mesh.chunks.get(k,[])==existing[k]
			check(preserved,"aligned region expansion keeps all previously uploaded chunks")
		else:check(false,"fixture permits region expansion")
	root.remove_child(g);g.free();result()
