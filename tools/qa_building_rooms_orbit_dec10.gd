extends "res://tools/qa_building_orbit_dec10.gd"
func paid(g,key:String,p:Vector2i)->Dictionary:
	for d in [Vector2i.DOWN,Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.ZERO]:
		if not stand(g,p+d):continue
		var r:=install(g,key,p,p+d)
		if not r.is_empty():return r
	return {}
func edge_points(g,r:Dictionary,d:Vector2i)->Array:
	var node:=volume(g,r);var rows:Array=[]
	if node==null:return rows
	V.project_faces(g.ecology,node)
	var edge:=H.face_indices(d)
	for i in edge:
		var p:Vector2=H.SURFACE_POINTS[i]
		for face:Polygon2D in node.get_children():
			var src:Array=face.get_meta("world_face")
			for j in range(src.size()):
				var v:Vector3=src[j]
				if Vector2(v.x,v.y)==p and rows.size()==edge.find(i):rows.append(face.to_global(face.polygon[j]))
	return rows
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
	check(p.x>=0,"actual clear two-room site")
	if p.x<0:result();return
	var bag=T.bag(w,T.PLAYER)
	for key in ["WALL","ROOF","FLOOR","DOOR","FOUNDATION"]:bag.add("ECO_BUILD_"+key,30)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var left:=p+Vector2i(1,1);var right:=p+Vector2i(3,1);var doors:Array=[];var ok:=true
	for y in range(3):
		for x in range(5):
			var q:=p+Vector2i(x,y)
			if q==left or q==right:continue
			var gate:=y==2 and x in [1,3]
			var r:=paid(g,"DOOR" if gate else "WALL",q)
			ok=ok and not r.is_empty()
			if gate:doors.append(r)
	check(ok,"all thirteen paid room boundaries including two real doors")
	var lr:=paid(g,"ROOF",left);var rr:=paid(g,"ROOF",right)
	check(not lr.is_empty() and not rr.is_empty() and not paid(g,"FLOOR",left).is_empty() and not paid(g,"FLOOR",right).is_empty(),"actual roof and floor transactions")
	if not ok or lr.is_empty() or rr.is_empty():result();return
	var rooms:Dictionary=B.rooms(w)
	check(rooms.has(left) and rooms.has(right) and rooms[left]!=rooms[right],"separate enclosed room components")
	check(stand(g,left),"native actor inside first room")
	g.orbit_capture(true);g.orbit_set_pose(0.42,0.75);g.ecology_view.sync_actors(false);g.ecology_view.refresh_roof_visibility(left)
	check(volume(g,lr)!=null and volume(g,rr)!=null and is_equal_approx(volume(g,lr).modulate.a,0.22) and is_equal_approx(volume(g,rr).modulate.a,1.0),"only occupied room cut away")
	var view=g.ecology_view
	view.refresh_roof_visibility(left)
	var visited:int=view.roof_scope_visits
	view.refresh_roof_visibility(right)
	check(view.roof_scope_visits-visited<w.resource_kind_index.get("structure",[]).size() and is_equal_approx(volume(g,lr).modulate.a,1.0) and is_equal_approx(volume(g,rr).modulate.a,0.22),"indexed room change restores previous roof and fades only new room")
	view.roof_scope_index_enabled=false;view.refresh_roof_visibility(right)
	check(is_equal_approx(volume(g,lr).modulate.a,1.0) and is_equal_approx(volume(g,rr).modulate.a,0.22),"full scan agrees with indexed cutaway")
	view.roof_scope_index_enabled=true;view.refresh_roof_visibility(left)
	await shot("building_two_rooms_dec10")
	var face:Polygon2D
	V.project_faces(w,volume(g,rr))
	for f:Polygon2D in volume(g,rr).get_children():
		if f.get_meta("normal")==Vector2.ZERO:face=f;break
	var center:=Vector2.ZERO
	for v in face.polygon:center+=v
	center/=face.polygon.size()
	var screen:=face.get_global_transform_with_canvas()*center
	var picked:Dictionary=g.ecology_view.pick_building(screen,right)
	check(not picked.is_empty() and picked.resource.id==rr.id,"actual roof mesh pointer selects roof, not ground")
	check(g.building_action(doors[0],"door"),"open first room door")
	check(not B.indoor(w,left) and B.indoor(w,right),"open door affects only connected room enclosure")
	check(finish_step(g,2) and g.cell==w.pos(doors[0].cell),"physical doorway traversal")
	var slope:=Vector2i(-1,-1);var dir:=Vector2i.RIGHT
	for y in range(3,w.map_height-3):
		if slope.x>=0:break
		for x in range(3,w.map_width-3):
			var q:=Vector2i(x,y)
			if w.resource_at(q)!="" or not w.walkable(q):continue
			for d in [Vector2i.RIGHT,Vector2i.DOWN]:
				if abs(H.height(w,q)-H.height(w,q+d))==H.MAX_WALK_RISE and w.resource_at(q+d)=="" and w.walkable(q+d) and B.safe_cell(w,q,"ECO_BUILD_FOUNDATION") and B.safe_cell(w,q+d,"ECO_BUILD_FOUNDATION"):
					slope=q;dir=d;break
			if slope.x>=0:break
	check(slope.x>=0,"natural walkable height difference")
	if slope.x>=0:
		var a:=paid(g,"FOUNDATION",slope);var b:=paid(g,"FOUNDATION",slope+dir)
		check(not a.is_empty() and not b.is_empty(),"two real slope foundations")
		if not a.is_empty() and not b.is_empty():
			g.ecology_view.sync_actors(false)
			for i in range(4):
				g.orbit_set_pose(float(i)*1.19+0.15,0.73);await process_frame
				var e:=edge_points(g,a,dir);var f:=edge_points(g,b,-dir);f.reverse()
				var seam:=e.size()==3 and f.size()==3
				if seam:
					for j in range(3):seam=seam and e[j].distance_to(f[j])<0.001
				check(seam,"slope foundation exactly matches shared terrain edge "+str(i))
			await shot("building_slope_foundation_dec10")
	print("ROOM_ORBIT_RESULT ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
