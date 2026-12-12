extends "res://tools/qa_building_orbit_dec10.gd"
const Surface=preload("res://runtime/ecology/ecology_region_surface.gd")
const RSession=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
	check(p.x>=0 and stand(g,p),"native clear flight site")
	if p.x<0:result();return
	var uid:String=w.spawn("BUTTERFREE",p+Vector2i(3,2),"FEMALE",false,[],true)
	check(not uid.is_empty(),"native adult flight fixture")
	if uid.is_empty():result();return
	var a:Dictionary=w.animals[uid];a.activity="fly";a.space_airborne=true;a.flight_level=2
	var v=g.ecology_view;v.refresh_actor_visibility();v.sync_actors(false);g.orbit_capture(true);g.orbit_set_pose(0.0,0.35);await process_frame
	check(v.actors.has(uid),"live flyer has production visual")
	if not v.actors.has(uid):result();return
	var n:Node2D=v.actors[uid];var sprite:Sprite2D=n.get_node("Sprite");var raw:=Vector2(w.pos(a.cell))*32.0
	var before:Dictionary=w.snapshot();var d=g.native_orbit_depth
	for pitch in [0.70,0.35,0.12]:
		g.orbit_set_pose(0.4,pitch);await process_frame
		var pos:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),a.flight_level,true)
		v.set_physical_sample(n,pos);v.animate_actors(0.0);g.sync_native_orbit_depth()
		var row:Dictionary=d.proxies.get(sprite.get_instance_id(),{});var expected:Vector2=H.project(w,pos)
		var foot:Vector2=row.params.get("billboard_foot",Vector2.INF) if not row.is_empty() else Vector2.INF
		var origin:Vector3=row.params.get("billboard_origin",Vector3.INF) if not row.is_empty() else Vector3.INF
		check(foot.distance_to(expected)<0.01 and absf(origin.z-H.display_elevation(H.sample(w,raw))-pos.z)<0.01,"airborne sprite foot/depth use one altitude at "+str(pitch))
		var shadow:Polygon2D=n.get_node("GroundShadow");var shadow_row:Dictionary=d.proxies.get(shadow.get_instance_id(),{})
		check(not shadow_row.is_empty() and shadow_row.has("vertices"),"flight retains a separate terrain contact shadow")
		await shot("relief_flight_dec11_"+str(pitch))
	check(w.snapshot()==before,"camera and flight rendering preserve canonical snapshot")
	var tex:Texture2D=v.texture("height_face_rock");check(tex.get_width()==160 and tex.get_height()==32,"five original rock courses available")
	# Isolate actual visible strip replacement without additional world writes.
	var at:=Vector2i(-1,-1)
	for y in range(w.map_height/2-20,w.map_height/2+20):
		for x in range(w.map_width-4,w.map_width-1):
			if stand(g,Vector2i(x,y)):at=g.cell;break
		if at.x>=0:break
	check(at.x>=0,"real eastern edge")
	if at.x<0:result();return
	g.orbit_set_pose(0.0,0.7);g.region_surface_tick(1.0)
	var id:=H.Atlas.key(H.Atlas.point(g.region_active)+Vector2i.RIGHT);var deadline:=Time.get_ticks_msec()+65000
	while Time.get_ticks_msec()<deadline:
		g.pump_region_background(0.25);await process_frame
		if g.region_dormant.has(id) and g.region_surface_nodes.has(id) and g.region_surface_nodes[id].get_meta("surface_source","")==g.region_dormant[id] and g.region_surface_nodes[id].remaining.is_empty():break
	check(g.region_dormant.has(id) and g.region_surface_nodes.has(id) and g.region_surface_nodes[id].get_meta("surface_source","")==g.region_dormant[id] and g.region_surface_nodes[id].remaining.is_empty(),"actual worker strip fully ready")
	if not g.region_surface_nodes.has(id) or not g.region_dormant.has(id):root.remove_child(g);g.free();result();return
	var old:Node2D=g.region_surface_nodes[id];var original:Dictionary=g.region_surface_cache[id].duplicate();var replacement:Dictionary=original.duplicate()
	# Same authoritative payload, altered presentation version only.
	replacement.source=original.source+":qa-refresh";g.region_surface_cache[id]=replacement;g.region_surface_tick(0.0)
	check(g.region_surface_pending.has(id) and g.region_surface_nodes[id]==old and old.visible,"old real ground retained while replacement uploads")
	var continuous:=true;var frames:=0
	while g.region_surface_pending.has(id) and frames<400:
		continuous=continuous and g.region_surface_nodes[id].visible;g.region_surface_tick(0.0);frames+=1
	check(continuous and not g.region_surface_pending.has(id) and g.region_surface_nodes[id]!=old and g.region_surface_nodes[id].remaining.is_empty(),"atomic replacement never exposes blank region")
	await shot("relief_stream_dec11")
	print("RELIEF_CONTINUITY_RESULT ",count-failed,"/",count);root.remove_child(g);g.free();result()
