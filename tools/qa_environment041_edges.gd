extends "res://tools/qa_environment039.gd"
func _initialize()->void:
	var w:=world()
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var tree:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree": tree=r; break
	state.totals.erase("environment039"); state.resources[tree.id].erase("environment")
	check(not clone(w).restore(state),"partial environment cannot masquerade as old save")
	var legacy:=W.new()
	legacy.spatial_motion_enabled=true; legacy.size_variation_enabled=true; legacy.realtime_combat_enabled=true; legacy.continuous_ground_enabled=true; legacy.continuous_space_enabled=true
	legacy.bird_family_enabled=true; legacy.caves_enabled=true; legacy.rodent_family_enabled=true
	legacy.setup(20261204)
	var c:=W.new()
	c.environment_enabled=true; c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
	c.bird_family_enabled=true; c.caves_enabled=true; c.rodent_family_enabled=true
	check(c.restore(JSON.parse_string(JSON.stringify(legacy.snapshot()))),"genuine pre-environment snapshot migrates")
	if c.initialized: check(clone(c)!=null,"migrated snapshot reloads")
	w.animals.clear(); w.activities.clear(); w.tribes.clear()
	for r in w.resources.values(): r.occupants.clear()
	var uid:=w.spawn("CATERPIE",Vector2i(10,10),"FEMALE",false,[],true)
	var a:Dictionary=w.animals[uid]
	a.size_value=0.5
	var misses:=0; var false_accept:=0; var routes:=0
	for r in w.resources.values():
		if r.kind!="tree": continue
		for p in w.available_cells(r,false):
			a.cell=w.xy(p)
			var origin:=Vector3(p.x*32,p.y*32,0)
			var available:=false
			for slot in range(E.tree_slots(r)):
				if not w.SpatialMotion.branch_load_clear(w,a,r,slot): continue
				var dest:Vector3=w.SpatialMotion.branch_position(w,r,slot)
				if w.Motor.route3_clear(w,a,w.Motor.route3(w,a,origin,dest,r.id,"climb",w.resources)):
					available=true; routes+=1
			if available and not w.SpatialMotion.branch_approach_available(w,a,r,p): misses+=1
			if not available and w.SpatialMotion.branch_approach_available(w,a,r,p): false_accept+=1
	check(routes>0,"actual segmented climbing corridors exist")
	check(misses==0,"search accepts physically traversable branch routes")
	check(false_accept==0,"search never accepts impossible segmented route")
	print("BRANCH_ROUTES ",routes," false_negative ",misses," false_positive ",false_accept)
	var grass:Dictionary={}
	for r in w.resources.values():
		if r.kind=="grass" and w.Habitat.fits_cover(a,r):
			grass=r; break
	check(not grass.is_empty(),"live suitable refuge")
	if not grass.is_empty():
		a.cell=grass.cell.duplicate(); a.activity="hide"; a.energy=90.0
		var threat:Vector2i=w.pos(a.cell)+Vector2i(3,0)
		w.player_obstacle=threat
		a.defense={"source":"player","kind":"player","cell":w.xy(threat),"origin":a.cell.duplicate(),"last_seen":w.minute,"phase":"hidden","refuge":grass.id,"countered":false}
		grass.stock=0
		w.Defense.tick(w,a)
		check(a.get("defense",{}).get("refuge","")!=grass.id,"destroyed cover releases obsolete refuge claim")
		check(not w.Defense.concealed(w,a),"destroyed cover no longer hides actor")
	print("ENV041_EDGES ",checks," failed=",failed)
	quit(1 if failed else 0)
