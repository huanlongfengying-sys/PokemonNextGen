extends "res://tools/qa_cave_expeditions_dec13.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var buried:bool="BURIED" in OS.get_cmdline_user_args()
	var c:Dictionary={}
	var expected:Dictionary={}
	for site in w.caves.values():
		var probe:Dictionary=site.duplicate(true)
		if not X.ensure(probe,w.minute):continue
		var r:Dictionary=X.relic_plan(w,probe)
		if r.is_empty() or r.has("stand")!=buried:continue
		c=site;expected=r;break
	check(not c.is_empty(),"naturally selected optional ruins in real cave topology")
	if c.is_empty():root.remove_child(g);g.free();result();return
	var cid:String=c.id
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"enter original cave via real portal")
	if not a.has("underground"):root.remove_child(g);g.free();result();return
	var r:Dictionary=c.expedition.get("relic",{})
	check(r==expected and X.valid(c),"deterministic finite site persisted with existing expedition")
	if r.is_empty():root.remove_child(g);g.free();result();return
	var target:Vector2i=w.pos(r.cell);var item:String=r.item
	check(X.collect_relic(w,a,c)=="" and not r.claimed,"remote pickup refused")
	check(X.collect_relic(w,a.duplicate(true),c)=="" and not r.claimed,"noncanonical actor refused")
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER);var before:int=bag.quantity(item)
	var cap:int=bag.capacity(item)
	check(bag.add(item,cap-before),"fill original item stack")
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	if buried:
		var front:Vector2i=w.pos(r.stand)
		check(w.Caves.tile(c,target).is_empty() and X.relic_marker(c).is_empty(),"sealed relic is unexcavated rock and invisible")
		check(w.Caves.path(c,w.pos(a.underground.cell),target,w.Caves.required_width(a)).is_empty(),"no virtual shortcut into sealed pocket")
		check(travel(g,c,front) and X.description(c,front).contains("古代凿痕"),"actual approach discovers archaeological wall clue")
		bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		for id in {"ECO_PLANK":2,"ECO_RAW_METAL":10,"ECO_STONE":2}:bag.add(id,{"ECO_PLANK":2,"ECO_RAW_METAL":10,"ECO_STONE":2}[id])
		w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
		var e=w.HumanNPC.E
		a.energy=95.0;g.native_avatar.publish(g)
		check(e.complete(w,a.human_equipment,a,"metal_hammer").ok and e.equip(w,a.human_equipment,"ECO_METAL_HAMMER"),"real crafting and equipped hammer")
		var facing:int={Vector2i.DOWN:2,Vector2i.LEFT:4,Vector2i.RIGHT:6,Vector2i.UP:8}[target-front]
		var generated:int=c.mineral_generated
		for step in range(3):
			a.direction=facing;g.direction=facing;g.native_avatar.publish(g);g.player_interact()
			if step<2:
				check(X.relic_marker(c).is_empty() and c.dig.get("work",0)==10*(step+1),"partial paid excavation leaves treasure sealed")
				w.minute+=5
		check(c.mineral_generated==generated+w.Caves.ROCK_UNITS and X.relic_marker(c)==r and not r.claimed,"native tool exposes finite real rock and original relic")
		check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"exposed but unclaimed pocket native restore")
		w=g.ecology;a=g.native_avatar.body(g);c=w.caves[cid];r=c.expedition.relic
	var route:Array=w.Caves.path(c,w.pos(a.underground.cell),target,w.Caves.required_width(a))
	check(route.size()>1,"actual route to isolated ruin")
	if route.size()<2:root.remove_child(g);g.free();result();return
	check(travel(g,c,w.pos(route[route.size()-2])),"walk to adjacent relic floor")
	check(X.description(c,w.pos(a.underground.cell)).contains("古代岩龛遗存"),"nearby clue reflects actual connected path")
	check(B.texture("chest")!=null,"existing real storage chest asset")
	if not DisplayServer.get_name()=="headless":
		# Use the real equipped light rather than brightening the screenshot.
		bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		for id in {"ECO_WOOD":2,"ECO_FIBER":2,"ECO_STONE":1}:bag.add(id,{"ECO_WOOD":2,"ECO_FIBER":2,"ECO_STONE":1}[id])
		w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
		var E=w.HumanNPC.E
		check(E.complete(w,a.human_equipment,a,"torch").ok and E.equip(w,a.human_equipment,"ECO_TORCH"),"real equipped cave torch for visual acceptance")
		g.native_avatar.publish(g)
		g.orbit_center();g.camera.force_update_scroll();await process_frame
		g.refresh_camp(0.016);g.cave_view.sync(0.0);g.sync_native_orbit_depth()
		check(is_instance_valid(g.camp_view) and g.camp_view.light.enabled,"actual cave torch illuminates original ruin")
		await capture("cave_relic_buried_torch_dec14" if buried else "cave_relic_open_torch_dec14")
	check(travel(g,c,target) and not r.claimed,"full bag protects finite relic during actual arrival")
	bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.remove(item,cap-before);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	a.energy=1.0
	check(X.collect_relic(w,a,c)!="" and not r.claimed and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==before,"insufficient energy protects site")
	a.energy=90.0
	g.native_avatar.sync_view(g)
	check(r.claimed and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==before+1 and is_equal_approx(a.energy,85.0),"original avatar sync claims exactly one item and paid stamina")
	check(X.relic_marker(c).is_empty() and X.collect_relic(w,a,c)=="","collected site hides and never pays twice")
	check(w.totals.get("world_legacy_v1",[]).any(func(e):return e.kind=="relic_recovered" and e.get("cave","")==cid and e.get("item","")==item and w.pos(e.get("underground_cell",[]))==target),"actual underground relic provenance retained")
	check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"native JSON roundtrip")
	w=g.ecology;a=g.native_avatar.body(g);c=w.caves[cid]
	check(X.valid(c) and c.expedition.relic.claimed and X.collect_relic(w,a,c)=="" and w.Trainer.bag(w,w.Trainer.PLAYER).quantity(item)==before+1,"reloaded relic cannot respawn")
	var bad:Dictionary=c.duplicate(true);bad.expedition.relic.cell=bad.expedition.goals[0]
	check(not X.valid(bad),"reject forged relic overlapping paid expedition goal")
	root.remove_child(g);g.free();result()
