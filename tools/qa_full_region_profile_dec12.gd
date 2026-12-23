extends SceneTree
func _initialize():call_deferred("run")
func sample(g,label:String,turn:bool,live:bool,seconds:float)->void:
	g.ecology_clock_enabled=live
	g.frame_profile_enabled=true;g.native_orbit_depth.profile_enabled=true
	g.set_ecology_speed(10.0)
	var start:=Time.get_ticks_usec();var last:=start;var frames:=0;var rows:Dictionary={};var maxima:Dictionary={};var costs:Array=[];var tick:int=g.fixed_clock_position();var draws:=0
	while Time.get_ticks_usec()-start<seconds*1000000.0:
		if turn:
			var t:=Time.get_ticks_usec()
			g.orbit_set_pose(float(t-start)/1000000.0*0.6,0.74,true)
			rows["pose"]=int(rows.get("pose",0))+Time.get_ticks_usec()-t
		await process_frame
		var now:=Time.get_ticks_usec()
		costs.append(float(now-last)/1000.0);last=now;frames+=1
		draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		for k in g.frame_profile:
			rows[k]=int(rows.get(k,0))+int(g.frame_profile[k]);maxima[k]=maxi(int(maxima.get(k,0)),int(g.frame_profile[k]))
		for k in g.native_orbit_depth.profile_rows:
			var key:String="depth_"+str(k)
			rows[key]=int(rows.get(key,0))+int(g.native_orbit_depth.profile_rows[k])
	var elapsed:=float(last-start)/1000000.0
	var mean:Dictionary={}
	for k in rows:mean[k]=float(rows[k])/maxi(1,frames)/1000.0
	costs.sort()
	print("FRAME_BREAKDOWN ",JSON.stringify({"case":label,"fps":frames/elapsed,"p95_ms":costs[clampi(ceili(costs.size()*0.95)-1,0,costs.size()-1)],"mean_stage_ms":mean,"max_us":maxima,"draws":float(draws)/frames,"speed":float(g.fixed_clock_position()-tick)/60.0/elapsed,"proxies":g.native_orbit_depth.proxies.size(),"casters":g.native_orbit_depth.solar.casters.size(),"plants":g.ecology_view.plants.size(),"admitted":g.ecology_view.resource_admitted.size(),"local":g.ecology_view.resource_local.size(),"active":g.ecology.animals.size()}))
	g.ecology_clock_enabled=false
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	g.orbit_set_pose(0.0,0.74)
	for i in range(10):await process_frame
	await sample(g,"static",false,false,5.0)
	await sample(g,"rotation",true,false,8.0)
	await sample(g,"live_rotation",true,true,10.0)
	root.remove_child(g);g.free();quit()

