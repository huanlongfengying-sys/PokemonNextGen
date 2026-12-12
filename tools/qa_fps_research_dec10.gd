extends SceneTree
func _initialize():call_deferred("run")
func quantile(a:Array,q:float)->float:
	a.sort()
	return float(a[clampi(ceili(a.size()*q)-1,0,a.size()-1)]) if not a.is_empty() else 0.0
func sample(g,label:String,seconds:float,turn:bool=false,clock:bool=false,manual:bool=false)->void:
	var d=g.native_orbit_depth;var w=g.ecology
	g.ecology_clock_enabled=clock
	g.set_process(not manual)
	var start:=Time.get_ticks_usec();var previous:=start;var frames:Array=[];var syncs:Array=[];var stages:Dictionary={}
	var t0:int=w.mixed_tick()
	while Time.get_ticks_usec()-start<seconds*1000000.0:
		await process_frame
		var now:=Time.get_ticks_usec();frames.append(float(now-previous)/1000.0);previous=now
		if turn:g.orbit_set_pose(float(now-start)/1000000.0*0.6,0.74)
		if manual:
			var tick:=Time.get_ticks_usec()
			d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			syncs.append(float(Time.get_ticks_usec()-tick)/1000.0)
		for k in w.perf_times:stages[k]=int(stages.get(k,0))+int(w.perf_times[k])
		w.perf_times.clear()
	var elapsed:=float(Time.get_ticks_usec()-start)/1000000.0
	print("FPS_PROFILE ",JSON.stringify({"case":label,"seconds":elapsed,"frames":frames.size(),"fps":frames.size()/elapsed,"p50":quantile(frames,0.5),"p95":quantile(frames,0.95),"max":quantile(frames,1.0),"depth_sync_p50":quantile(syncs,0.5),"depth_sync_p95":quantile(syncs,0.95),"proxies":d.proxies.size(),"casters":d.solar.casters.size() if is_instance_valid(d.solar) else 0,"plants":g.ecology_view.plants.size(),"actors":w.animals.size(),"remote":g.region_surface_nodes.size(),"actual_speed":float(w.mixed_tick()-t0)*w.Motor.DT/elapsed,"ecology_minutes_per_second":float(w.mixed_tick()-t0)*5.0/float(w.realtime_clock_steps())/elapsed,"stages":stages}))
	g.ecology_clock_enabled=false;g.set_process(true)
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74)
	g.ecology.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	for i in range(8):await process_frame
	var d=g.native_orbit_depth
	if not is_instance_valid(d) or not d.active:quit(2);return
	g.ecology.perf_collect=true
	await sample(g,"normal_paused",4)
	await sample(g,"rotate_paused",4,true)
	await sample(g,"depth_only",4,false,false,true)
	if is_instance_valid(d.solar):
		d.solar.enabled=false
		await sample(g,"depth_only_no_shadow_diagnostic",4,false,false,true)
		d.solar.enabled=true
	g.set_ecology_speed(10.0)
	await sample(g,"live_10x",6,false,true)
	quit()
