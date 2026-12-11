extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true;g.region_travel_worker_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	var choice:Dictionary={}
	var probe:Dictionary=g.player_native_actor()
	probe.size_value=0.5
	for c in w.caves.values():
		if c.kind!="mountain":continue
		for e in c.portals:
			var q:Vector2i=w.pos(e.surface);var inside:Vector2i=w.pos(e.inside)
			if e.open and not e.get("aquatic",false) and e.width>=w.Caves.required_width(probe) and w.SpatialMotion.player_clear(w,q,q) and not w.Caves.occupied(w,c.id,inside):
				choice={"cave":c.id,"portal":e};break
		if not choice.is_empty():break
	check(not choice.is_empty(),"real accessible cave mouth")
	if choice.is_empty():result();return
	var mouth:Vector2i=w.pos(choice.portal.surface)
	check(g.load_map(w.region_id(mouth),mouth,2),"fixture starts at actual cave mouth")
	check(g.activate_native_avatar(),"activate actual avatar")
	if not g.native_avatar.active():result();return
	var uid:String=g.native_avatar.uid;var a:Dictionary=w.animals[uid]
	var original_bag:Dictionary=w.trainers[w.Trainer.PLAYER].bag.duplicate(true)
	check(w.HumanNPC.owner(a)==w.Trainer.PLAYER and not w.trainers.has("trainer:human:"+uid),"one actual inventory owner")
	check(g.mountain_portal() and a.get("underground",{}).get("cave")==choice.cave,"native body enters cave via actual portal")
	if not a.has("underground"):result();return
	var start:Vector2i=g.cell
	var chosen:=Vector2i.ZERO
	for d in w.DIRS:
		var path:Array=w.Caves.actor_path(w,w.caves[choice.cave],a,start,start+d)
		if path.size()==2:chosen=d;break
	check(chosen!=Vector2i.ZERO,"native cave path available")
	if chosen==Vector2i.ZERO:result();return
	var dir:int=6 if chosen.x>0 else 4 if chosen.x<0 else 2 if chosen.y>0 else 8
	var energy:float=a.energy
	check(g.request_step(dir,true),"ordinary player cave movement command")
	for i in range(300):
		w.Caves.advance(w,a);g.native_avatar.sync_view(g)
		if not g.busy:break
	check(g.cell==start+chosen and a.energy<energy,"actual paid native cave walk")
	check(g.request_step(10-dir,true),"return step in cave")
	for i in range(300):
		w.Caves.advance(w,a);g.native_avatar.sync_view(g)
		if not g.busy:break
	check(g.cell==start,"returned to physical portal")
	var state:Dictionary=g.snapshot()
	check(g.apply_snapshot(state),"whole cave scene reloads native body")
	w=g.ecology;a=w.animals.get(uid,{})
	check(g.native_avatar.uid==uid and a.get("underground",{}).get("cave")==choice.cave and w.trainers[w.Trainer.PLAYER].bag==original_bag,"body and bag preserved underground")
	check(g.mountain_portal() and not a.has("underground") and g.cell==mouth,"same actor leaves cave physically")
	root.remove_child(g);g.free();await process_frame
	g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true;g.region_travel_worker_enabled=false;g.region_async_enabled=false
	root.add_child(g);await process_frame
	w=g.ecology
	var prior:String=g.region_active
	var d:=Vector2i.RIGHT;var edge:Vector2i=g.RegionAtlas.boundary_entry(w,-d,0.5)
	check(edge.x>=0,"actual regional boundary site")
	if edge.x<0:result();return
	check(g.load_map(w.region_id(edge),edge,6),"fixture begins at real boundary")
	check(g.activate_native_avatar(),"native player at boundary")
	if not g.native_avatar.active():result();return
	uid=g.native_avatar.uid;a=w.animals[uid]
	var before:Dictionary=a.duplicate(true);original_bag=w.trainers[w.Trainer.PLAYER].bag.duplicate(true)
	var expect:String=g.RegionAtlas.neighbor(prior,d)
	var old:Dictionary=w.snapshot()
	check(g.request_step(6,false),"normal input requests regional transfer")
	while not g.region_pending.is_empty():g.pump_region_travel();await process_frame
	check(g.region_active==expect,"actual adjacent region entered")
	if g.region_active!=expect:result();return
	w=g.ecology;a=w.animals.get(uid,{})
	var saved:Dictionary=g.RegionSession.decode(g.region_dormant[prior])
	check(not a.is_empty() and a.personal_id==before.personal_id and a.iv==before.iv and not saved.animals.has(uid),"one live body, identical identity across region")
	check(not saved.get("trainers",{}).has(w.Trainer.PLAYER) and w.trainers[w.Trainer.PLAYER].bag==original_bag,"bag ownership transferred without duplication")
	check(g.native_avatar.uid==uid and w.get_meta("direct_control_uid","")==uid,"same control follows actor")
	check(g.request_step(4,false),"physical return across adjacent edge")
	while not g.region_pending.is_empty():g.pump_region_travel();await process_frame
	check(g.region_active==prior and g.ecology.animals.has(uid),"returns with identical body")
	check(g.apply_snapshot(g.snapshot()) and g.native_avatar.uid==uid,"complete multi-region journal reload")
	root.remove_child(g);g.free();result()
