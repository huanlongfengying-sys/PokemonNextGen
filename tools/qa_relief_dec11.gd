extends "res://tools/qa_building_orbit_dec10.gd"
func old_elevation(h:float)->float:return h+maxf(0.0,h-32.0)*2.0
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual()
	var heights:PackedByteArray=H.grid(w);var top:=Vector2i(-1,-1);var foot:=Vector2i(-1,-1);var direction:=Vector2i.ZERO;var best:=0
	for y in range(12,w.map_height-12):
		for x in range(12,w.map_width-12):
			var p:=Vector2i(x,y);var high:=int(heights[y*w.map_width+x])
			if high<48:continue
			for d in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
				var q:Vector2i=p+d;var drop:=high-int(heights[q.y*w.map_width+q.x])
				if drop<=best or drop<=H.MAX_WALK_RISE or not w.walkable(q) or not w.walkable(p) or w.resource_at(q)!="" or w.resource_at(p)!="":continue
				if not w.SpatialMotion.player_clear(w,q,q) or not w.SpatialMotion.player_clear(w,p,p):continue
				top=p;foot=q;direction=d;best=drop
	check(best>H.MAX_WALK_RISE and stand(g,foot),"native steep mountain face and walkable foot")
	if best<=H.MAX_WALK_RISE:result();return
	var high:=H.height(w,top);var low:=H.height(w,foot);var rise:=H.display_height(w,top)-H.display_height(w,foot);var prior:=old_elevation(high)-old_elevation(low)
	print("RELIEF_RECEIPT top=",top," foot=",foot," canonical=",high,"/",low," old_drop=",prior," new_drop=",rise," max=",H.MAX_DISPLAY_HEIGHT)
	check(rise>=prior*1.99 and H.display_elevation(80)==352.0,"at least doubled visible relief, native units unchanged")
	check(not H.edge_allowed(w,foot,top) and H.grid(w)==heights,"same physical cliff admission and canonical heights")
	g.orbit_capture(true);var yaw:float=PI/2.0-Vector2(direction).angle()
	for pitch in [0.70,0.35,0.12]:
		g.orbit_set_pose(yaw,pitch);g.ecology_view.refresh_sections();await process_frame;await process_frame;g.sync_native_orbit_depth()
		var depth=g.native_orbit_depth;var max_z:=-INF;var min_z:=INF;var faces:=0
		for row in depth.proxies.values():
			if not row.source is MeshInstance2D or not row.source.has_meta("face_direction") or not row.has("vertices"):continue
			for v in row.vertices:
				if Vector2(v.x,v.y).distance_to(Vector2(top)*32.0+Vector2(16,16)+Vector2(direction)*16.0)>23.0:continue
				max_z=maxf(max_z,v.z);min_z=minf(min_z,v.z);faces+=1
		print("RELIEF_GPU_FACE ",pitch," verts=",faces," range=",min_z,"..",max_z)
		check(faces>=6 and max_z-min_z>=rise-3.0,"GPU cliff geometry retains actual enhanced elevation at pitch "+str(pitch))
		await shot("relief_foot_dec11_"+str(pitch))
	check(stand(g,top),"actual native mountain summit stand")
	g.orbit_set_pose(yaw,0.35);await process_frame;await shot("relief_summit_dec11")
	check(H.grid(w)==heights,"visual mountain change never rewrites saved terrain")
	print("RELIEF_RESULT ",count-failed,"/",count);root.remove_child(g);g.free();result()
