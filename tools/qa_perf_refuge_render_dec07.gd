extends SceneTree
var checks:=0
var fails:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:fails+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology;var v=game.ecology_view
	var ids:Array=[]
	for r in v.visible_resources():
		if r.kind in ["tree","grass","shrub","reed","moss","litter"]:ids.append(r.id)
	var chosen:Dictionary={}
	# Controlled in-memory pose: native concealment predicate still owns admission.
	for a in w.animals.values():
		if a.species_id!="CATERPIE" or not w.Profiles.mobile(a) or a.attached!="":continue
		for id in ids:
			var r:Dictionary=w.resources[id]
			if r.kind not in ["grass","shrub","reed","moss","litter"] or r.stock<=0 or not w.Habitat.fits_cover(a,r):continue
			var q:Vector2i=w.pos(r.cell)
			if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
			a.cell=r.cell.duplicate();a.erase("rt_position");a.erase("rt_walk");a.erase("rt_space");a.erase("rt_air");a.space_airborne=false
			a.defense={"phase":"hidden","refuge":id}
			if w.Defense.concealed(w,a):chosen=a;break
		if not chosen.is_empty():break
	check(not chosen.is_empty(),"real concealment predicate positive in controlled pose")
	var old:Dictionary={};var start:=Time.get_ticks_usec()
	for repeat in range(20):
		for id in ids:old[id]=w.Defense.occupant(w,id)
	var old_us:=Time.get_ticks_usec()-start
	var new:Dictionary={};start=Time.get_ticks_usec()
	for repeat in range(20):
		v.begin_refuge_render()
		for id in ids:new[id]=v.render_refuge_occupant(id)
		v.end_refuge_render()
	var new_us:=Time.get_ticks_usec()-start
	check(old==new and ids.size()>0 and new.values().any(func(uid):return uid!=""),"exact owner for all local cover entities, including positive")
	v.sync_actors(false)
	check(v.refuge_render_depth==0 and v.refuge_render_owners.is_empty(),"render transaction releases scope")
	if not chosen.is_empty():
		var id:String=chosen.defense.refuge
		check(v.actors.has(chosen.uid) and v.plants.has(id) and w.Defense.concealed(w,chosen),"actual render body and foliage")
		check(v.render_refuge_occupant(id)==chosen.uid,"live fallback outside scope")
		chosen.erase("defense")
		v.begin_refuge_render()
		check(v.render_refuge_occupant(id)==w.Defense.occupant(w,id) and v.render_refuge_occupant(id)!=chosen.uid,"next transaction sees actual change")
		v.end_refuge_render()
	print("REFUGE_RENDER_EXACT ",checks-fails,"/",checks," entities=",ids.size()," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	root.remove_child(game);game.free();quit(0 if fails==0 else 1)
