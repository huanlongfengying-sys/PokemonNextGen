extends SceneTree
func _initialize():call_deferred("run")
func quantile(a:Array,q:float)->float:
	a.sort()
	return float(a[clampi(ceili(a.size()*q)-1,0,a.size()-1)]) if not a.is_empty() else 0.0
func fixed(w)->int:return int(w.minute/5)*w.realtime_clock_steps()+int(w.rt_subtick)
func sample(g,label:String,seconds:float,turn:bool)->Dictionary:
	var w=g.ecology
	g.set_ecology_speed(10.0);g.ecology_clock_enabled=true
	w.perf_collect=true
	var t0:=Time.get_ticks_usec();var last:=t0;var start_tick:=fixed(w);var window:=t0;var window_tick:=start_tick
	var frames:Array=[];var rates:Array=[];var stages:Dictionary={};var max_visible:=0;var initial:int=w.total_population();var max_active:int=w.animals.size();var owners:=0;var previous_owner:int=w.get_instance_id();var lease_frames:=0;var initial_commits:int=g.wild_scoped_lease_commits;var slow_frames:Array=[]
	while Time.get_ticks_usec()-t0<seconds*1000000.0:
		if turn:g.orbit_set_pose(float(Time.get_ticks_usec()-t0)/1000000.0*0.6,0.74,true)
		await process_frame
		var now:=Time.get_ticks_usec()
		var frame_ms:=float(now-last)/1000.0
		frames.append(frame_ms);last=now
		if g.simulation_owner.active():
			lease_frames+=1
			continue
		if frame_ms>100.0 and slow_frames.size()<30:
			slow_frames.append({"ms":frame_ms,"profile":g.frame_profile.duplicate(),"depth":g.native_orbit_depth.profile_rows.duplicate(),"view":g.ecology_view.view_profile_max.duplicate(),"dirty_resources":g.ecology_view.resource_gpu_dirty.size(),"resident_builds":g.native_orbit_depth.resident_resource_builds,"terrain_reconciles":g.native_orbit_depth.native_terrain_reconciles,"pending":not g.region_wild_pending.is_empty()})
		g.ecology_view.view_profile_max.clear()
		w=g.ecology
		if w.get_instance_id()!=previous_owner:
			owners+=1;previous_owner=w.get_instance_id();w.perf_collect=true
		max_visible=maxi(max_visible,g.ecology_view.actors.size());max_active=maxi(max_active,w.animals.size())
		for k in w.perf_times:stages[k]=int(stages.get(k,0))+int(w.perf_times[k])
		w.perf_times.clear()
		if now-window>=2000000:
			rates.append(float(fixed(w)-window_tick)*w.Motor.DT/(float(now-window)/1000000.0))
			window=now;window_tick=fixed(w)
	g.ecology_clock_enabled=false;g.simulation_finish();w=g.ecology
	var elapsed:=float(last-t0)/1000000.0
	var p95:=quantile(frames,0.95);var actual:float=float(fixed(w)-start_tick)*w.Motor.DT/elapsed
	var out:Dictionary={"case":label,"seconds":elapsed,"fps":frames.size()/elapsed,"p50_ms":quantile(frames,0.5),"p95_ms":p95,"p99_ms":quantile(frames,0.99),"max_ms":quantile(frames,1.0),"actual_speed":actual,"min_2s_speed":rates.min(),"clock_debt":w.rt_fraction,"population_start":initial,"population_end":w.total_population(),"max_active":max_active,"max_visible":max_visible,"owner_changes":owners,"stages":stages,"lease_frames":lease_frames,"migration_commits":g.wild_scoped_lease_commits-initial_commits,"slow_frames":slow_frames}
	print("SUSTAINED_RESULT ",JSON.stringify(out))
	return out
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.wild_scoped_lease_enabled=true;g.frame_profile_enabled=true
	root.add_child(g);await process_frame
	g.orbit_capture(false);g.orbit_set_pose(0.0,0.74)
	for i in range(8):await process_frame
	if not is_instance_valid(g.native_orbit_depth) or not g.native_orbit_depth.active:quit(2);return
	g.ecology.perf_collect=true
	g.native_orbit_depth.profile_enabled=true
	g.ecology_view.view_profile_enabled=true
	var a:=await sample(g,"static_10x",18.0,false)
	var b:=await sample(g,"rotate_10x",18.0,true)
	var ok:bool=a.fps>=60.0 and b.fps>=60.0 and a.p95_ms<=16.667 and b.p95_ms<=16.667 and a.actual_speed>=9.8 and b.actual_speed>=9.8 and a.min_2s_speed>=9.5 and b.min_2s_speed>=9.5
	root.remove_child(g);g.free();quit(0 if ok else 1)

