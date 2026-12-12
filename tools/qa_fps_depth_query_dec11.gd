extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func _initialize():call_deferred("run")
func legacy_sync(d,remote:Dictionary={},flight:Variant=null)->void:
	if not d.active or not is_instance_valid(d.view):return
	d.set_pose();d.seen.clear();d.terrain_scope.clear();var w=d.view.world
	if d.underground:
		d.view.sync_depth_terrain(true);d.terrain_group(d.view.depth_terrain)
		for uid in d.view.actors:
			if not w.animals.has(uid):continue
			var n:Node2D=d.view.actors[uid];var raw:Vector2=w.Caves.render_point(w.animals[uid])-Vector2(16,32)
			n.set_meta("depth_target",{"actor":uid})
			d.submit_tree(n,raw,0.0,d.space.to_local(n.global_position))
		for node in d.view.actor_layer.get_children():
			if node is Node2D and node!=d.view.depth_terrain and node not in d.view.actors.values():d.submit_visual(node)
		d.finish_frame();return
	d.terrain_group(d.view.orbit_mesh)
	for id in d.view.plants:
		if not w.resources.has(id):continue
		var s:Sprite2D=d.view.plants[id];var node:Node2D=s.get_parent()
		if not node.is_visible_in_tree():continue
		var r:Dictionary=w.resources[id];var p:Vector2i=w.pos(r.cell);var raw:=Vector2(p)*32.0;var h:=float(H.display_height(w,p));var volume:Node2D=node.get_node_or_null("BuildingVolume")
		node.set_meta("depth_target",{"resource":id})
		if is_instance_valid(volume) and volume.visible:
			for face in volume.get_children():
				if face is Polygon2D:d.polygon_face(face,raw,h,volume)
			if s.visible:d.suppress(s)
		else:d.billboard(s,raw,h,d.view.to_local(node.global_position),16.0,true)
		var flame:AnimatedSprite2D=node.get_node_or_null("CampfireFlame")
		if is_instance_valid(flame):d.billboard(flame,raw,h,d.view.to_local(node.global_position))
	for uid in d.view.actors:
		if not w.animals.has(uid):continue
		var n:Node2D=d.view.actors[uid]
		if not n.is_visible_in_tree():continue
		var a:Dictionary=w.animals[uid];var loc:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a));var raw:Vector2=n.get_meta("render_world_point",Vector2(loc.x,loc.y));var lift:float=n.get_meta("physical_height",loc.z);var h:float=n.get_meta("render_elevation",d.support(raw)+lift);var foot:Vector2=d.view.to_local(n.global_position)-Vector2(0,lift)
		n.set_meta("depth_target",{"actor":uid})
		d.submit_tree(n,raw,h,foot)
	for id in d.view.cave_entrances:
		var s:Sprite2D=d.view.cave_entrances[id];var h:float=s.get_meta("orbit_support",0.0);h=H.display_elevation(h)
		var foot:Vector2=d.view.to_local(s.global_position);var raw:=H.plane_unproject(w,foot-H.view_anchor(w,Vector2(16,32))+Vector2(0,h));d.billboard(s,raw,h,foot,16.0,true)
	for strip in remote.values():
		if not is_instance_valid(strip) or not strip.is_visible_in_tree():continue
		d.terrain_group(strip.mesh);d.terrain_group(strip.seam)
		for anchor in strip.decor:
			var s:Sprite2D=anchor.node
			if not s.is_visible_in_tree():continue
			var half:float=absf(s.scale.y)*s.get_rect().size.y*0.5;var h:float=float(anchor.lift)-half
			d.billboard(s,anchor.plane,h,d.view.to_local(s.global_position)+Vector2(0,half),0.0,true)
		for anchor in strip.structures:
			var n:Node2D=anchor.node
			if not n.is_visible_in_tree():continue
			var s:Sprite2D=anchor.sprite;var volume:Node2D=n.get_node_or_null("BuildingVolume")
			if is_instance_valid(volume) and volume.visible:
				var grid_bound:bool=preload("res://runtime/ecology/ecology_building_orbit.gd").kind(anchor.resource) in ["ground","wall","roof","deck","access"]
				for face in volume.get_children():
					if face is Polygon2D:d.polygon_face(face,anchor.raw,anchor.support,volume,strip.region_scale if grid_bound else Vector2.ONE)
			else:d.billboard(s,anchor.raw,anchor.support,d.view.to_local(n.global_position),16.0,true)
		for anchor in strip.bodies:
			var s:Sprite2D=anchor.node
			if not s.is_visible_in_tree():continue
			d.billboard(s,anchor.raw,anchor.support+anchor.height,d.view.to_local(s.global_position),16.0,true)
	for node in d.view.field_views.values():d.submit_visual(node)
	for node in d.view.track_views.values():d.submit_visual(node)
	for node in d.view.meat_views.values():
		if node is Node2D:d.submit_visual(node)
	for node in d.view.visual_transients:
		if is_instance_valid(node) and node is Node2D:d.submit_visual(node)
	if flight!=null:
		for node in [flight.sprite,flight.echo,flight.ray]:
			if is_instance_valid(node):d.submit_visual(node)
	d.finish_frame()

func geometry(d)->Dictionary:
	var out:Dictionary={}
	for id in d.proxies:
		var r:Dictionary=d.proxies[id]
		out[id]=[r.get("vertices",[]),r.get("uv",[]),r.get("projected",false),r.get("bias",0.0),d.proxy_visible(r)]
	return out
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.input_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(5):await process_frame
	g.set_process(false);g.set_physics_process(false)
	var d=g.native_orbit_depth
	if not is_instance_valid(d) or not d.active:quit(2);return
	var before:Dictionary=g.ecology.snapshot()
	var mismatch:=0;var pixel_bad:=0;var pixels:=0;var times:Dictionary={"old":0,"new":0};var pairs:=0
	for i in range(12):
		g.orbit_set_pose(float(i)*TAU/12.0,[0.74,0.35,0.12][i%3])
		await process_frame
		var results:Dictionary={};var images:Dictionary={}
		for mode in (["old","new"] if i%2==0 else ["new","old"]):
			var t:=Time.get_ticks_usec()
			if mode=="old":legacy_sync(d,g.region_surface_nodes,g.trainer_ball_flight)
			else:d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			times[mode]+=Time.get_ticks_usec()-t
			results[mode]=geometry(d)
			await process_frame;await RenderingServer.frame_post_draw
			images[mode]=d.buffer.get_texture().get_image()
		if results.old!=results.new:mismatch+=1
		var x:Image=images.old;var y:Image=images.new
		for py in range(0,x.get_height(),4):
			for px in range(0,x.get_width(),4):
				var c:=x.get_pixel(px,py);var e:=y.get_pixel(px,py);pixels+=1
				if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:pixel_bad+=1
		if i==0:
			x.save_png("res://qa_reports/fps_depth_query_old_dec11.png")
			y.save_png("res://qa_reports/fps_depth_query_new_dec11.png")
		pairs+=1
	var same:bool=before==g.ecology.snapshot()
	print("DEPTH_QUERY_RESULT ",JSON.stringify({"pairs":pairs,"geometry_mismatch":mismatch,"pixel_delta":float(pixel_bad)/maxi(1,pixels),"old_us":times.old,"new_us":times.new,"same_snapshot":same}))
	root.remove_child(g);g.free()
	quit(0 if pairs==12 and mismatch==0 and same and float(pixel_bad)/maxi(1,pixels)<0.01 else 1)
