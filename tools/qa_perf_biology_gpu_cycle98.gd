extends SceneTree
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
func _initialize()->void:call_deferred("run")
func percentile(values:Array,p:float)->float:
	if values.is_empty():return 0.0
	values.sort()
	return float(values[clampi(ceili(float(values.size())*p)-1,0,values.size()-1)])
func sample(enabled:bool,seconds:float=7.0,profile:bool=true,default_policy:bool=false,speed:float=10.0,rotate:bool=false)->Dictionary:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var initial_entry:bool="--initial-orbit" in OS.get_cmdline_user_args()
	if initial_entry:game.input_enabled=true
	var prepare_start:=Time.get_ticks_usec()
	var saved_city:bool="--saved-city" in OS.get_cmdline_user_args()
	if saved_city:
		var prior:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
		if not prior is Dictionary or not game.apply_snapshot(prior.snapshot):root.remove_child(game);game.free();return {"ok":false}
		if int(game.ecology.minute/5)*game.ecology.realtime_clock_steps()+game.ecology.rt_subtick-int(prior.origin)!=int(prior.steps):root.remove_child(game);game.free();return {"ok":false}
		var body:Dictionary=game.native_avatar.body(game)
		game.auto_player.reset(game,not body.is_empty() and body.get("alive",false) and body.get("hp",0)>0)
	elif not Dense.prepare(game):root.remove_child(game);game.free();return {"ok":false}
	game.input_enabled=false
	await process_frame
	# Report actual initial presentation ownership, not a command-line
	# label. The total fixture preparation time remains separately measured.
	initial_entry=game.orbit_continuous
	var prepare_ms:=float(Time.get_ticks_usec()-prepare_start)/1000.0
	var w=game.ecology
	var legacy_faces:bool="--legacy-structural-faces" in OS.get_cmdline_user_args()
	if legacy_faces:w.set_meta("exact_ground_face_merge",false)
	if "--legacy-volume-scope" in OS.get_cmdline_user_args():game.ecology_view.resource_make_reuse_enabled=false;game.ecology_view.unchanged_roof_dispatch_enabled=false
	if "--legacy-plain-building" in OS.get_cmdline_user_args():game.ecology_view.plain_building_dispatch_enabled=false
	if "--legacy-donors" in OS.get_cmdline_user_args():game.ecology_view.delta_resource_make_enabled=false;game.ecology_view.lazy_cpu_donors_enabled=false
	if "--legacy-profile" in OS.get_cmdline_user_args():w.set_meta("exact_render_profile_memo",false)
	if "--legacy-packed-top" in OS.get_cmdline_user_args():w.set_meta("native_packed_top",false)
	if not default_policy:w.set_meta("biology_packed_admission",enabled)
	w.perf_collect=profile;w.set_meta("detailed_perf",profile)
	game.set_ecology_speed(speed)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lease-budget-us="):game.simulation_budget_usec=clampi(int(arg.trim_prefix("--lease-budget-us=")),1000,30000)
	var orbit_enter_ms:=-1.0
	if rotate and "--warm-orbit" in OS.get_cmdline_user_args():
		var cold_profile:bool="--cold-profile" in OS.get_cmdline_user_args()
		if cold_profile:game.ecology_view.view_profile_enabled=true;game.ecology_view.view_profile_max.clear()
		if "--legacy-water-fill" in OS.get_cmdline_user_args():w.set_meta("exact_water_prefilled",false)
		var enter:=Time.get_ticks_usec();game.orbit_set_pose(0.0,0.74)
		await process_frame
		orbit_enter_ms=float(Time.get_ticks_usec()-enter)/1000.0
		if cold_profile:
			var v=game.ecology_view;var expected:Dictionary={}
			for value in w.water_cells.values():
				var p:Vector2i=w.pos(value);var spec:Array=v.Terrain.water_spec(w,p)
				expected[p]=Vector4i(spec[0],spec[1],spec[2],spec[3])
			var bad:=0
			for p in expected:
				if v.native_ground_specs.get(p)!=expected[p]:bad+=1
			print("COLD_PROFILE ",JSON.stringify({"ms":orbit_enter_ms,"stages":v.view_profile_max,"water_skips":v.water_prefilled_skips,"water_cells":expected.size(),"bad":bad}))
			v.view_profile_enabled=false
			if bad>0:root.remove_child(game);game.free();return {"ok":false}
		for i in range(8):await process_frame
		if "--legacy-structure-owner" in OS.get_cmdline_user_args():game.native_orbit_depth.native_structure_region_enabled=false;game.sync_native_orbit_depth()
		if "--legacy-physical-scope" in OS.get_cmdline_user_args():game.native_orbit_depth.retain_physical_scope_enabled=false
		if "--legacy-volume-scope" in OS.get_cmdline_user_args():game.native_orbit_depth.physical_volume_reuse_enabled=false
		if legacy_faces:
			game.native_orbit_depth.physical_face_instances_enabled=false;game.native_orbit_depth.physical_face_reuse_enabled=false;game.sync_native_orbit_depth()
			await process_frame
	var initial_chunks:int=game.ecology_view.orbit_mesh.chunks.size() if is_instance_valid(game.ecology_view.orbit_mesh) else 0
	var initial_pending:int=game.ecology_view.orbit_mesh.dirty.size() if is_instance_valid(game.ecology_view.orbit_mesh) else 0
	# Compare the same compact identity fields on both sides of the
	# production JSON boundary, including numeric type conversion.
	var initial:Dictionary=game.RegionSession.compact_directory_state(w.snapshot()).animals
	initial=JSON.parse_string(JSON.stringify(initial))
	var before:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
	var frames:Array=[];var times:Dictionary={};var started:=Time.get_ticks_usec();var previous:=started
	var initial_publications:int=game.simulation_publications;var initial_held:int=game.simulation_held_frames
	var last_yaw:float=game.orbit_yaw;var pose_frames:=0;var peak_debt:=0.0
	var rates:Array=[];var window:=started;var window_clock:=before
	var render_detail:bool="--render-detail" in OS.get_cmdline_user_args();var render_samples:Array=[]
	if render_detail:
		game.frame_profile_enabled=true;game.native_orbit_depth.profile_enabled=true;game.ecology_view.view_profile_enabled=true
	game.simulation_peak_recorded_debt=0.0;game.simulation_published_clock=before
	game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-started<int(seconds*1000000.0):
		if rotate:game.orbit_set_pose(float(Time.get_ticks_usec()-started)/1000000.0*0.6,0.74,true)
		await process_frame
		var now:=Time.get_ticks_usec();frames.append(float(now-previous)/1000.0);previous=now
		if game.orbit_yaw!=last_yaw:pose_frames+=1;last_yaw=game.orbit_yaw
		var at:int=game.simulation_published_clock
		if not game.simulation_owner.active():
			peak_debt=maxf(peak_debt,w.rt_fraction)
			at=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
			for k in w.perf_times:times[k]=int(times.get(k,0))+int(w.perf_times[k])
			w.perf_times.clear()
		if now-window>=5000000:
			if render_detail:
				var d=game.native_orbit_depth;var faces:=0;var materials:Dictionary={}
				for row in d.all_proxy_rows():
					if row.get("direct_volume",false) or row.source is Polygon2D and row.source.has_meta("world_face"):
						faces+=1
						if not row.batched:materials[row.material.get_instance_id()]=true
				var probe:Dictionary={"faces":faces,"face_materials":materials.size(),"physical_groups":d.batch.all_groups().keys().filter(func(k):return k.size()>6 and k[6]=="physical").size(),"structure_rows":d.native_structure_rows.size(),"structure_groups":d.batch.structure_groups.size(),"structure_materials":d.batch.structure_materials.size(),"structure_dispatches":d.batch.structure_dispatches,"structure_visits":d.native_structure_visits,"main_draws":d.buffer.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"shadow_draws":d.solar.buffer.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"fallback_reasons":game.simulation_fallback_reasons.duplicate(),"view_max":game.ecology_view.view_profile_max.duplicate(),"volume_reused":d.physical_volume_faces_reused,"make_reuses":game.ecology_view.resource_make_reuses,"roof_skips":game.ecology_view.unchanged_roofs,"tree_skips":game.ecology_view.unchanged_trees,"pose_only":game.ecology_view.building_pose_only,"frame_stages":game.frame_profile.duplicate(),"depth_stages":d.profile_rows.duplicate()}
				render_samples.append(probe);print("RENDER_DETAIL ",JSON.stringify(probe));game.ecology_view.view_profile_max.clear()
			rates.append(float(at-window_clock)*w.Motor.DT/(float(now-window)/1000000.0));window=now;window_clock=at
	game.ecology_clock_enabled=false;game.simulation_finish()
	if game.ecology!=w:root.remove_child(game);game.free();return {"ok":false,"owner_changed":true}
	if w.biology_pending():w.advance_biology()
	for k in w.perf_times:times[k]=int(times.get(k,0))+int(w.perf_times[k])
	var elapsed:=float(Time.get_ticks_usec()-started)/1000000.0
	var after:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
	var over100:=0
	for ms in frames:
		if ms>100.0:over100+=1
	var result:Dictionary={"ok":true,"packed_override":not default_policy,"packed":w.get_meta("biology_packed_admission",false),"target":speed,"rotate":rotate,"population":w.animals.size(),"seconds":elapsed,"frames":frames.size(),"actual":float(after-before)*w.Motor.DT/elapsed,"minute":w.minute,"p95_ms":percentile(frames,0.95),"p99_ms":percentile(frames,0.99),"max_ms":percentile(frames,1.0),"over100":over100,"uses":int(w.get_meta("biology_packed_admission_uses",0)),"nutrition_us":int(times.get("decision_nutrition",0)),"landing_us":int(times.get("detail_landing_context",0)),"mask_us":int(times.get("detail_ground_mask",0)),"simulation_us":int(times.get("motor_execution",0))+int(times.get("realtime_combat",0))}
	var all:Dictionary=w.snapshot().animals
	result.saved_city=saved_city;result.checkpoint_written=false
	result.legacy_faces=legacy_faces;result.render_samples=render_samples
	result.initial_population=initial.size();result.total_population=all.size();result.fps=float(frames.size())/elapsed;result.perf_us=times;result.parked_records=w.habitat_records.size()
	result.pose_fps=float(pose_frames)/elapsed;result.publication_fps=float(game.simulation_publications-initial_publications)/elapsed
	result.plain_building_skips=game.ecology_view.unchanged_plain_buildings;result.resource_make_full_scans=game.ecology_view.resource_make_full_scans;result.resource_make_delta_visits=game.ecology_view.resource_make_delta_visits;result.resource_make_candidates=game.ecology_view.resource_make_candidates;result.donors=game.ecology_view.plants.size();result.top_template_hits=game.ecology_view.orbit_mesh.top_template_hits if is_instance_valid(game.ecology_view.orbit_mesh) else 0;result.top_template_misses=game.ecology_view.orbit_mesh.top_template_misses if is_instance_valid(game.ecology_view.orbit_mesh) else 0;result.fixture_prepare_ms=prepare_ms;result.initial_orbit=initial_entry;result.orbit_enter_ms=orbit_enter_ms;result.lease_budget=game.simulation_budget_usec;result.held_frames=game.simulation_held_frames-initial_held;result.max_debt_observed=maxf(game.simulation_peak_recorded_debt,maxf(peak_debt,w.rt_fraction));result.debt=w.rt_fraction;result.debt_samples_complete=game.simulation_held_frames==initial_held;result.lease_boundary_peak_recorded=true;result.rates=rates;result.rate_source="completed_publication_clock"
	result.initial_chunks=initial_chunks;result.initial_pending=initial_pending
	result.final_chunks=game.ecology_view.orbit_mesh.chunks.size() if is_instance_valid(game.ecology_view.orbit_mesh) else 0
	result.final_pending=game.ecology_view.orbit_mesh.dirty.size() if is_instance_valid(game.ecology_view.orbit_mesh) else 0
	var snapshot:Dictionary=JSON.parse_string(JSON.stringify(game.snapshot()))
	# A legitimate regional departure changes the owner, not the UID.
	# Use the same canonical compact directory as native envelope validation.
	var meta:Dictionary=snapshot.regional_world
	var states:Dictionary={meta.active:game.RegionSession.compact_directory_state(snapshot.ecology)}
	for id in meta.dormant:
		var saved:Variant=game.RegionSession.decode(meta.dormant[id])
		if saved is Dictionary:states[id]=game.RegionSession.compact_directory_state(saved)
	var directory:Dictionary=game.RegionSession.identity_directory(states)
	var missing:Array=[];var migrated:Array=[];var changed:Array=[]
	for uid in initial:
		var id:String=directory.get("owners",{}).get(uid,"")
		if id=="":missing.append(uid);continue
		var current:Dictionary=states[id].animals.get(uid,states[id].population_retired.get(uid,{}))
		var original:Dictionary=initial[uid]
		if current!=original:
			if changed.is_empty():print("IDENTITY_DIFF ",uid," ",original," ",current)
			changed.append(uid)
		if id!=meta.active:migrated.append({"uid":uid,"region":id})
	result.active_retained=initial.keys().all(func(uid):return snapshot.ecology.animals.has(uid) or snapshot.ecology.get("population_retired",{}).has(uid))
	result.retained=directory.get("ok",false) and missing.is_empty() and changed.is_empty()
	result.missing_uids=missing;result.migrated_uids=migrated;result.changed_identities=changed
	result.restored=game.RegionSession.validate_envelope(snapshot.regional_world,snapshot.ecology) and game.apply_snapshot(snapshot)
	root.remove_child(game);game.free();return result
func run()->void:
	if DisplayServer.get_name()=="headless":quit(1);return
	var args:=OS.get_cmdline_user_args()
	var seconds:=7.0;var speed:=10.0;var rotate:bool="--rotate" in args
	for arg in args:
		if arg.begins_with("--seconds="):seconds=clampf(float(arg.trim_prefix("--seconds=")),1.0,600.0)
		if arg.begins_with("--speed="):speed=float(arg.trim_prefix("--speed="))
	if speed not in [1.0,3.0,5.0,10.0]:quit(2);return
	if "--packed-only" in args or "--default-only" in args:
		var row:Dictionary=await sample(true,seconds,not "--no-profile" in args,"--default-only" in args,speed,rotate)
		print("PARTNER_DENSE_SPEED ",JSON.stringify(row))
		var passed:bool=row.get("ok",false) and row.get("restored",false) and row.get("retained",false) and row.actual>=speed*0.98 and row.fps>=60 and row.p95_ms<=16.667 and row.max_ms<100 and (not rotate or (row.pose_fps>=60 and (not row.initial_orbit) and (row.orbit_enter_ms<0 or row.orbit_enter_ms<100)))
		quit(0 if passed else 1);return
	var original:Dictionary=await sample(false,seconds,true,false,speed,rotate)
	var packed:Dictionary=await sample(true,seconds,true,false,speed,rotate)
	print("BIO_PACK_GPU_ORIGINAL ",JSON.stringify(original))
	print("BIO_PACK_GPU_CANDIDATE ",JSON.stringify(packed))
	quit(0 if original.get("ok",false) and packed.get("ok",false) and int(packed.get("uses",0))>0 else 1)
