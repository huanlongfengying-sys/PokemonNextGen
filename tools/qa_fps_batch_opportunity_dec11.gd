extends SceneTree
func _initialize():call_deferred("run")
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;root.add_child(g);await process_frame
	g.orbit_set_pose(0.0,0.74);g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(8):await process_frame
	g.set_process(false)
	var d=g.native_orbit_depth
	for j in range(4):
		g.orbit_set_pose(float(j)*PI/2.0,0.74);d.sync(g.region_surface_nodes,g.trainer_ball_flight)
		var groups:Dictionary={};var kinds:Dictionary={};var sources:=0
		for r in d.proxies.values():
			var p:Dictionary=r.params
			var kind:=[p.get("surface_kind",0),p.get("effect_kind",0),r.transparent];kinds[kind]=int(kinds.get(kind,0))+1
			if r.transparent or not p.get("billboard_local",false) or not r.solar_cast or p.get("effect_kind",0)!=0 or p.get("surface_kind",0)!=2:continue
			var key:=[r.texture.get_instance_id(),r.uv,r.tint];groups[key]=int(groups.get(key,0))+1;sources+=1
		var counts:Array=groups.values();counts.sort()
		print("BATCH_OPPORTUNITY ",JSON.stringify({"yaw":j,"sources":sources,"groups":counts,"kinds":kinds}))
	root.remove_child(g);g.free();quit()

