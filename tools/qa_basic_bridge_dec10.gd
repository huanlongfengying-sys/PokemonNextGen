extends "res://tools/qa_formal_buildings_dec09.gd"

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	var item:="ECO_BUILD_BRIDGE"
	check(B.texture(B.TYPES[item].art)!=null and g.PlayerUI.item_icon(item)!=null,"bridge art and icon load")
	var bag=T.bag(w,T.PLAYER)
	bag.add("ECO_STONE",8);bag.add("ECO_PLANK",4)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	var before:Dictionary=E.counts(w)
	g.player_survival.energy=100.0
	var craft:=E.complete(w,g.player_equipment,g.player_survival,"build_bridge")
	check(craft.ok and E.counts(w).get("ECO_STONE",0)==int(before.get("ECO_STONE",0))-4 and E.counts(w).get("ECO_PLANK",0)==int(before.get("ECO_PLANK",0))-2,"finite crafting")
	var p:=Vector2i(-1,-1);var at:=Vector2i.ZERO;var d:=Vector2i.ZERO
	for q in w.water_cells.values():
		var wet:Vector2i=w.pos(q)
		if not B.safe_cell(w,wet,item):continue
		for dir in w.DIRS:
			var land:Vector2i=wet+dir
			if w.inside(land) and not w.water_cells.has(w.key(land)) and w.walkable(land) and w.SpatialMotion.player_clear(w,land,wet) and w.region_id(land)==w.region_id(wet):
				p=wet;at=land;d=-dir;break
		if p.x>=0:break
	check(p.x>=0,"actual shallow shoreline site")
	if p.x<0:result();return
	check(stand(g,at) and g.activate_native_avatar(),"activate native body at shore")
	if not g.native_avatar.active():result();return
	g.input_enabled=true
	var a:Dictionary=g.player_native_actor()
	a.energy=100.0;g.native_avatar.publish(g)
	check(not w.walkable(p) and w.ground_path.is_point_solid(p),"unbuilt water blocks walking")
	g.begin_build(item);g.queue_build(p);g.pump_build();g.cancel_build();g.native_avatar.push_ui(g)
	var r:Dictionary=w.resources.get(B.id_at(p),{})
	check(B.type_of(r)==item and B.valid(w,r,w.minute) and E.counts(w).get(item,0)==int(before.get(item,0)),"real placement consumes kit")
	if r.is_empty():result();return
	check(w.water_cells.has(w.key(p)) and w.walkable(p) and not w.ground_path.is_point_solid(p),"bridge opens ground route without deleting water")
	check(g.ecology_view.plants.has(r.id) and g.ecology_view.plants[r.id].get_parent().get_parent()==g.ecology_view.building_floor_layer,"original art on floor layer")
	var direction:int=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	check(g.request_step(direction,true),"native command onto bridge")
	for i in range(240):
		w.advance_realtime(0.05);g.native_avatar.sync_view(g)
		if not g.busy:break
	check(g.cell==p and w.pos(a.cell)==p,"physical body arrives on bridge")
	check(not B.operate(w,g.player_survival,r,p,"pack"),"occupied bridge cannot be removed")
	await capture("basic_bridge_dec10")
	check(g.apply_snapshot(g.snapshot()),"canonical scene snapshot restores")
	w=g.ecology;a=g.player_native_actor();r=w.resources.get(B.id_at(p),{})
	check(g.cell==p and w.walkable(p) and B.type_of(r)==item,"restored bridge retains physical support")
	check(g.request_step(10-direction,true),"walk back to bank")
	for i in range(240):
		w.advance_realtime(0.05);g.native_avatar.sync_view(g)
		if not g.busy:break
	check(g.cell==at,"physical body returns to land")
	check(B.operate(w,g.player_survival,r,at,"pack") and not w.walkable(p) and w.water_cells.has(w.key(p)),"pack restores impassable water")
	root.remove_child(g);g.free();result()
