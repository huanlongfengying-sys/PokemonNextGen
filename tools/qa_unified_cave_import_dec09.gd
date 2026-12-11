extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var choice:Dictionary={}
	var probe:Dictionary=g.player_native_actor();probe.size_value=0.5
	for c in w.caves.values():
		if c.kind!="mountain":continue
		for e in c.portals:
			var q:Vector2i=w.pos(e.surface);var inside:Vector2i=w.pos(e.inside)
			if e.open and not e.get("aquatic",false) and e.width>=w.Caves.required_width(probe) and w.SpatialMotion.player_clear(w,q,q) and not w.Caves.occupied(w,c.id,inside):
				choice={"cave":c.id,"portal":e};break
		if not choice.is_empty():break
	check(not choice.is_empty(),"legacy save actual cave site")
	if choice.is_empty():result();return
	var mouth:Vector2i=w.pos(choice.portal.surface)
	check(g.load_map(w.region_id(mouth),mouth,2) and g.mountain_portal(),"old player enters actual cave")
	check(g.is_cave_map(g.map_id) and not g.native_avatar.active(),"legacy cave fixture only")
	if not g.is_cave_map(g.map_id):result();return
	if not w.trainers.has(w.Trainer.PLAYER):w.Trainer.register(w,w.Trainer.PLAYER,w.Trainer.STARTER_BALLS)
	g.player_survival.hp=68.0;g.player_survival.energy=81.0
	var saved:Dictionary=g.snapshot();var at:Vector2i=g.cell
	g.legacy_avatar_fixture=false
	check(g.apply_snapshot(saved),"ordinary entry imports old underground save")
	check(g.native_avatar.active(),"automatic native cave admission")
	if g.native_avatar.active():
		w=g.ecology;var a:Dictionary=g.player_native_actor()
		check(a.get("underground",{}).get("cave")==choice.cave and w.pos(a.underground.cell)==at and a.personal_id==saved.player_identity.personal_id,"same cave location and identity")
		check(absf(w.Vitals.percent(a)-68.0)<0.001 and absf(a.energy-81.0)<0.001 and w.trainers[w.Trainer.PLAYER].bag==saved.ecology.trainers[w.Trainer.PLAYER].bag,"health energy and bag preserved")
		check(g.mountain_portal() and not a.has("underground") and g.cell==mouth,"same imported body leaves through physical portal")
	root.remove_child(g);g.free();result()
