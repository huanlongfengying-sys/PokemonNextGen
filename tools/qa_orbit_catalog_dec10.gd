extends "res://tools/qa_building_orbit_dec10.gd"
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true;root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720;g.refresh_climate_visual();var p:=site(g)
	check(p.x>=0 and stand(g,p),"actual formal site for shared catalog geometry")
	if p.x<0:result();return
	g.orbit_capture(true);g.orbit_set_pose(0.3,0.76);await process_frame;g.set_process(false)
	var d=g.native_orbit_depth;var host:=Node2D.new();g.ecology_view.add_child(host);host.position=H.project_cell(w,p)
	var passed:=0;var errors:Array=[];var modes:Dictionary={};var before:Dictionary=w.snapshot()
	for id in B.TYPES:
		var spec:Dictionary=B.TYPES[id];var tex:=B.texture(spec.art)
		if tex==null:errors.append([id,"texture"]);continue
		# Visual-only catalogue sample, not a fabricated placement transaction.
		var r:Dictionary={"id":"catalog:"+id,"kind":"structure","cell":w.xy(p),"building":{"type":id,"hp":spec.hp,"open":false}}
		var n:=Node2D.new();host.add_child(n);var s:=Sprite2D.new();s.texture=tex;n.add_child(s);s.scale=Vector2(spec.size)/Vector2(tex.get_size());s.position.y=-float(spec.size.y)*0.5
		var kind:=V.kind(r);modes[kind]=int(modes.get(kind,0))+1;var ok:=true
		for angle in [0.11,1.68,3.25,4.82]:
			g.orbit_set_pose(angle,0.76);host.position=H.project_cell(w,p);d.set_pose()
			var is_volume:=V.sync(w,r,s,n);var raw:=Vector2(p)*32.0;var h:=float(H.display_height(w,p))
			if is_volume:
				var group:Node2D=n.get_node("BuildingVolume");var submitted:=0
				for face in group.get_children():
					if not face.visible:continue
					d.polygon_face(face,raw,h,group);var row:Dictionary=d.proxies.get(face.get_instance_id(),{})
					if not row.is_empty() and row.node.mesh!=null:submitted+=1
				ok=ok and submitted>0
			else:
				s.show();d.billboard(s,raw,h,host.position);ok=ok and d.proxies.has(s.get_instance_id())
		if ok:passed+=1
		else:errors.append([id,"geometry"])
		n.free();d.seen.clear();d.finish_frame()
	print("CATALOG_MODES ",JSON.stringify(modes)," ERRORS ",JSON.stringify(errors))
	check(passed==B.TYPES.size(),"all registered structures use a valid shared geometry or native billboard at four yaw angles (%d/%d)"%[passed,B.TYPES.size()])
	check(w.snapshot()==before,"catalogue visual construction leaves world unchanged")
	host.free();g.set_process(true);g.sync_native_orbit_depth();root.remove_child(g);g.free();result()
