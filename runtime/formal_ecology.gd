extends "res://runtime/overworld.gd"
const OrbitProjection=preload("res://runtime/ecology/ecology_heightfield.gd")
const RegionSurface=preload("res://runtime/ecology/ecology_region_surface.gd")
const NativeOrbitDepth=preload("res://runtime/ecology/ecology_orbit_depth.gd")
var native_orbit_depth:Node2D
const SimulationOwner=preload("res://runtime/ecology/ecology_simulation_owner.gd")
# Enabled after native equivalence and callback-ownership verification.
var simulation_owner_enabled:=true
var simulation_owner=SimulationOwner.new()
const RenderPublication=preload("res://runtime/ecology/ecology_render_publication.gd")
var independent_render_enabled:=true
var render_publication=RenderPublication.new()
var independent_render_frames:=0
var independent_pose_requested:=false
var independent_publication_ready:=false
func simulation_render_frame(_delta:float)->bool:
	if not independent_render_enabled or not independent_publication_ready or simulation_pose==null or render_publication.camera_model==null or not is_instance_valid(ecology_view):return false
	var published=render_publication.camera_model
	if render_publication.camera_source!=ecology.get_instance_id():return false
	var pose:Array=simulation_pose
	# The requested camera state is presentation-only. The live model is
	# not read or changed during this pass, including player anchor/support.
	orbit_yaw=fposmod(float(pose[0]),TAU);orbit_pitch=clampf(float(pose[1]),OrbitProjection.MIN_VIEW_PITCH,1.0)
	orbit_turn=posmod(roundi(orbit_yaw/(PI/2.0)),4)
	published.set_meta("presentation_continuous",true);published.set_meta("presentation_yaw",orbit_yaw);published.set_meta("presentation_pitch",orbit_pitch);published.set_meta("presentation_turn",orbit_turn)
	player.position=OrbitProjection.project(published,render_publication.camera_anchor,Vector2(16,32),render_publication.camera_support)
	camera.force_update_scroll()
	# Synchronous pose only. No gameplay reads, actor resubmission or
	# invalidation of the view's membership caches while the worker runs.
	var original=ecology_view.world
	ecology_view.world=published
	ecology_view.player.position=player.position
	native_orbit_depth.set_pose()
	ecology_view.world=original
	independent_render_frames+=1
	return true

var simulation_schedule:=false
var simulation_budget_usec:=24000
var simulation_completed:Dictionary={}
var simulation_reader_modes:Dictionary={}
var simulation_inputs:Array[InputEvent]=[]
var simulation_pose:Variant=null
var simulation_speed:Variant=null
var simulation_held_frames:=0
var simulation_physics_elapsed:=0.0
var simulation_visual_elapsed:=0.0
var simulation_input_replays:=0
var simulation_publications:=0
var simulation_worker_usec:=0
# Publish scalar clock/debt with ownership transfer. A reader must
# never inspect the worker's mutable world to measure actual progress.
var simulation_published_clock:=-1
var simulation_published_debt:=0.0
var simulation_peak_recorded_debt:=0.0
# Optional acceptance observer. Called only after exclusive model ownership
# returns; no diagnostic scan, serialization or second state during play.
var simulation_commit_observer:Callable
var simulation_fallback_reasons:Dictionary={}
func simulation_lease_blocker()->String:
	if not simulation_owner_enabled or not orbit_continuous or ecology==null or not ecology_clock_enabled or autosave_suspended or not ecology.expanded_formal_kanto or not is_ecology_map(map_id) or observation_mode:return "mode"
	if busy:return "busy"
	if dialog_open or primary_panel_open():return "panel"
	if not is_instance_valid(ecology_view) or not is_instance_valid(native_orbit_depth) or not native_orbit_depth.active:return "view"
	if not region_pending.is_empty():return "transition"
	if not region_wild_pending.is_empty():
		# The IPC worker operates only on immutable dormant snapshots.
		# Its receipt is still polled/validated on the main thread AFTER
		# the local simulation lease returns. A real live-owner transfer
		# or travel retains the original transaction exclusion.
		var job:Dictionary=region_wild_pending
		var remote_only:bool=job.get("async",false) and job.get("from",region_active)!=region_active and (job.get("kind","")=="remote_transfer" and job.get("id",region_active)!=region_active or job.get("kind","")=="remote_reject" and job.get("id","")==region_active)
		if not remote_only:return "transition"
	if not ecology.get_signal_connection_list("ecology_receipt").is_empty():return "receipt_listener"
	if (is_instance_valid(trainer_menu) and trainer_menu.visible) or (is_instance_valid(player_ball_menu) and player_ball_menu.visible):return "trainer_menu"
	if (is_instance_valid(movement) and movement.is_running()) or (is_instance_valid(player_pose_tween) and player_pose_tween.is_running()):return "tween"
	return ""
func simulation_can_lease()->bool:return simulation_lease_blocker()==""
func simulation_pause_readers()->void:
	# Only callbacks that actually read the model are suspended. Native
	# viewport rendering, GPU animation and independent visual nodes stay live.
	for n in [ecology_view,climate_rain,trade_view,craft_view,storage_view,player_energy_view,player_bag_view]:
		if is_instance_valid(n) and n.is_processing():
			simulation_reader_modes[n]=true;n.set_process(false)
func simulation_release(receipt:Dictionary)->void:
	if receipt.is_empty():return
	if receipt.get("kind","")=="transaction":
		# Publish both regions before any callback or save can see the
		# transferred actor. The lease has already been returned.
		var payload:Dictionary=receipt.payload
		if not payload.get("ready",false):
			region_wild_pending.clear();busy=false;region_migration_cooldown=2.0
		else:
			region_wild_pending.source=payload.source;region_wild_pending.model=payload.model
			region_wild_pending.lease_receipt=payload
			pump_wild_transition()
	for n in simulation_reader_modes:
		if is_instance_valid(n):n.set_process(true)
	simulation_reader_modes.clear()
	simulation_completed={"flags":int(simulation_completed.get("flags",0))|int(receipt.flags),"steps":int(simulation_completed.get("steps",0))+int(receipt.steps)}
	simulation_publications+=1;simulation_worker_usec+=int(receipt.elapsed_usec)
	if ecology!=null:
		simulation_published_clock=fixed_clock_position()
		simulation_published_debt=ecology.rt_fraction
		simulation_peak_recorded_debt=maxf(simulation_peak_recorded_debt,ecology.rt_fraction)
		if simulation_commit_observer.is_valid():simulation_commit_observer.call()
	if int(receipt.flags)!=0:live_view_dirty=true;live_save_dirty=true
func simulation_try_acquire()->bool:
	if not simulation_owner.active():return true
	var receipt:=simulation_owner.poll()
	if receipt.is_empty():return false
	simulation_release(receipt)
	return true
func simulation_finish()->void:
	if simulation_owner.active():simulation_release(simulation_owner.finish())
func simulation_replay()->void:
	if simulation_speed!=null:
		var value:float=simulation_speed;simulation_speed=null;set_ecology_speed(value)
	if simulation_pose!=null:
		var pose:Array=simulation_pose;simulation_pose=null;orbit_set_pose(pose[0],pose[1],true)
	var inputs:=simulation_inputs;simulation_inputs=[]
	for event in inputs:
		if is_inside_tree():
			simulation_input_replays+=1;get_viewport().push_input(event,true)
	if simulation_physics_elapsed>0.0:
		var elapsed:=simulation_physics_elapsed;simulation_physics_elapsed=0.0
		_physics_process(elapsed)
func execute_live_frame(seconds:float,budget_usec:int)->Dictionary:
	var completed:=simulation_completed;simulation_completed={}
	var blocker:=simulation_lease_blocker()
	if blocker=="":
		ecology.rt_fraction+=seconds;simulation_schedule=true
		return {"flags":int(completed.get("flags",0)),"steps":int(completed.get("steps",0))}
	var out:=super.execute_live_frame(seconds,budget_usec)
	if frame_profile_enabled:simulation_fallback_reasons[blocker]=int(simulation_fallback_reasons.get(blocker,0))+1
	out.flags=int(out.flags)|int(completed.get("flags",0));out.steps=int(out.steps)+int(completed.get("steps",0))
	return out
func simulation_submit()->void:
	if not simulation_schedule:return
	simulation_schedule=false
	if not simulation_can_lease() or (ecology.rt_fraction<ecology.Motor.DT and not ecology.biology_pending()):return
	independent_publication_ready=independent_render_enabled and (orbit_mouse or independent_pose_requested)
	independent_pose_requested=false
	if independent_publication_ready:render_publication.capture_camera(ecology,native_avatar.uid,cell)
	simulation_published_clock=fixed_clock_position()
	simulation_peak_recorded_debt=maxf(simulation_peak_recorded_debt,ecology.rt_fraction)
	simulation_pause_readers()
	if not simulation_owner.start(ecology,simulation_budget_usec):
		for n in simulation_reader_modes:
			if is_instance_valid(n):n.set_process(true)
		simulation_reader_modes.clear()
func set_ecology_speed(value:float)->void:
	if simulation_owner.active():simulation_speed=value;return
	super.set_ecology_speed(value)

var orbit_turn:=0
var orbit_yaw:=0.0
var orbit_pitch:=0.70
var orbit_continuous:=false
var orbit_mouse:=false
var orbit_motion:=Vector2.ZERO
var orbit_started:=false
var orbit_hint:Label
var orbit_ghost:Sprite2D
var orbit_backdrop:ColorRect
var orbit_grid_intent:Dictionary={}
var region_surface_origin:=""
var region_surface_world:=0
var region_surface_clock:=0.0
var region_surface_pose:=Vector2(INF,INF)
var region_surface_focus:=Vector2.INF
var region_surface_wanted:Dictionary={}
var region_surface_cache:Dictionary={}
var region_surface_nodes:Dictionary={}
var region_surface_pending:Dictionary={}
var region_terrain_thread:Thread
var region_terrain_job:Dictionary={}
var region_terrain_prepared:Dictionary={}
var region_terrain_epoch:=0
var region_terrain_prefetch_enabled:=true
# Region rendering is exclusive. No distant preview mesh, atlas donor
# or shadow owner is allocated from camera direction.
var current_region_render_only:=true
const ORBIT_PIXELS_PER_TURN:=110.0
func orbit_available()->bool:
	return ecology!=null and ((is_instance_valid(ecology_view) and is_ecology_map(map_id)) or (is_instance_valid(cave_view) and is_cave_map(map_id)))
func orbit_capture(enabled:bool)->void:
	if not enabled and orbit_mouse:orbit_flush_input()
	orbit_mouse=enabled and input_enabled and orbit_available() and not primary_panel_open()
	orbit_motion=Vector2.ZERO
	if orbit_mouse and not orbit_continuous:orbit_set_pose(float(orbit_turn)*PI/2.0,orbit_pitch)
	if DisplayServer.get_name()!="headless":Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if orbit_mouse else Input.MOUSE_MODE_VISIBLE
func orbit_center()->void:
	if not orbit_available():return
	if not is_instance_valid(orbit_backdrop):
		var background:=CanvasLayer.new();background.layer=-100;add_child(background)
		orbit_backdrop=ColorRect.new();orbit_backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE;background.add_child(orbit_backdrop)
		orbit_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_orbit_sky()
	camera.position_smoothing_enabled=false;camera.offset=Vector2.ZERO
	camera.limit_left=-10000000;camera.limit_top=-10000000;camera.limit_right=10000000;camera.limit_bottom=10000000
	camera.reset_smoothing();camera.force_update_scroll()
func refresh_orbit_sky()->void:
	if not is_instance_valid(orbit_backdrop) or ecology==null:return
	if is_cave_map(map_id):orbit_backdrop.color=Color.BLACK;return
	var sky:=Climate.celestial(ecology);var light:=Climate.tint(ecology).get_luminance()
	var day:=Color(0.49,0.72,0.89)
	if sky.weather in ["cloud","rain","storm","snow","blizzard"]:day=Color(0.52,0.61,0.66)
	var night:=Color(0.018,0.030,0.068).lerp(Color(0.11,0.16,0.24),float(sky.moonlight))
	orbit_backdrop.color=night.lerp(day,smoothstep(0.12,0.75,light))
func clear_region_surfaces()->void:
	region_terrain_epoch+=1;region_terrain_prepared.clear()
	for node in region_surface_pending.values():
		if is_instance_valid(node):node.queue_free()
	region_surface_pending.clear()
	for node in region_surface_nodes.values():
		if is_instance_valid(node):node.hide();node.queue_free()
	region_surface_nodes.clear();region_surface_cache.clear();region_surface_wanted.clear();region_surface_clock=0.0
	region_surface_pose=Vector2(INF,INF);region_surface_focus=Vector2.INF
func poll_region_terrain()->void:
	if region_terrain_thread==null or region_terrain_thread.is_alive():return
	var payload:Variant=region_terrain_thread.wait_to_finish();region_terrain_thread=null
	var id:String=region_terrain_job.id
	if region_terrain_job.epoch==region_terrain_epoch and not region_dormant.has(id) and payload is Dictionary and not payload.is_empty():region_terrain_prepared[id]=payload
	region_terrain_job.clear()
func prefetch_region_terrain()->void:
	if not region_terrain_prefetch_enabled or region_terrain_thread!=null:return
	var candidates:Array=[];var center:=RegionAtlas.point(region_active);var size:=Vector2(ecology.map_width,ecology.map_height)
	for y in range(-1,2):
		for x in range(-1,2):
			if x==0 and y==0:continue
			var id:=RegionAtlas.key(center+Vector2i(x,y))
			if not RegionAtlas.valid_id(id) or id==RegionAtlas.ANCHOR or region_dormant.has(id) or region_terrain_prepared.has(id):continue
			var rect:=Rect2(Vector2(x,y)*size,size);var p:=Vector2(cell);var nearest:=p.clamp(rect.position,rect.end)
			candidates.append({"id":id,"distance":p.distance_squared_to(nearest)})
	if candidates.is_empty():return
	candidates.sort_custom(func(a,b):return a.distance<b.distance)
	var id:String=candidates[0].id;var dims:=RegionAtlas.dimensions(id)
	region_terrain_job={"id":id,"epoch":region_terrain_epoch};region_terrain_thread=Thread.new()
	if region_terrain_thread.start(RegionSurface.capture_virgin.bind(RegionSession.model(id),RegionSurface.rect_data(Rect2i(Vector2i.ZERO,dims))),Thread.PRIORITY_LOW)!=OK:
		region_terrain_thread=null;region_terrain_job.clear()
func region_surface_tick(delta:float)->void:
	if current_region_render_only:
		if not region_surface_nodes.is_empty() or not region_surface_pending.is_empty() or not region_surface_wanted.is_empty() or not region_surface_cache.is_empty() or not region_terrain_prepared.is_empty():clear_region_surfaces()
		poll_region_terrain()
		return
	if not orbit_continuous or not is_instance_valid(ecology_view) or not is_ecology_map(map_id):
		if not region_surface_nodes.is_empty() or not region_surface_wanted.is_empty():clear_region_surfaces()
		return
	if region_surface_origin!=region_active or region_surface_world!=ecology.get_instance_id():
		clear_region_surfaces();region_surface_origin=region_active;region_surface_world=ecology.get_instance_id()
	poll_region_terrain()
	region_surface_clock-=delta
	var viewport:Rect2=ecology_view.camera_pixel_rect()
	var pose:=Vector2(orbit_yaw,orbit_pitch)
	var native_billboards:bool=is_instance_valid(native_orbit_depth) and native_orbit_depth.active and native_orbit_depth.view==ecology_view and native_orbit_depth.world_billboards_enabled and native_orbit_depth.batch_enabled and native_orbit_depth.shared_pose_enabled
	if absf(angle_difference(region_surface_pose.x,pose.x))>0.04 or absf(region_surface_pose.y-pose.y)>0.015 or region_surface_focus.distance_squared_to(viewport.get_center())>4096.0:region_surface_clock=0.0
	var size:=Vector2i(ecology.map_width,ecology.map_height)
	if region_surface_clock<=0.0:
		region_surface_clock=0.25;region_surface_wanted.clear()
		region_surface_pose=pose;region_surface_focus=viewport.get_center()
		# Prefetch a full camera margin before the edge reaches the screen.
		var rect:Rect2=ecology_view.camera_pixel_rect(320)
		rect.size.y+=OrbitProjection.MAX_DISPLAY_HEIGHT
		var lo_world:=Vector2.INF;var hi_world:=-Vector2.INF
		for point in [rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]:
			var q:=OrbitProjection.plane_unproject(ecology,point-Vector2(16,16))/32.0
			lo_world=lo_world.min(q);hi_world=hi_world.max(q)
		var lo_cell:=Vector2i(lo_world.floor())-Vector2i.ONE*2
		var hi_cell:=Vector2i(hi_world.ceil())+Vector2i.ONE*2
		var envelope:=Rect2i(lo_cell,hi_cell-lo_cell)
		var lo_region:=Vector2i((Vector2(lo_cell)/Vector2(size)).floor())
		var hi_region:=Vector2i((Vector2(hi_cell-Vector2i.ONE)/Vector2(size)).floor())
		for dy in range(lo_region.y,hi_region.y+1):
			for dx in range(lo_region.x,hi_region.x+1):
				if dx==0 and dy==0:continue
				var d:=Vector2i(dx,dy);var id:=RegionAtlas.key(RegionAtlas.point(region_active)+d)
				if not RegionAtlas.valid_id(id):continue
				var origin:=size*d;var area:=envelope.intersection(Rect2i(origin,size))
				if not area.has_area():continue
				var native_size:Vector2i=RegionAtlas.dimensions(id);var ratio:=Vector2(native_size)/Vector2(size)
				var lo:=Vector2i((Vector2(area.position-origin)*ratio).floor());var hi:=Vector2i((Vector2(area.end-origin)*ratio).ceil())
				var local:=Rect2i(lo,hi-lo).intersection(Rect2i(Vector2i.ZERO,native_size))
				if local.has_area():region_surface_wanted[id]={"area":local,"offset":Vector2(origin)*32.0,"scale":Vector2(size)/Vector2(native_size)}
		for id in region_surface_nodes.keys():
			if region_surface_wanted.has(id):continue
			var node:Variant=region_surface_nodes[id]
			if is_instance_valid(node):node.hide();node.queue_free()
			region_surface_nodes.erase(id)
		for id in region_surface_pending.keys():
			if region_surface_wanted.has(id):continue
			if is_instance_valid(region_surface_pending[id]):region_surface_pending[id].queue_free()
			region_surface_pending.erase(id)
		for id in region_surface_cache.keys():
			if region_surface_cache.size()>12 and not region_surface_wanted.has(id):region_surface_cache.erase(id)
	var built:=false
	var candidates:=region_surface_wanted.keys()
	candidates.sort_custom(func(a,b):return region_surface_distance(a,viewport)<region_surface_distance(b,viewport))
	for id in candidates:
		var row:Dictionary=region_surface_cache.get(id,{})
		var desired:Dictionary=region_surface_wanted[id];var node:Variant=region_surface_nodes.get(id)
		var initial:=not is_instance_valid(node)
		if not is_instance_valid(node):region_surface_nodes.erase(id);node=null
		if not built and not region_dormant.has(id) and (row.is_empty() or (row.source.begins_with("terrain:") and not RegionSurface.as_rect(row.payload.area).encloses(desired.area))):
			var started:=Time.get_ticks_usec();var area:Rect2i=desired.area.grow(6)
			if not row.is_empty():area=area.merge(RegionSurface.as_rect(row.payload.area))
			area=RegionSurface.aligned_area(area,RegionAtlas.dimensions(id))
			var payload:Dictionary={}
			if region_terrain_prepared.has(id):payload=RegionSurface.crop_terrain(region_terrain_prepared[id],area)
			elif region_terrain_thread==null or region_terrain_job.get("id","")!=id or region_terrain_job.get("epoch",-1)!=region_terrain_epoch:payload=RegionSurface.capture_virgin(RegionSession.model(id),RegionSurface.rect_data(area))
			if not payload.is_empty():
				row={"source":"terrain:"+str(id),"payload":payload};region_surface_cache[id]=row
				print("REGION_TERRAIN_PREVIEW_US ",id," ",Time.get_ticks_usec()-started)
		if row.is_empty():continue
		if not built and is_instance_valid(node) and node.get_meta("surface_source","")==row.source and row.source.begins_with("terrain:") and node.get_meta("surface_area",[])!=row.payload.area and not region_surface_pending.has(id):
			if node.extend_terrain(row.payload):node.set_meta("surface_area",row.payload.area)
		if not is_instance_valid(node) or node.get_meta("surface_source","")!=row.source or node.get_meta("surface_area",[])!=row.payload.area:
			if built:
				if is_instance_valid(node):node.pose(orbit_yaw,orbit_pitch,native_billboards)
				continue
			var replacement:Variant=region_surface_pending.get(id)
			if not is_instance_valid(replacement):region_surface_pending.erase(id);replacement=null
			if not is_instance_valid(replacement) or replacement.get_meta("surface_source","")!=row.source or replacement.get_meta("surface_area",[])!=row.payload.area:
				if is_instance_valid(replacement):replacement.queue_free()
				replacement=RegionSurface.new();replacement.name="RegionStrip_"+str(id).replace(",","_");ecology_view.add_child(replacement)
				if not replacement.initialize(ecology_view,row.payload,desired.offset,desired.scale):replacement.queue_free();continue
				replacement.set_meta("surface_source",row.source);replacement.set_meta("surface_area",row.payload.area)
				replacement.pose(orbit_yaw,orbit_pitch,native_billboards)
				if is_instance_valid(node):replacement.hide();region_surface_pending[id]=replacement
				else:node=replacement;region_surface_nodes[id]=node
			if region_surface_pending.has(id):
				replacement.pose(orbit_yaw,orbit_pitch,native_billboards)
				if not built and not replacement.remaining.is_empty():replacement.advance_viewport(viewport,false);built=true
				if replacement.remaining.is_empty():
					if is_instance_valid(node):node.hide();node.queue_free()
					replacement.show();node=replacement;region_surface_nodes[id]=node;region_surface_pending.erase(id)
		if not is_instance_valid(node):continue
		node.pose(orbit_yaw,orbit_pitch,native_billboards)
		if not built and not node.remaining.is_empty():node.advance_viewport(viewport,initial);built=true
	prefetch_region_terrain()
func region_surface_request(now:int)->Dictionary:
	if current_region_render_only:return {}
	if not region_async_enabled or not region_worker.available() or not is_instance_valid(ecology_view):return {}
	var candidates:=region_surface_wanted.keys()
	var viewport:Rect2=ecology_view.camera_pixel_rect()
	# Actual screen intersections take precedence over prefetch-only strips.
	candidates.sort_custom(func(a,b):return region_surface_distance(a,viewport)<region_surface_distance(b,viewport))
	for id in candidates:
		var desired:Dictionary=region_surface_wanted[id];var row:Dictionary=region_surface_cache.get(id,{})
		var prior:String=region_dormant.get(id,"")
		if not row.is_empty() and row.source==prior and RegionSurface.as_rect(row.payload.area).encloses(desired.area):continue
		var area:Rect2i=desired.area.grow(6)
		if not row.is_empty():area=area.merge(RegionSurface.as_rect(row.payload.area))
		area=RegionSurface.aligned_area(area,RegionAtlas.dimensions(id))
		return {"kind":"discover" if prior=="" else "surface_preview","id":id,"prior":prior,"epoch":region_epoch,"base":now,"goal":now,"async":true,"known":region_known_ids(),"preview_area":RegionSurface.rect_data(area),"preview_origin":region_active}
	return {}
func region_surface_distance(id:String,viewport:Rect2)->float:
	var row:Dictionary=region_surface_wanted[id];var area:Rect2i=row.area
	var center:Vector2=(Vector2(area.get_center())*32.0)*Vector2(row.scale)+Vector2(row.offset)
	var p:=OrbitProjection.plane_project(ecology,center)+Vector2(16,16)
	return p.distance_squared_to(viewport.get_center())
func orbit_direction(d:int)->int:
	if not orbit_available() or not STEPS.has(d):return d
	var world_d:=OrbitProjection.world_direction(ecology,STEPS[d])
	for key in STEPS:
		if STEPS[key]==world_d:return key
	return d
func orbit_walk(screen:Vector2)->bool:
	if screen.length_squared()<0.001:return false
	var heading:=OrbitProjection.plane_unproject(ecology,screen).normalized() if orbit_available() else screen.normalized()
	var d:=6 if heading.x>0 else 4
	if absf(heading.y)>absf(heading.x):d=2 if heading.y>0 else 8
	if orbit_continuous and native_avatar.active() and is_cave_map(map_id):return native_avatar.heading_input(self,heading)
	if orbit_continuous and native_avatar.active() and is_ecology_map(map_id):
		var a:Dictionary=native_avatar.body(self)
		var B=ecology.Entities.Buildings
		var target:Dictionary=B.elevated_at(cell+STEPS[d],ecology.resources)
		# Retain the existing explicit deck and regional travel contracts.
		if B.deck_supported(ecology,a) or B.access_mode(ecology,a,target)!="" or ecology.RegionalMigration.at_edge(ecology,a,cell,STEPS[d]):return request_step(d)
		return native_avatar.heading_input(self,heading)
	return request_step(d)
func orbit_center_for_grid(action:String,arg:Variant=null)->bool:
	var a:Dictionary=native_avatar.body(self)
	if a.is_empty() or not a.has("rt_position") or a.has("underground") or busy or native_avatar.fighting():return false
	native_avatar.push_ui(self)
	if not ecology.Motor.queue_ground(ecology,a,cell,"crawl"):return false
	orbit_grid_intent={"action":action,"arg":arg,"world":ecology.get_instance_id(),"map":map_id,"cell":cell,"uid":a.uid}
	native_avatar.moving=true;busy=true;live_save_dirty=true
	return true
func orbit_pump_grid_intent()->void:
	if orbit_grid_intent.is_empty() or busy:return
	var q:=orbit_grid_intent;orbit_grid_intent={}
	if ecology==null or q.world!=ecology.get_instance_id() or q.map!=map_id or q.cell!=cell or dialog_open or not native_avatar.active():return
	var a:Dictionary=native_avatar.body(self)
	if a.is_empty() or a.uid!=q.uid or a.has("rt_position") or a.has("rt_walk") or a.has("rt_space"):return
	match q.action:
		"portal":
			# A delayed centering request must still resolve to exactly the
			# original portal. Never enter a different cave after its state
			# or the grid occupancy changes while finishing the native step.
			var portal:Dictionary=player_surface_portal_at(cell)
			if q.arg is Dictionary and portal.get("cave","")==q.arg.get("cave","") and int(portal.get("index",-1))==int(q.arg.get("index",-2)):
				mountain_portal()
			else:player_feedback("洞口状态已变化，原进入指令取消")
		"travel":begin_region_travel(int(q.arg))
		"step":native_avatar.step_input(self,q.arg.d,q.arg.climb)
		"building":
			var r:Dictionary=ecology.resources.get(q.arg.id,{})
			if not r.is_empty():building_action(r,q.arg.action)
func orbit_set_turn(value:int)->bool:
	return orbit_set_pose(float(posmod(value,4))*PI/2.0,orbit_pitch)
func orbit_publish(surface:bool)->void:
	if ecology==null:return
	ecology.set_meta("presentation_turn",orbit_turn if surface else 0)
	ecology.set_meta("presentation_continuous",surface and orbit_continuous)
	ecology.set_meta("presentation_yaw",orbit_yaw if surface else 0.0)
	ecology.set_meta("presentation_pitch",orbit_pitch if surface else 1.0)
func orbit_set_pose(yaw:float,pitch:float,coalesce:bool=false)->bool:
	if independent_render_enabled:independent_pose_requested=true
	if simulation_owner.active():simulation_pose=[yaw,pitch];return true
	if not orbit_available() or (busy and not native_avatar.active()):return false
	orbit_continuous=true;orbit_yaw=fposmod(yaw,TAU);orbit_pitch=clampf(pitch,OrbitProjection.MIN_VIEW_PITCH,1.0)
	orbit_turn=posmod(roundi(orbit_yaw/(PI/2.0)),4);orbit_publish(true)
	if native_avatar.active():
		var a:Dictionary=native_avatar.body(self)
		player.position=OrbitProjection.cave_project(ecology,ecology.Caves.render_point(a)) if a.has("underground") else OrbitProjection.project(ecology,ecology.Motor.point3(ecology,a))
	else:player.position=feet(cell)
	if is_cave_map(map_id):
		cave_view.set_orbit_pose();orbit_center();cave_view.sync(0.0);_update_sprite(sprite.frame_coords.x)
	else:
		camera.force_update_scroll();ecology_view.player.position=player.position;ecology_view.player_cell=cell
		ecology_view.reproject_orbit_entities(coalesce)
		if is_instance_valid(climate_rain):climate_rain.reset_orientation()
		_update_sprite(sprite.frame_coords.x)
	return true
func orbit_mouse_delta(relative:Vector2)->bool:
	if not orbit_mouse or not orbit_available():return false
	orbit_motion+=relative
	return true
func orbit_flush_input()->void:
	if orbit_motion==Vector2.ZERO or not orbit_mouse:return
	var delta:=orbit_motion;orbit_motion=Vector2.ZERO
	var angle:=asin(orbit_pitch)-delta.y*0.004
	if not orbit_set_pose(orbit_yaw+delta.x*PI/(2.0*ORBIT_PIXELS_PER_TURN),sin(clampf(angle,asin(OrbitProjection.MIN_VIEW_PITCH),PI/2.0)),true):orbit_motion=delta
func _update_sprite(frame:int)->void:
	if not is_instance_valid(sprite):return
	var d:=direction
	if orbit_available() and STEPS.has(d):
		var screen_d:=OrbitProjection.view_direction(ecology,STEPS[d])
		for key in STEPS:
			if STEPS[key]==screen_d:d=key;break
	sprite.frame_coords=Vector2i(frame,floori(float(d)/2)-1)
func feet(p:Vector2i)->Vector2:
	if ecology!=null and is_ecology_map(map_id):return OrbitProjection.project_cell(ecology,p)
	if ecology!=null and is_cave_map(map_id):return OrbitProjection.cave_project(ecology,super.feet(p))
	return super.feet(p)
func orbit_pick(local:Vector2)->Vector2i:
	return OrbitProjection.pick(ecology,local) if is_ecology_map(map_id) else OrbitProjection.cave_pick(ecology,local)
func orbit_player_visibility()->void:
	if is_instance_valid(native_orbit_depth) and native_orbit_depth.active:
		if is_instance_valid(orbit_ghost):orbit_ghost.hide()
		return
	if not orbit_continuous or not is_instance_valid(ecology_view):
		if is_instance_valid(orbit_ghost):orbit_ghost.hide()
		return
	var source:Sprite2D=sprite
	var support:float=OrbitProjection.height(ecology,cell)
	if native_avatar.active():
		var a:Dictionary=native_avatar.body(self)
		support+=ecology.Motor.point3(ecology,a).z
		var n:Node2D=ecology_view.actors.get(a.uid)
		if is_instance_valid(n):source=n.get_node_or_null("Sprite")
	if not is_instance_valid(source) or source.texture==null or not source.visible:
		if is_instance_valid(orbit_ghost):orbit_ghost.hide()
		return
	var blocked:=false
	for lift in [6.0,16.0]:
		var p:=OrbitProjection.pick_orbit_fast(ecology,player.position-Vector2(0,lift))
		if p!=cell and float(OrbitProjection.height(ecology,p))>support:blocked=true;break
		var screen:Vector2=player.get_global_transform_with_canvas()*Vector2(0,-lift)
		var hit:Dictionary=ecology_view.pick_building(screen,cell,5,true)
		if not hit.is_empty():
			var body_node:Node2D=source.get_parent()
			if int(hit.depth)>body_node.z_index or (int(hit.depth)==body_node.z_index and float(hit.y)>body_node.global_position.y):blocked=true;break
	if not blocked:
		if is_instance_valid(orbit_ghost):orbit_ghost.hide()
		return
	if not is_instance_valid(orbit_ghost):
		orbit_ghost=Sprite2D.new();orbit_ghost.name="OccludedPlayerSilhouette";orbit_ghost.z_as_relative=false;orbit_ghost.z_index=1000;player.add_child(orbit_ghost)
	orbit_ghost.texture=source.texture;orbit_ghost.hframes=source.hframes;orbit_ghost.vframes=source.vframes;orbit_ghost.frame=source.frame
	orbit_ghost.region_enabled=source.region_enabled;orbit_ghost.region_rect=source.region_rect;orbit_ghost.centered=source.centered;orbit_ghost.offset=source.offset
	orbit_ghost.flip_h=source.flip_h;orbit_ghost.flip_v=source.flip_v;orbit_ghost.global_transform=source.global_transform
	orbit_ghost.modulate=Color(0.82,0.91,1.0,0.64);orbit_ghost.show()
func sync_native_orbit_depth()->void:
	var cave:=is_cave_map(map_id)
	var owner:Node2D=cave_view if cave else ecology_view
	if not orbit_continuous or not is_instance_valid(owner) or not orbit_available():
		if is_instance_valid(native_orbit_depth):native_orbit_depth.free();native_orbit_depth=null
		if is_instance_valid(cave_view):cave_view.sync_depth_terrain(false)
		return
	if is_instance_valid(native_orbit_depth) and native_orbit_depth.view!=owner:native_orbit_depth.free();native_orbit_depth=null
	if not is_instance_valid(native_orbit_depth):
		native_orbit_depth=NativeOrbitDepth.new();native_orbit_depth.name="NativeOrbitDepth";owner.add_child(native_orbit_depth);native_orbit_depth.initialize(owner,cave)
	native_orbit_depth.sync(region_surface_nodes,trainer_ball_flight)
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
var climate_visual_minute:int=-1
var climate_visual_world:int=0
var climate_visual_map:int=0
var climate_weather_layer:CanvasLayer
const WeatherView=preload("res://runtime/ecology/ecology_weather_view.gd")
var climate_weather_rect:Node2D
var climate_ambient:CanvasModulate
const RainView=preload("res://runtime/ecology/ecology_rain_impacts.gd")
var climate_rain:Node2D
func ensure_climate_weather()->void:
	if is_instance_valid(climate_weather_rect):return
	climate_weather_layer=CanvasLayer.new();climate_weather_layer.name="ClimateWeather";climate_weather_layer.layer=4;add_child(climate_weather_layer)
	climate_weather_rect=WeatherView.new();climate_weather_layer.add_child(climate_weather_rect)
	climate_ambient=CanvasModulate.new();climate_ambient.name="WorldAmbientLight";add_child(climate_ambient)
	climate_rain=RainView.new();climate_rain.name="WorldRainImpacts";add_child(climate_rain)
	climate_weather_rect.impact_view=climate_rain
func refresh_climate_visual()->void:
	if ecology==null or not is_instance_valid(map_node):return
	var uid:int=ecology.get_instance_id();var view_id:int=map_node.get_instance_id()
	var size:=get_viewport().get_visible_rect().size
	if climate_visual_minute==ecology.minute and climate_visual_world==uid and climate_visual_map==view_id and is_instance_valid(climate_weather_rect) and climate_weather_rect.extent==size:return
	climate_visual_minute=ecology.minute;climate_visual_world=uid;climate_visual_map=view_id
	ensure_climate_weather()
	map_node.modulate=Color.WHITE
	var indoor:bool=is_cave_map(map_id) and ecology.caves.get(ecology.Caves.map_cave(map_id),{}).get("kind")=="interior"
	climate_ambient.color=Color(0.91,0.94,1.0) if indoor else Color(0.018,0.024,0.040) if is_cave_map(map_id) else Climate.tint(ecology)
	refresh_orbit_sky()
	var weather:String="clear" if is_cave_map(map_id) else Climate.daily(ecology).weather
	var wind:float=ecology.Habitat.wind_at(ecology,Vector3.ZERO).x/100.0
	var rain_region:=Rect2i()
	if not is_cave_map(map_id):rain_region=Rect2i(0,0,ecology.map_width,ecology.map_height) if orbit_continuous else ecology_region_rect(map_id)
	climate_rain.configure(ecology,camera,weather,wind,rain_region)
	climate_weather_rect.configure(weather,wind,size)
	climate_weather_rect.modulate=climate_ambient.color
	climate_weather_rect.visible=weather in ["rain","storm","snow","blizzard"]
## The shipped playable scope is the autonomous ecological world only.
## The legacy overworld remains a development reference, not a reachable map.
# Explicit migration-fixture switch; never permitted for the playable journal.
var legacy_avatar_fixture:=false
func requires_native_avatar()->bool:
	return not observation_mode and (autosave_enabled or not legacy_avatar_fixture)
func _init()->void:
	ecology_time_multiplier=10.0
	# New official world; no fallback to the legacy small map.
	autosave_path=SAVE_PATH

func _ready()->void:
	if observation_mode:
		autosave_enabled=false
		input_enabled=false
		ecology_time_multiplier=1.0
	# Detached verification stays in memory; never redirect a fixture into the user journal.
	if autosave_path!=SAVE_PATH: autosave_enabled=false
	ecology_environment_enabled=true
	ecology_caves_enabled=true
	ecology_rodents_enabled=true
	ecology_birds_enabled=true
	ecology_spatial_enabled=true
	ecology_size_enabled=true
	ecology_realtime_enabled=true
	ecology_continuous_ground_enabled=true
	ecology_continuous_space_enabled=true
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	var bridge_us:int=Ecology.Realtime.Program.Framework.warm_effects()
	print("FORMAL_COMBAT_BRIDGE_STARTUP_US ",bridge_us)
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/data/world.json"))
	if not parsed is Dictionary: push_error("Missing native player asset contract"); return
	world={"player_asset":parsed.player_asset}
	_make_player(); _make_ui(); make_player_hud()
	if autosave_enabled:
		autosave_store=RealtimeSave.new(autosave_path)
		if autosave_store.has_history():
			var preservation:Dictionary=autosave_store.preserve_originals()
			if not preservation.get("ok",false):
				autosave_suspended=true
				ecology_release_notice="Formal save backup failed; original slots are untouched and autosave is disabled."
		if not autosave_suspended and _resume_autosave():
			save_queue=SaveQueue.new(autosave_store)
			# Commit the migrated state into the normal alternating slots.
			autosave_last={}
			_commit_autosave()
			return
		if autosave_store.has_history() and not autosave_suspended:
			autosave_suspended=true
			ecology_release_notice="正式旧档未能安全迁移，原档保留，禁止覆盖。"
	ecology=Ecology.new()
	ecology.set_meta("region_id",RegionAtlas.ANCHOR);ecology.set_meta("regional_migration_enabled",true)
	ecology.configure_kanto_test_profile(true)
	ecology.formal_predation_enabled=true
	ecology.spatial_motion_enabled=true; ecology.size_variation_enabled=true
	ecology.realtime_combat_enabled=true; ecology.continuous_ground_enabled=true; ecology.continuous_space_enabled=true
	ecology.bird_family_enabled=true; ecology.caves_enabled=true; ecology.environment_enabled=true; ecology.rodent_family_enabled=true
	ecology.setup()
	if not ecology.KantoTrialMap.install_founders(ecology):
		autosave_suspended=true
		push_error("Formal Kanto founder admission failed; no save written")
		return
	var p:Vector2i=ecology.HumanNPC.Adventure.opening_cell(ecology)
	if p.x<0:p=ecology_spawn(ecology)
	if p.x<0 or not load_map(Ecology.region_id(p),p,2): push_error("Ecology entry unavailable"); return
	if requires_native_avatar() and not activate_native_avatar():
		autosave_suspended=true;input_enabled=false;ecology_clock_enabled=false
		ecology_release_notice="无法安全初始化原生身体，存档未写入。"
	if autosave_suspended:
		input_enabled=false;ecology_clock_enabled=false
		ecology_view.save_blocked=true
		message_label.text=ecology_release_notice
		return
	_commit_autosave()
	if autosave_enabled: save_queue=SaveQueue.new(autosave_store)

func ecology_spawn(w)->Vector2i:
	for center in [Vector2i(12,12),Vector2i(7,12),Vector2i(24,15)]:
		for radius in range(12):
			for y in range(center.y-radius,center.y+radius+1):
				for x in range(center.x-radius,center.x+radius+1):
					var p:=Vector2i(x,y)
					if w.walkable(p) and w.SpatialMotion.player_clear(w,p,p): return p
	return Vector2i(-1,-1)

func get_map_data(id:int)->Dictionary:
	if not is_ecology_map(id) and not is_cave_map(id): return {}
	var r:=super.get_map_data(id)
	if not r.is_empty():
		r.map.name="天然山洞" if is_cave_map(id) else "关都 %s · %s"%[region_active,region_label()]
		if is_cave_map(id):
			var chamber:Dictionary=ecology.caves.get(ecology.Caves.map_cave(id),{})
			if chamber.get("kind")=="interior":r.map.name=ecology.Caves.Floors.name_of(chamber);return r
			for mark in ecology.totals.get("kanto_landmarks_v1",{}):
				var rec:Dictionary=ecology.totals.kanto_landmarks_v1[mark]
				if ecology.Caves.cave_map(rec.cave)==id:r.map.name=RegionAtlas.Layout.LANDMARKS[mark].label;break
	return r

func load_map(id:int,target:Vector2i,facing:int=0,allow_door_arrival:bool=false)->bool:
	if native_avatar.active() and not native_avatar.at_view(self,native_avatar.body(self),id,target):return false
	# WEST/EAST are legacy logical halves of the SAME active world.
	# Crossing their seam must not discard an already complete region.
	if id!=map_id and native_avatar.active() and is_ecology_map(id) and is_ecology_map(map_id) and is_instance_valid(ecology_view) and is_same(ecology_view.world,ecology) and ecology_view.full_region_render() and ecology_region_rect(id).has_point(target):
		map_id=id;current=get_map_data(id).map;spec={};tiles=PackedByteArray();cell=target
		if player_nav_world==ecology.get_instance_id() and player_nav_goal.x>=0:player_nav_map=id
		if not player_decor_pending.is_empty() and player_decor_pending.get("world",-1)==ecology.get_instance_id():player_decor_pending.map=id
		ecology_view.region_name=current.name;ecology_view.player_cell=target
		if STEPS.has(facing):direction=facing
		player.position=OrbitProjection.project(ecology,ecology.Motor.point3(ecology,native_avatar.body(self)))
		ecology_view.player.position=player.position;camera.force_update_scroll()
		ecology_view.pending_region_pose=true;ecology_view.orbit_visibility_pending=true
		ecology_view.local_resource_minute=-1;ecology_view.resource_scope_stamp.clear()
		location_changed.emit(map_id,cell)
		return true
	player_bag_close()
	if not is_ecology_map(id) and not is_cave_map(id): return false
	player_nav_cancel();player_custody_visuals.clear()
	if trainer_ball_flight!=null:
		trainer_ball_flight.cancel(); trainer_ball_flight=null
	# Every formal scene owns the same world-coordinate renderer, including
	# noninteractive/headless callers. Input admission cannot select a
	# second renderer or cause the first camera movement to rebuild it.
	var initial_native:=not orbit_started
	var prior_pose:=Vector2(orbit_yaw,orbit_pitch);var prior_continuous:=orbit_continuous
	if initial_native:
		orbit_started=true;orbit_continuous=true
		orbit_yaw=float(orbit_turn)*PI/2.0
	orbit_publish(is_ecology_map(id) or is_cave_map(id))
	var ok:=super.load_map(id,target,facing,allow_door_arrival)
	if not ok and initial_native:
		orbit_started=false;orbit_continuous=prior_continuous;orbit_yaw=prior_pose.x;orbit_pitch=prior_pose.y
		orbit_publish(is_ecology_map(map_id) or is_cave_map(map_id))
	if ok:
		if current_region_render_only:clear_region_surfaces()
		human_fight.clear()
		cancel_build()
		if is_instance_valid(storage_view):storage_view.hide()
		if is_instance_valid(pc_view):pc_view.hide()
		cancel_craft()
		if is_instance_valid(craft_view):craft_view.hide()
		if is_instance_valid(human_editor):human_editor.hide()
		sync_player_needs()
		refresh_camp(0.0)
		if is_instance_valid(ecology_view) and is_ecology_map(map_id):ecology_view.refresh_roof_visibility(cell)
		camera.position_smoothing_enabled=true;camera.position_smoothing_speed=12.0;camera.reset_smoothing();camera.zoom=Vector2.ONE*player_zoom
		if orbit_available():
			orbit_center()
			if is_instance_valid(ecology_view):
				ecology_view.player.position=player.position;ecology_view.refresh_sections()
				if orbit_continuous:ecology_view.sync_orbit_mesh();ecology_view.orbit_depth_all()
			else:
				player.z_index=int(player.get_meta("orbit_native_depth",0))
				if player.has_meta("orbit_applied_depth"):player.remove_meta("orbit_applied_depth")
				cave_view.set_orbit_pose()
				if is_instance_valid(orbit_ghost):orbit_ghost.hide()
		else:orbit_capture(false)
		if is_cave_map(map_id) and ecology.caves.get(ecology.Caves.map_cave(map_id),{}).get("kind")=="interior":
			message_label.text="方向键 / WASD 行走 · 楼梯处按 Z 上下楼"
		world_ui.hide();player_custody_tick();refresh_player_hud(1.0)
	return ok

func enter_forest(id:int,target:Vector2i,facing:int)->bool:
	if not super.enter_forest(id,target,facing): return false
	if is_instance_valid(gate_marker): gate_marker.free(); gate_marker=null
	return true

func ecology_portal()->bool: return false
func player_surface_portal_at(at:Vector2i)->Dictionary:
	# The original large-only query excludes legitimate, physically sized
	# burrows. Let the existing Caves.enter() enforce width, occupancy and
	# collision for *every* cave; preserve upper-floor interior stairs too.
	var portal:Dictionary=ecology.Caves.portal_at(ecology,at,true)
	return portal if not portal.is_empty() else ecology.Caves.portal_at(ecology,at,false)
func mountain_portal()->bool:
	if not native_avatar.active():return super.mountain_portal()
	var a:Dictionary=native_avatar.body(self)
	if a.is_empty() or busy or ecology.biology_pending() or native_avatar.fighting():return false
	var cave:String=a.get("underground",{}).get("cave","")
	var i:int=-1
	if cave!="":
		var chamber:Dictionary=ecology.caves[cave]
		if chamber.kind=="interior":
			if a.underground.has("local_point"):
				ecology.Caves.request_point(ecology,a,Vector2(cell)*32.0);return true
			var before_floor:Dictionary=a.duplicate(true)
			var old_events_floor:Array=ecology.events.duplicate(true)
			if ecology.Caves.Floors.transition(ecology,a):
				if not load_map(ecology.Caves.cave_map(a.underground.cave),ecology.pos(a.underground.cell),8):
					a.clear();a.merge(before_floor);ecology.events=old_events_floor;return false
				native_avatar.sync_view(self);_commit_autosave();return true
			if chamber.interior.level!=2 or cell!=ecology.pos(chamber.interior.down):
				message_label.text=cave_view.describe(cell);return true
		for j in range(ecology.caves[cave].portals.size()):
			var e:Dictionary=ecology.caves[cave].portals[j]
			if not e.get("aquatic",false) and e.open and ecology.pos(e.inside)==cell:i=j;break
		if i<0:
			if is_instance_valid(cave_view):message_label.text=cave_view.describe(cell)
			return true
	else:
		var p:Dictionary=player_surface_portal_at(cell)
		if p.is_empty():return false
		if a.has("rt_position"):return orbit_center_for_grid("portal",p)
		cave=p.cave;i=p.index
	native_avatar.push_ui(self)
	var before:Dictionary=a.duplicate(true);var old_cave:Dictionary=ecology.caves[cave].duplicate(true);var old_events:Array=ecology.events.duplicate(true)
	var e:Dictionary=ecology.caves[cave].portals[i]
	var entering:bool=not a.has("underground")
	if entering and ecology.Caves.cave_map(cave)<0:return false
	if not (ecology.Caves.enter(ecology,a,cave,i) if entering else ecology.Caves.leave(ecology,a,i)):return false
	var at:Vector2i=ecology.pos(e.inside if entering else e.surface)
	var id:int=ecology.Caves.cave_map(cave) if entering else Ecology.region_id(at)
	if not load_map(id,at,8 if entering else 2):
		a.clear();a.merge(before);ecology.caves[cave]=old_cave;ecology.events=old_events;return false
	native_avatar.sync_view(self)
	_commit_autosave();return true

func apply_local_snapshot(value:Variant)->bool:
	if not value is Dictionary or int(value.get("schema",0)) not in [1,2]: return false
	# A position-only file cannot prove preservation of ecology identity or
	# player progress. Leave it untouched for explicit recovery.
	if int(value.schema)==1: return false
	var migrated:Dictionary=value.duplicate(true)
	if not value.get("ecology") is Dictionary: return false
	if value.get("ecology") is Dictionary:
		var saved:Dictionary=migrated.ecology
		if autosave_path=="user://nextgen_kanto_formal_v3.json" and saved.get("test_profile","")!="kanto_large_v3": return false
		if not saved.get("totals") is Dictionary: return false
		for a in saved.get("animals",{}).values():
			if a.get("defense",{}).get("kind")=="player":
				a.erase("defense")
				if a.activity in ["hide","startle"]: a.activity="rest"
			if a.get("bird_avoid",{}).get("source")=="player":
				a.erase("bird_avoid")
				if a.activity=="alarm_call": a.activity="rest"
		# Expanded worlds have their own founder contract; never run the
		# legacy small-map population installers on their snapshots.
		if saved.get("test_profile","")=="kanto_large_v3":
			if not saved.totals.get("kanto_founders_installed",false): return false
			var large_ok:=super.apply_snapshot(migrated)
			if large_ok:
				ecology.bird_family_enabled=true; ecology.formal_predation_enabled=true
			return large_ok
		var needs_upgrade:bool=not saved.totals.get("bird_family_installed",false) or not saved.totals.get("rodent_family_installed",false) or not saved.totals.get("environment039",false) or not saved.has("caves")
		if needs_upgrade:
			var w:=Ecology.new()
			w.spatial_motion_enabled=EcologyRelease.saved_mode(value)==EcologyRelease.SPATIAL
			w.size_variation_enabled=bool(saved.get("size_variation_enabled",false))
			w.realtime_combat_enabled=bool(saved.get("realtime_combat_enabled",false))
			w.continuous_ground_enabled=bool(saved.get("continuous_ground_enabled",false))
			w.continuous_space_enabled=bool(saved.get("continuous_space_enabled",false))
			w.bird_family_enabled=bool(saved.totals.get("bird_family_installed",false))
			w.rodent_family_enabled=bool(saved.totals.get("rodent_family_installed",false))
			w.caves_enabled=saved.has("caves"); w.environment_enabled=bool(saved.totals.get("environment039",false))
			if not w.restore(saved): print("MIGRATION legacy restore failed"); return false
			# Preserve every prior UID, resource, clock and biological need.
			# Only add missing families once, using the existing owner.
			if not EcologyRelease.promote(w): print("MIGRATION spatial failed"); return false
			if not EcologyRelease.promote_size(w):
				# A legacy flyer can intersect a trunk in the new height model.
				# Choose the nearest legal higher band, preserving its XY and UID.
				w.size_variation_enabled=true
				for a in w.animals.values():
					if not w.visible_body(a): continue
					var p:Vector3=w.SpatialMotion.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),w.SpatialMotion.airborne(a))
					if w.SpatialMotion.solid_clear(w,a,p,p) and w.SpatialMotion.collision_count(w,a,p,true)==0: continue
					if not w.SpatialMotion.airborne(a): return false
					var prior:int=int(a.flight_level); var legal:=false
					for band in range(prior+1,w.SpatialMotion.BANDS):
						a.flight_level=band
						p=w.SpatialMotion.location(w,a,w.pos(a.cell),band,true)
						if w.SpatialMotion.solid_clear(w,a,p,p) and w.SpatialMotion.collision_count(w,a,p,true)==0:
							legal=true; w.event("legacy_height_migration",a.uid,{"from":prior,"to":band}); break
					if not legal: return false
				w.size_variation_enabled=false
				if not EcologyRelease.promote_size(w): return false
			w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
			w.environment_enabled=true; w.Entities.install(w,false)
			w.bird_family_enabled=true
			if not w.Birds.install(w): print("MIGRATION birds failed"); return false
			w.Habitat.install_bird_cover(w); w._rebuild_geometry()
			w.caves_enabled=true
			if not w.Caves.install(w): return false
			w.rodent_family_enabled=true
			if not w.individual.load_rodents() or not w.Rodents.install(w): print("MIGRATION rodents failed"); return false
			migrated.ecology=w.snapshot(); migrated.ecology_space_mode=EcologyRelease.SPATIAL
		if not is_ecology_map(int(migrated.map)) and not is_cave_map(int(migrated.map)):
			# Select a legal observation position from the migrated world.
			var w:=Ecology.new()
			w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true
			w.continuous_ground_enabled=true; w.continuous_space_enabled=true
			w.bird_family_enabled=true; w.caves_enabled=true; w.environment_enabled=true; w.rodent_family_enabled=true
			if not w.restore(migrated.ecology): return false
			var p:=ecology_spawn(w)
			if p.x<0: return false
			migrated.map=Ecology.region_id(p); migrated.cell=w.xy(p)
		# Repair only old idle surface plants on a validated detached copy.
		if not migrated.ecology.totals.get("portal_clearance048",false):
			var repaired:=Ecology.new()
			repaired.spatial_motion_enabled=true; repaired.size_variation_enabled=true; repaired.realtime_combat_enabled=true
			repaired.continuous_ground_enabled=true; repaired.continuous_space_enabled=true
			repaired.bird_family_enabled=true; repaired.caves_enabled=true; repaired.environment_enabled=true; repaired.rodent_family_enabled=true
			if not repaired.restore(migrated.ecology): return false
			if is_ecology_map(int(migrated.map)): repaired.player_obstacle=repaired.pos(migrated.cell)
			repaired.Entities.repair_portal_cover(repaired)
			repaired.Caves.repair_legacy_mouths(repaired)
			repaired.totals.portal_clearance047=true
			repaired.totals.portal_clearance048=true
			migrated.ecology=repaired.snapshot()
		if not migrated.ecology.totals.get("habitats049",false):
			var expanded:=Ecology.new()
			expanded.spatial_motion_enabled=true; expanded.size_variation_enabled=true; expanded.realtime_combat_enabled=true
			expanded.continuous_ground_enabled=true; expanded.continuous_space_enabled=true
			expanded.bird_family_enabled=true; expanded.caves_enabled=true; expanded.environment_enabled=true; expanded.rodent_family_enabled=true
			if not expanded.restore(migrated.ecology): return false
			if is_ecology_map(int(migrated.map)): expanded.player_obstacle=expanded.pos(migrated.cell)
			expanded.Entities.More.install(expanded)
			migrated.ecology=expanded.snapshot()
	var ok:=super.apply_snapshot(migrated)
	if ok:
		ecology.bird_family_enabled=true; ecology.formal_predation_enabled=true
	if not ok: print("MIGRATION final snapshot failed")
	return ok

# Training commands operate on the same ecology entity selected by the
# observer. The party cursor is only a presentation pointer, not a roster.
const Training=preload("res://runtime/ecology/ecology_trainer.gd")
const BallFlight=preload("res://runtime/ecology/ecology_trainer_ball_flight.gd")
var trainer_ball_flight:RefCounted
func tick_trainer_ball(delta:float)->void:
	if trainer_ball_flight==null:return
	if trainer_ball_flight.world!=ecology or not is_ecology_map(map_id) or not is_instance_valid(ecology_view):
		trainer_ball_flight.cancel(); trainer_ball_flight=null; return
	var had_result:bool=not trainer_ball_flight.result.is_empty()
	trainer_ball_flight.tick(delta)
	if not had_result and not trainer_ball_flight.result.is_empty():
		ecology_view.sync_actors()
		if autosave_enabled: _commit_autosave()
	if trainer_ball_flight.finished:
		trainer_notice("throw",trainer_ball_flight.result); trainer_ball_flight=null
# Right-click travel retains the original native movement and collision owner.
const PlayerUI=preload("res://runtime/ecology/ecology_player_ui.gd")
var player_nav_goal:=Vector2i(-1,-1)
var player_regional_incident:Dictionary={}
var player_nav_path:Array[Vector2i]=[]
var player_nav_world:=0
var player_nav_map:=0
var player_nav_retry:=0.0
var player_nav_failures:=0
var player_click_fx:Node2D
var player_hud:CanvasLayer
var player_tools:PanelContainer
var player_research_button:Button
var player_energy_button:Button
var player_energy_view:AcceptDialog
const EnergyView=preload("res://runtime/ecology/ecology_energy_mastery_view.gd")
var player_hud_panel:PanelContainer
var player_hud_clock:Label
var player_hud_notice:Label
var player_hud_notice_panel:PanelContainer
var player_hud_enabled:=true
var player_hud_last:=""
var player_hud_timeout:=0.0
var player_hud_elapsed:=0.0
var hud_details:=false
var hud_details_button:Button
var hud_extra_rows:Array[Control]=[]
var hud_more:PopupMenu
var hud_more_button:Button
var player_ui_theme:Theme
var player_custody_visuals:Dictionary={}
# One cancellable UI intent; all execution still goes through native commands.
var player_intent:Dictionary={}
var player_intent_clock:=0.0
var player_resource_cell:=Vector2i(-1,-1)
var player_ball_choice:="POKEBALL"
var player_ball_menu:PopupMenu
var player_party_panel:PanelContainer
var player_party_row:HBoxContainer
var player_party_key:=""
var player_speed_button:OptionButton
var player_zoom:=1.0
var player_pose_tween:Tween
var player_pose_base:=Vector2.ZERO
const Survival=preload("res://runtime/ecology/ecology_player_survival.gd")
const Human=preload("res://runtime/ecology/ecology_human_skill.gd")
const HumanCombat=preload("res://runtime/ecology/ecology_human_combat.gd")
const HumanEditor=preload("res://runtime/ecology/ecology_skill_editor.gd")
const Equipment=preload("res://runtime/ecology/ecology_player_equipment.gd")
const CraftView=preload("res://runtime/ecology/ecology_player_craft_view.gd")
const Autopilot=preload("res://runtime/ecology/ecology_player_autopilot.gd")
const CampView=preload("res://runtime/ecology/ecology_player_camp_view.gd")
const Buildings=preload("res://runtime/ecology/ecology_buildings.gd")
const StorageView=preload("res://runtime/ecology/ecology_player_storage_view.gd")
const PCView=preload("res://runtime/ecology/ecology_pc_view.gd")
var player_survival:Dictionary=Survival.fresh()
var player_skills:Dictionary=Human.fresh()
var player_equipment:Dictionary=Equipment.fresh()
var gear_pending:Dictionary={}
var craft_job:Dictionary={}
var craft_view:AcceptDialog
var craft_button:Button
var gear_button:Button
var auto_player=Autopilot.new()
var auto_button:Button
var auto_label:Label
var camp_view:Node2D
var build_mode:=""
var build_pending:Dictionary={}
var build_preview:Sprite2D
var storage_view:AcceptDialog
var pc_view:AcceptDialog
var build_button:Button
func cancel_build()->void:
	build_mode="";build_pending={}
	if is_instance_valid(build_preview):build_preview.queue_free()
	build_preview=null
	if is_instance_valid(build_button):build_button.text="建造"
func open_build()->void:
	if build_mode!="":cancel_build();return
	open_craft("build")
func begin_build(item:String)->void:
	if not trainer_input_ready() or not is_ecology_map(map_id) or human_fight.active() or not Buildings.TYPES.has(item) or Equipment.counts(ecology).get(item,0)<1:player_feedback("需要先制作建筑组件");return
	player_auto_manual();player_nav_cancel();cancel_craft();cancel_build();player_bag_close()
	build_mode=item;build_button.text="取消建造"
	build_preview=Sprite2D.new();build_preview.texture=Buildings.texture(Buildings.TYPES[item].art);build_preview.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;build_preview.z_index=30
	var dim:Vector2=Buildings.TYPES[item].size
	build_preview.scale=dim/build_preview.texture.get_size();actor_layer.add_child(build_preview)
	player_feedback("点击放置；Shift+点击由附近适合队员协助；Esc退出")
func build_point(screen:Vector2)->Vector2i:
	var local:=actor_layer.get_global_transform_with_canvas().affine_inverse()*screen
	if Buildings.actor_upper(ecology,Training.PLAYER):local.y+=32
	return orbit_pick(local)
func begin_sow(id:String)->void:
	if not trainer_input_ready() or not is_ecology_map(map_id) or human_fight.active() or not ecology.Entities.Berries.plantable(id) or Equipment.counts(ecology).get(id,0)<1:return
	player_auto_manual();player_nav_cancel();cancel_craft();cancel_build();player_bag_close()
	build_mode="sow:"+id;build_button.text="取消种植"
	build_preview=Sprite2D.new();build_preview.texture=ecology.Entities.Berries.texture({"kind":"berry","berry_id":ecology.Entities.Berries.crop_id(id)});build_preview.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;build_preview.z_index=30
	if build_preview.texture!=null:build_preview.scale=Vector2(24,24)/build_preview.texture.get_size()
	actor_layer.add_child(build_preview)
	player_feedback("点击相邻空地种植植物；Esc退出")
func update_build_preview()->void:
	if build_mode=="" or not is_instance_valid(build_preview):return
	var p:=build_point(get_viewport().get_mouse_position())
	if build_mode.begins_with("sow:"):
		build_preview.position=ecology.Entities.Heightfield.project_cell(ecology,p,Vector2(16,16))
		var possible:bool=ecology.distance(cell,p)==1 and ecology.Entities.Berries.can_plant(ecology,build_mode.trim_prefix("sow:"),p)
		build_preview.modulate=Color(0.6,1,0.65,0.65) if possible else Color(1,0.38,0.38,0.65)
		return
	var dim:Vector2=Buildings.TYPES[build_mode].size
	build_preview.position=ecology.Entities.Heightfield.project_cell(ecology,p,Vector2(16,32-dim.y/2))
	var possible:bool=ecology.distance(cell,p)<=1 and (cell!=p or Buildings.layer(build_mode)<2) and Buildings.layer_allowed(ecology,p,build_mode)
	if Buildings.actor_upper(ecology,Training.PLAYER):
		build_preview.position.y-=32
		possible=ecology.distance(cell,p)==1 and Buildings.upper_place_allowed(ecology,p,build_mode)
	build_preview.modulate=Color(0.6,1,0.65,0.65) if possible else Color(1,0.38,0.38,0.65)
func queue_build(p:Vector2i,assist:bool=false)->void:
	if build_mode=="" or not build_pending.is_empty() or not trainer_input_ready() or busy:return
	if build_mode.begins_with("sow:"):
		if ecology.distance(cell,p)!=1:player_feedback("请选择相邻空地");return
		build_pending={"world":ecology.get_instance_id(),"map":map_id,"cell":cell,"point":p,"item":build_mode.trim_prefix("sow:"),"kind":"sow"}
		return
	if ecology.distance(cell,p)>1 or (cell==p and Buildings.layer(build_mode)==2):player_feedback("请选择相邻一格的空地");return
	build_pending={"world":ecology.get_instance_id(),"map":map_id,"cell":cell,"point":p,"item":build_mode,"kind":"place","assist":assist}
func queue_storage(uid:String,id:String,n:int,deposit:bool)->void:
	if not trainer_input_ready() or not build_pending.is_empty():return
	build_pending={"world":ecology.get_instance_id(),"map":map_id,"cell":cell,"kind":"storage","uid":uid,"item":id,"amount":n,"deposit":deposit}
func refresh_building(rid:String="")->void:
	if not is_instance_valid(ecology_view):return
	if rid!="" and not ecology.resources.has(rid) and ecology_view.plants.has(rid):
		ecology_view.plants[rid].get_parent().queue_free();ecology_view.plants.erase(rid)
	ecology_view.local_resource_minute=-1;ecology_view.sync_actors(false)
	live_view_dirty=true;live_save_dirty=true
func pump_build()->void:
	if build_pending.is_empty() or ecology==null or ecology.biology_pending():return
	var q:=build_pending;build_pending={}
	if q.world!=ecology.get_instance_id() or q.map!=map_id or q.cell!=cell or not trainer_input_ready() or human_fight.active():return
	var ok:=false
	if q.kind=="place":
		ok=Buildings.place(ecology,player_survival,q.item,q.point,cell,q.get("assist",false))
		if ok:
			refresh_building();player_gesture("","work")
			if Equipment.counts(ecology).get(q.item,0)<=0:cancel_build()
	elif q.kind=="sow":
		if player_survival.hp>0 and player_survival.energy>=2.0:
			ok=ecology.Entities.Berries.plant_selected(ecology,q.item,cell,q.point,Training.PLAYER)
			if ok:
				Survival.spend(player_survival,2.0);refresh_building();player_gesture("","work")
				if Equipment.counts(ecology).get(q.item,0)<=0:cancel_build()
	else:
		var r:Dictionary=ecology.resources.get(q.uid,{})
		ok=Buildings.transfer(ecology,r,cell,q.item,q.amount,q.deposit)
		if ok:live_save_dirty=true
	player_feedback("操作完成" if ok else "位置被占用、材料不足或当前无法操作")
	if is_instance_valid(storage_view) and storage_view.visible:storage_view.refresh(true)
func building_action(r:Dictionary,action:String,automatic:bool=false)->bool:
	if not Buildings.same_level(ecology,r,Training.PLAYER):return false
	if action in ["deck","cross"] and native_avatar.active() and native_avatar.body(self).has("rt_position"):
		return orbit_center_for_grid("building",{"id":r.id,"action":action})
	if action=="deck":
		if not native_avatar.active() or busy:return false
		native_avatar.push_ui(self)
		if not ecology.Motor.queue_deck(ecology,native_avatar.body(self),ecology.pos(r.cell)):
			player_feedback("高架层不可达");return false
		native_avatar.moving=true;busy=true;live_save_dirty=true
		return true
	if action=="cross":
		if not native_avatar.active():return false
		native_avatar.push_ui(self)
		var a:Dictionary=native_avatar.body(self)
		if not ecology.Motor.queue_building_cross(ecology,a,r.id):
			player_feedback("高架通路不可达：需要通畅的出入口、足够体力及适用身体能力")
			return false
		native_avatar.moving=true;busy=true;live_save_dirty=true
		player_feedback("沿高架通路通行")
		return true
	if action=="pc":
		if Buildings.TYPES[Buildings.type_of(r)].get("service","")!="pc" or not Buildings.near(ecology,r,cell):return false
		close_player_panels("pc")
		if not is_instance_valid(pc_view):pc_view=PCView.new();add_child(pc_view)
		pc_view.open_for(self,r.id);return true
	if action.begins_with("research_read:"):
		if not Buildings.near(ecology,r,cell) or not Buildings.TYPES[Buildings.type_of(r)].get("research_lab",false) or not Buildings.power_active(ecology,r):return false
		var uid:String=action.trim_prefix("research_read:")
		var a:Dictionary=ecology.animals.get(uid,{})
		if a.is_empty() or not Training.owned(a,Training.PLAYER) or not Training.contact(ecology,Training.PLAYER,cell,a,3):return false
		var trial:Dictionary=a.get("skill_research",{})
		if trial.is_empty():player_feedback("尚无实测研发记录");return true
		player_feedback("实测次数 %d · 命中 %d · 体力 %.1f · 靶体耐久 %d"%[int(trial.trials),int(trial.hits),float(a.energy),int(r.building.hp)])
		return true
	if action.begins_with("investigate_incident:"):
		if busy or ecology.biology_pending() or not native_avatar.active() or not Buildings.near(ecology,r,cell) or not is_ecology_map(map_id):return false
		var parts:=action.split(":")
		if parts.size()!=5 or not parts[2].is_valid_int() or not parts[3].is_valid_int() or not parts[4].is_valid_int():return false
		var report:Dictionary=Buildings.radio_incidents(ecology,r)
		var at:=Vector2i(int(parts[3]),int(parts[4]))
		if report.is_empty() or not report.rows.any(func(row):return row.kind==parts[1] and row.minute==int(parts[2]) and ecology.pos(row.cell)==at):return false
		return incident_destination(at)
	if action.begins_with("investigate_remote:"):
		return investigate_remote_incident(r,action.trim_prefix("investigate_remote:"))
	if action=="radio_incidents" or action.begins_with("remote_incidents:"):
		if not Buildings.near(ecology,r,cell):return false
		var local:Dictionary=Buildings.radio_incidents(ecology,r)
		if local.is_empty():return false
		var target:String=region_active if action=="radio_incidents" else action.trim_prefix("remote_incidents:")
		var report:Dictionary=local if target==region_active else {}
		if target!=region_active:
			if not region_dormant.has(target):return false
			var state:Variant=RegionSession.decode(region_dormant[target])
			if not state is Dictionary:return false
			report=Buildings.radio_incidents_from_snapshot(state,RegionSession.Atlas.dimensions(target))
		if report.is_empty():
			player_feedback("最近检查点无供电通讯站");return false
		var lines:PackedStringArray=[]
		for row in report.rows:
			var name:String=ecology.LegacyWorld.KINDS[row.kind]
			if row.species!="":name+=" "+ecology.Profiles.name_of(row.species)
			if row.item!="":name+=" "+ecology.individual.catalog.display_name("items",row.item)
			lines.append("%s %s 第%d日"%[name,str(row.cell),int(row.minute/1440)+1])
		player_feedback(target+" · 历史报告（非实时定位）· "+(" / ".join(lines) if not lines.is_empty() else "暂无已核实奇遇"))
		return true
	if action.begins_with("remote_radio:"):return remote_radio(r,action.trim_prefix("remote_radio:"))
	if action.begins_with("remote_portal:"):return begin_portal_travel(r,action.trim_prefix("remote_portal:"))
	if action=="radio_report":
		if not Buildings.near(ecology,r,cell):return false
		var readings:=Buildings.radio_report(ecology,r)
		if readings.is_empty():player_feedback("通信台未供电或没有在线信号");return false
		var lines:PackedStringArray=[]
		for row in readings:
			lines.append("%s · %.1f°C · 光照 %.0f%% · 电能 %d"%[str(row.cell),row.temperature,row.light*100.0,row.charge])
		player_feedback(" / ".join(lines.slice(0,4)));return true
	if action.begins_with("service:travel:"):
		if not native_avatar.active() or busy or human_fight.active() or not craft_job.is_empty():return false
		native_avatar.push_ui(self)
		var ok:=Buildings.operate(ecology,player_survival,r,cell,action)
		if ok:native_avatar.sync_view(self);live_save_dirty=true
		player_feedback("传送完成" if ok else "传送失败：检查两端供电、伙伴和安全落点")
		return ok
	if action=="incubator_status":
		if Buildings.TYPES[Buildings.type_of(r)].get("service","")!="incubator" or not Buildings.near(ecology,r,cell) or not Buildings.power_active(ecology,r):player_feedback("孵化监测器未供电或距离过远");return false
		var eggs:Array=[]
		for uid in Training.team(ecology,Training.PLAYER):
			var egg:Dictionary=ecology.animals[uid]
			if Training.incubating(egg):eggs.append("%s · 剩余 %d 分钟"%[ecology.Profiles.name_of(egg.species_id),maxi(0,ecology.Reproduction.incubation(egg)-int(egg.stage_age))])
		player_feedback("没有携带中的蛋" if eggs.is_empty() else " / ".join(eggs))
		return true
	if action=="inspect_facility":
		var typ:String=Buildings.type_of(r)
		if Buildings.power_role(r)!="":
			var spec:Dictionary=Buildings.TYPES[typ]
			if spec.get("sensor",false):
				if not Buildings.power_active(ecology,r):player_feedback("传感器未供电");return false
				var p:Vector2i=ecology.pos(r.cell)
				var rule:=Buildings.setting(r)
				var metric:String=rule.get("metric","")
				var value:=Buildings.measure(ecology,p,metric) if metric!="" and metric!="clock" else NAN
				player_feedback("%s ? %s%s"%[rule.get("label",""),"ON" if Buildings.signal_value(ecology,r) else "OFF",(" ? %.2f"%value) if is_finite(value) else ""])
			elif Buildings.power_role(r)=="battery":player_feedback("电量 %d/%d"%[r.building.charge,spec.charge_capacity])
			else:player_feedback("供电状态："+("运行" if Buildings.power_active(ecology,r) else "待机"))
			return true
		if Buildings.TYPES[typ].get("inspect_actor",false):
			player_feedback("生命 %.0f · 体力 %.0f · 饥饿 %.0f · 口渴 %.0f"%[player_survival.hp,player_survival.energy,player_survival.hunger,player_survival.thirst])
		elif Buildings.TYPES[typ].get("inspect_local",false):
			player_feedback("附近建筑 %d · 生物 %d"%[ecology.indexed_resource_ids("structure",cell,12).size(),ecology.animals.size()])
		else:return false
		return true
	if action.begins_with("produce_"):
		var recipe:String=action.trim_prefix("produce_")
		if not Equipment.RECIPES.has(recipe) or Buildings.TYPES[Buildings.type_of(r)].get("production_recipe","")!=recipe:return false
		open_craft()
		if not is_instance_valid(craft_view) or not craft_view.visible:return false
		craft_view.select_recipe(recipe);return true
	if action in ["craft","cook","prepare","smelt","forge","compost"]:
		var station:Dictionary=Buildings.TYPES.get(Buildings.type_of(r),{})
		if station.get("station_action","")!=action:return false
		if station.get("station_hot",false) and not Buildings.lit(ecology,r):player_feedback("请先添加燃料");return false
		open_craft()
		if action!="craft" and is_instance_valid(craft_view) and craft_view.visible:
			craft_view.select_recipe({"cook":"cooked_fruit","prepare":"fruit_salad","smelt":"smelt","forge":"forge_blade","compost":"compost"}[action])
		return is_instance_valid(craft_view) and craft_view.visible
	if action=="storage":
		close_player_panels("storage")
		if not is_instance_valid(storage_view):storage_view=StorageView.new();add_child(storage_view)
		storage_view.open_for(self,r.id);return true
	if action in ["sleep","rest"]:
		if (action=="sleep" and Buildings.sleep_bonus(r)<=1.0) or (action=="rest" and Buildings.rest_bonus(r)<=1.0):return false
		if ecology.pos(r.cell)!=cell:player_feedback("需要到达设施所在格");return false
		if automatic:auto_player.set_activity(self,action)
		else:player_rest_toggle(action)
		return player_survival.activity==action
	var id:String=r.id
	var old_hp:float=float(r.building.hp)
	var ok:=Buildings.operate(ecology,player_survival,r,cell,action)
	if ok:
		if action in ["demolish","team_demolish"] and is_instance_valid(ecology_view) and ecology_view.plants.has(id):
			ecology_view.resource_break_feedback(r,ecology_view.plants[id],old_hp)
		refresh_building(id);player_gesture("","work")
	player_feedback(("当前配置："+str(Buildings.setting(r).get("label","")) if action.begins_with("configure") else "操作完成") if ok else "条件不足：请检查能源、材料或占用者")
	return ok
func player_auto_toggle()->void:
	if ecology==null or not trainer_input_ready():player_feedback("当前无法切换托管");return
	if native_avatar.active() and not auto_player.enabled:cancel_craft()
	auto_player.reset(self,not auto_player.enabled)
	if native_avatar.active():native_avatar.sync_control(self)
	player_feedback("托管开启：自主生存、储备与发展" if auto_player.enabled else "已恢复手动")
func player_auto_manual()->void:
	if auto_player.enabled:
		auto_player.reset(self,false)
		if native_avatar.active():native_avatar.sync_control(self)
func refresh_camp(delta:float)->void:
	if not is_instance_valid(player) or not is_instance_valid(sprite):return
	if not is_instance_valid(camp_view):
		camp_view=CampView.new();player.add_child(camp_view)
	camp_view.sync(self,delta)
const TradeView=preload("res://runtime/ecology/ecology_trade_view.gd")
var trade_view:AcceptDialog
func open_trade(uid:String)->void:
	if not trainer_input_ready() or not is_ecology_map(map_id) or human_fight.active() or Training.trade_owner(ecology,cell,uid)=="":player_feedback("请靠近空闲的人类居民");return
	close_player_panels("trade");player_nav_cancel();cancel_build()
	if not is_instance_valid(trade_view):trade_view=TradeView.new();add_child(trade_view)
	trade_view.open_for(self,uid)
func close_player_panels(except_view:String="")->void:
	if except_view!="bag":player_bag_close()
	for pair in [["trade",trade_view],["craft",craft_view],["storage",storage_view],["pc",pc_view],["energy",player_energy_view],["human",human_editor],["atlas",region_panel]]:
		if pair[0]!=except_view and is_instance_valid(pair[1]):pair[1].hide()
	if is_instance_valid(ecology_view):
		if except_view!="research" and is_instance_valid(ecology_view.skill_editor):ecology_view.skill_editor.hide()
		if except_view!="inspect":
			ecology_view.formal_inspect_open=false
			if is_instance_valid(ecology_view.inspector):ecology_view.inspector.hide()
	for menu in [trainer_menu,player_ball_menu,human_power_menu,hud_more]:
		if is_instance_valid(menu):menu.hide()
	hud_details=false
	orbit_capture(false)
func primary_panel_open()->bool:
	if player_bag_open():return true
	for panel in [trade_view,craft_view,storage_view,pc_view,player_energy_view,human_editor,region_panel]:
		if is_instance_valid(panel) and panel.visible:return true
	return is_instance_valid(ecology_view) and ((is_instance_valid(ecology_view.skill_editor) and ecology_view.skill_editor.visible) or (is_instance_valid(ecology_view.inspector) and ecology_view.inspector.visible))
func open_equipment()->void:open_craft("gear")
func open_craft(mode:String="craft")->void:
	if not trainer_input_ready() or not is_ecology_map(map_id) or human_fight.active():player_feedback("请在地面安全处制作与装备");return
	close_player_panels("craft");cancel_build()
	if not is_instance_valid(craft_view):craft_view=CraftView.new();add_child(craft_view)
	craft_view.open_for(self,mode)
func queue_gear(kind:String,id:String,automatic:bool=false)->void:
	if not trainer_input_ready() or not is_ecology_map(map_id) or human_fight.active() or not craft_job.is_empty() or not gear_pending.is_empty():player_feedback("当前无法进行装备或制作操作");return
	if native_avatar.active() and not automatic:player_auto_manual()
	gear_pending={"world":ecology.get_instance_id(),"map":map_id,"cell":cell,"kind":kind,"id":id}
func cancel_craft(message:String="")->void:
	if ecology!=null and ecology.has_meta("manual_craft_station"):ecology.remove_meta("manual_craft_station")
	if craft_job.is_empty() and gear_pending.is_empty():return
	craft_job={};gear_pending={}
	if message!="":player_feedback(message)
	if is_instance_valid(craft_view) and craft_view.visible:craft_view.refresh(true)
func pump_gear()->void:
	if ecology==null or ecology.biology_pending():return
	if not gear_pending.is_empty():
		var q:=gear_pending;gear_pending={}
		if q.world!=ecology.get_instance_id() or q.map!=map_id or q.cell!=cell or autosave_suspended or human_fight.active():return
		match q.kind:
			"equip","unequip":
				var ok:bool=Equipment.equip(ecology,player_equipment,q.id) if q.kind=="equip" else Equipment.unequip(ecology,player_equipment,q.id)
				player_feedback("已更新装备" if ok else "无法更换装备")
				if ok:live_save_dirty=true
			"craft","repair":
				var repair:bool=q.kind=="repair"
				var why:=Equipment.can_work(ecology,player_equipment,player_survival,q.id,repair)
				if why!="":player_feedback(why)
				else:
					player_nav_cancel()
					var recipe:=Equipment.recipe(q.id,repair)
					var duration:int=Equipment.station_duration(ecology,cell,recipe)
					if not Equipment.heat_remaining(ecology,cell,recipe):
						player_feedback("燃料剩余时间不足以完成配方");return
					craft_job={"world":ecology.get_instance_id(),"map":map_id,"cell":cell,"id":q.id,"repair":repair,"started":ecology.minute,"duration":duration}
					if recipe.has("station"):
						var station:Dictionary=Buildings.nearby(ecology,cell,str(recipe.station))
						if ecology.HumanNPC.station_busy(ecology,player_native_actor(),station.id):
							craft_job={};player_feedback("工位正在被使用");return
						craft_job.station=station.id
						ecology.set_meta("manual_craft_station",station.id)
						if recipe.get("hot",false):craft_job.heat_until=station.building.fuel_until
						if recipe.get("powered",false):craft_job.powered=true
					player_survival.activity="awake"
					player_feedback("开始制作，保持在原地；完成时扣除材料及体力")
	if not craft_job.is_empty():
		var job:=craft_job
		if job.world!=ecology.get_instance_id() or job.map!=map_id or job.cell!=cell or human_fight.active() or player_survival.hp<=0 or player_survival.activity!="awake":
			cancel_craft("制作中断，未扣除材料")
		elif job.has("station") and (not ecology.resources.has(job.station) or (job.has("heat_until") and (not Buildings.lit(ecology,ecology.resources[job.station]) or ecology.resources[job.station].building.fuel_until!=job.heat_until))):
			cancel_craft("生产设施或炉火已失效，未扣除材料")
		elif job.get("powered",false) and not Buildings.power_active(ecology,ecology.resources.get(job.station,{})):
			cancel_craft("供电中断，未扣除材料")
		elif ecology.minute-int(job.started)>=int(job.duration):
			craft_job={}
			if ecology.has_meta("manual_craft_station"):ecology.remove_meta("manual_craft_station")
			var result:=Equipment.complete(ecology,player_equipment,player_survival,job.id,job.repair,Training.PLAYER,cell,str(job.get("station","")))
			if result.ok:
				player_feedback(("修理完成：" if job.repair else "制作完成：")+ecology.individual.catalog.display_name("items",result.item))
				player_gesture("","work");live_save_dirty=true
			else:player_feedback(result.reason)
	if is_instance_valid(craft_view) and craft_view.visible:craft_view.refresh()
var human_fight=HumanCombat.new()
const NativeAvatar=preload("res://runtime/ecology/ecology_native_avatar.gd")
var native_avatar=NativeAvatar.new()
func activate_native_avatar()->bool:
	if native_avatar.active():return true
	if not native_avatar.activate(self):return false
	human_fight.native_ref=weakref(native_avatar)
	if is_instance_valid(ecology_view):ecology_view.sync_actors(false)
	live_save_dirty=true
	return true
const PlayerIdentity=preload("res://runtime/ecology/ecology_player_identity.gd")
var player_identity:Dictionary={}
func player_native_actor()->Dictionary:
	if native_avatar.active():return native_avatar.body(self)
	if player_identity.is_empty():player_identity=PlayerIdentity.fresh(ecology)
	return PlayerIdentity.actor(ecology,player_identity,player_skills,player_survival)
var human_editor:AcceptDialog
var human_power_menu:PopupMenu
var human_pending:Dictionary={}
var human_clock_fraction:=0.0
var human_skill_button:Button
var human_power_button:Button
func human_skill_fx(at:Vector2,p:Dictionary)->void:
	var fx:=PlayerUI.pulse(actor_layer,at+Vector2(16,24))
	var color:Color=Color(ecology.Realtime.Program.PALETTE.get(p.mix.keys()[0],"ffffff"))
	fx.modulate=color
func human_combat_point()->Vector2:
	return player.position-Vector2(16,32) if is_instance_valid(player) else Vector2(cell*32)
func player_combat_damage(amount:float,p:Dictionary)->void:
	if not is_instance_valid(ecology_view) or not is_instance_valid(player):return
	var types:Array=ecology_view.animator.skill_atlas.ordered(p)
	var typ:String=types[0] if not types.is_empty() else "NORMAL"
	ecology_view.animator.floating_damage_at(actor_layer,player.global_position+Vector2(0,-36),amount,typ)
	if is_instance_valid(sprite):
		sprite.modulate=Color(1.0,0.55,0.55,1.0)
		var tw:=sprite.create_tween()
		tw.tween_property(sprite,"modulate",Color.WHITE,0.20)
func player_combat_gesture(uid:String,p:Dictionary,heading:Vector2)->void:
	if not is_instance_valid(sprite) or busy:return
	if player_pose_tween!=null and player_pose_tween.is_valid():
		player_pose_tween.kill();sprite.position=player_pose_base;sprite.rotation=0.0
	if absf(heading.x)>absf(heading.y):direction=6 if heading.x>0 else 4
	else:direction=2 if heading.y>0 else 8
	player_pose_base=sprite.position;_update_sprite(1)
	var part:String=ecology.Realtime.BodySkill.part_for(Human.projection(player_skills,player_survival),p.base)
	var extent:=10.0 if part=="foot" else 6.0 if part=="hand" else 4.0
	var lift:=5.0 if part=="foot" else 2.0
	var turn:=heading.x*(0.18 if part=="foot" else 0.09)
	player_pose_tween=create_tween()
	player_pose_tween.tween_property(sprite,"position",player_pose_base-heading*2,0.18)
	player_pose_tween.tween_callback(func():_update_sprite(3))
	player_pose_tween.tween_property(sprite,"position",player_pose_base+heading*extent+Vector2(0,-lift),0.10)
	player_pose_tween.parallel().tween_property(sprite,"rotation",turn,0.10)
	player_pose_tween.tween_property(sprite,"position",player_pose_base,0.15)
	player_pose_tween.parallel().tween_property(sprite,"rotation",0.0,0.15)
	player_pose_tween.tween_callback(func():
		if not busy:_update_sprite(0)
	)
func player_tool_visual(id:String,heading:Vector2)->void:
	var tex:=PlayerUI.item_icon(id)
	if tex==null or not is_instance_valid(actor_layer):return
	var n:=Sprite2D.new();n.texture=tex;n.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;n.z_index=25
	var size:=tex.get_size()
	n.scale=Vector2.ONE*minf(1.0,22.0/maxf(size.x,size.y));n.position=Vector2(cell*32)+Vector2(16,16)+heading*12
	n.rotation=heading.angle()-0.7;actor_layer.add_child(n)
	var tw:=n.create_tween()
	tw.tween_property(n,"rotation",heading.angle()+0.7,0.20)
	tw.parallel().tween_property(n,"position",n.position+heading*11,0.20)
	tw.tween_property(n,"modulate:a",0.0,0.14);tw.tween_callback(n.queue_free)
func human_cast_visual(cast:Dictionary,at:Vector2)->void:
	if not is_instance_valid(cast.get("visual")):
		var n:=Sprite2D.new();n.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;n.z_index=8
		actor_layer.add_child(n);cast.visual=n
	var element:String=str(cast.program.mix.keys()[0])
	var tex:Texture2D=ecology_view.animator.skill_atlas.frame(element,int(cast.age/5)%4) if is_instance_valid(ecology_view) else null
	if tex==null:tex=PlayerUI.texture("particle")
	cast.visual.texture=tex
	if tex!=null:cast.visual.scale=Vector2.ONE*minf(1.0,20.0/maxf(tex.get_width(),tex.get_height()))
	cast.visual.position=at+Vector2(16,16)
func open_human_editor()->void:
	if ecology==null or not is_ecology_map(map_id) or not region_pending.is_empty() or human_fight.active():player_feedback("请在自身战斗结束后研发");return
	if player_survival.hp<=0:player_feedback("请先恢复生命");return
	close_player_panels("human")
	if not is_instance_valid(human_editor):
		human_editor=HumanEditor.new();add_child(human_editor)
		human_editor.recipe_submitted.connect(func(p):queue_human("recipe",p))
		human_editor.chain_submitted.connect(func(p):queue_human("chain",p))
		human_editor.equip_requested.connect(func():queue_human("equip",{}))
	if is_instance_valid(ecology_view) and is_instance_valid(ecology_view.skill_editor):ecology_view.skill_editor.hide()
	if is_instance_valid(player_energy_view):player_energy_view.hide()
	human_editor.open_for(ecology,player_native_actor() if native_avatar.active() else Human.projection(player_skills,player_survival))
func open_human_powers()->void:
	if ecology==null or not is_ecology_map(map_id):return
	if not is_instance_valid(human_power_menu):
		human_power_menu=PopupMenu.new();human_power_menu.theme=player_ui_theme;add_child(human_power_menu)
		human_power_menu.id_pressed.connect(func(_i):open_human_editor())
	human_power_menu.clear()
	human_power_menu.add_item("普通 / 格斗 · 物理招式研发",0)
	human_power_menu.add_item("波导、超能力、常磐之力暂未开放",1)
	human_power_menu.set_item_disabled(1,true)
	human_power_menu.reset_size();human_power_menu.popup(Rect2i(Vector2i(human_power_button.get_global_rect().end),Vector2i.ZERO))
func queue_human(kind:String,data:Dictionary)->void:
	if ecology==null or autosave_suspended or not region_pending.is_empty() or human_fight.active():player_feedback("自身战斗或换区期间不可修改配方");return
	if not human_pending.is_empty():player_feedback("已有自身技能操作等待结算");return
	human_pending={"world":ecology.get_instance_id(),"kind":kind,"data":data.duplicate(true)}
func pump_human()->void:
	if human_pending.is_empty() or ecology.biology_pending():return
	var q:=human_pending;human_pending={}
	if q.world!=ecology.get_instance_id() or autosave_suspended or human_fight.active():return
	var P=ecology.Realtime.Program;var ok:=false
	if native_avatar.active():
		var a:Dictionary=native_avatar.body(self)
		match q.kind:
			"recipe":ok=P.configure(ecology,a,q.data)
			"chain":ok=P.configure_chain(ecology,a,q.data)
			"equip":ok=P.equip(ecology,a,true)
			"train":ok=ecology.HumanNPC.train_talent(ecology,a,q.data.talent)
			"heal":ok=native_avatar.attack(self,"","recipe")
		native_avatar.publish(self)
	else:
		match q.kind:
			"recipe":ok=Human.configure(P,player_skills,player_survival,q.data)
			"chain":
				var plan:Dictionary=P.lower_plan(q.data)
				if P.plan_allowed(ecology,Human.projection(player_skills,player_survival),plan):
					player_skills.skill_chain=plan;ok=true
			"equip":ok=Human.equip(P,player_skills)
			"train":ok=Human.train(player_skills,player_survival,q.data.talent)
			"heal":ok=human_fight.start(self,"","recipe")
	if ok:
		player_feedback("自身技能设置成功" if q.kind!="train" else "研习完成，休息恢复体力后继续")
		live_save_dirty=true
		if is_instance_valid(human_editor) and human_editor.visible:human_editor.open_for(ecology,player_native_actor() if native_avatar.active() else Human.projection(player_skills,player_survival))
	else:player_feedback("未执行：能力、熟练度、体力或研习间隔不足")
var survival_world:=0
var survival_minute:=-1
var survival_bars:Dictionary={}
var survival_label:Label
var survival_panel:PanelContainer
var survival_food_pending:Dictionary={}
func sync_player_needs()->void:
	if ecology==null or not ecology.initialized or ecology.biology_pending():return
	if native_avatar.active():native_avatar.push_ui(self);return
	var id:int=ecology.get_instance_id()
	if survival_world!=id or survival_minute<0 or ecology.minute<survival_minute:
		survival_world=id;survival_minute=ecology.minute;return
	var elapsed:int=ecology.minute-survival_minute
	Equipment.tick_camp(ecology,player_equipment,player_survival,elapsed,is_cave_map(map_id))
	player_skills.practice_wait=maxi(0,int(player_skills.practice_wait)-elapsed)
	survival_minute=ecology.minute
func player_rest_toggle(mode:String)->void:
	if busy or dialog_open or not region_pending.is_empty():return
	if human_fight.active():player_feedback("请先脱离自身战斗");return
	player_auto_manual()
	cancel_craft("制作取消，未扣除材料")
	sync_player_needs()
	player_nav_cancel()
	player_survival.activity="awake" if player_survival.activity==mode else mode
	player_feedback("正在睡觉（移动唤醒）" if player_survival.activity=="sleep" else "正在休息（移动结束）" if player_survival.activity=="rest" else "已起身")
	_commit_autosave()
func player_eat_request(id:String)->void:
	if ecology==null or not region_pending.is_empty() or autosave_suspended:return
	survival_food_pending={"world":ecology.get_instance_id(),"item":id}
func pump_player_food()->void:
	if survival_food_pending.is_empty() or ecology==null:return
	if survival_food_pending.world!=ecology.get_instance_id() or autosave_suspended:survival_food_pending.clear();return
	if ecology.biology_pending():return
	var id:String=survival_food_pending.item
	survival_food_pending.clear();sync_player_needs()
	var needs:Dictionary=native_avatar.body(self) if native_avatar.active() else player_survival
	var ok:bool=Equipment.use_item(ecology,needs,id) if Equipment.usable(id) else Survival.eat(ecology,needs,id)
	if native_avatar.active():native_avatar.publish(self)
	player_feedback("已使用 "+ecology.individual.catalog.display_name("items",id) if ok else "物品不足、背包已满或当前不需要使用")
	if ok:live_save_dirty=true
	if is_instance_valid(player_bag_view) and player_bag_view.visible:player_bag_view.refresh(true)
	_commit_autosave()
func player_feedback(message:String)->void:
	player_hud_timeout=4.0
	if is_instance_valid(ecology_view):
		ecology_view.interaction_notice=message;ecology_view.notice_until=ecology.minute+20
	else:region_notice(message)
func player_contact_at(at:Vector2i,a:Dictionary,limit:int)->bool:
	return Training.physical_contact(ecology,at,a,limit)
func player_intent_ready(q:Dictionary,at:Vector2i)->bool:
	if q.kind.begins_with("resource_build_") and q.kind not in ["resource_build_sleep","resource_build_rest"]:
		if not Buildings.near(ecology,ecology.resources.get(q.uid,{}),at):return false
		if q.kind.begins_with("resource_build_team_practice_skill:"):
			var uid:String=q.kind.trim_prefix("resource_build_team_practice_skill:")
			var a:Dictionary=ecology.animals.get(uid,{})
			return not a.is_empty() and Training.owned(a,Training.PLAYER) and (q.get("practice_authorized",false) or Training.contact(ecology,Training.PLAYER,at,a,6))
		return true
	if q.kind in ["resource_build_sleep","resource_build_rest"]:
		var r:Dictionary=ecology.resources.get(q.uid,{})
		return at==q.point and Buildings.same_level(ecology,r,Training.PLAYER) and (Buildings.upper(r) or ecology.resource_at(q.point)==q.uid)
	if q.kind in ["resource_drink","resource_fill"] and ecology.water_cells.has(ecology.key(q.point)):
		return ecology.Entities.Basins.at(ecology,q.point).get("id","")==q.uid and ecology.distance(at,q.point)<=1
	if q.kind.begins_with("resource_"):return ecology.resource_at(q.point)==q.uid and ecology.distance(at,q.point)<=1
	if not ecology.animals.has(q.uid):return false
	var a:Dictionary=ecology.animals[q.uid]
	if q.kind=="human_attack":return human_fight.valid_target(self,a) and player_contact_at(at,a,human_fight.range_for(self,q.value))
	if q.kind=="toggle" and Training.contained(a):return true
	var limit:int={"inspect":3,"greet":3,"join":5,"throw":5,"toggle":6,"start":7,"approach":1}.get(q.kind,3)
	if not player_contact_at(at,a,limit):return false
	if q.kind=="start":
		return ecology.animals.has(q.member) and ecology.Realtime.Command.hear(ecology,Training.PLAYER,at,ecology.animals[q.member])
	return true
func player_intent_route(q:Dictionary)->bool:
	if q.kind in ["resource_build_sleep","resource_build_rest"]:
		var target:Vector2i=q.point
		var route:=player_nav_route(target)
		if cell!=target and route.is_empty():return false
		player_nav_path=route;player_nav_goal=target;player_nav_world=ecology.get_instance_id();player_nav_map=map_id;player_nav_failures=0;player_nav_retry=0.0;return true
	var at:Vector2i=q.point if q.kind.begins_with("resource_") else ecology.pos(ecology.animals[q.uid].cell)
	var radius:int={"inspect":3,"greet":3,"join":5,"throw":5,"toggle":6,"start":7,"approach":1,"resource_inspect":1,"resource_approach":1}.get(q.kind,3)
	if q.kind=="human_attack":radius=human_fight.range_for(self,q.value)
	var choices:Array[Vector2i]=[]
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var p:=at+Vector2i(x,y)
			if p==at or absi(x)+absi(y)>radius or not player_nav_candidate(p):continue
			if player_intent_ready(q,p):choices.append(p)
	choices.sort_custom(func(a,b):return a.distance_squared_to(cell)<b.distance_squared_to(cell))
	for p in choices.slice(0,16):
		var route:=player_nav_route(p)
		if p==cell or not route.is_empty():
			player_nav_path=route;player_nav_goal=p;player_nav_world=ecology.get_instance_id();player_nav_map=map_id;player_nav_failures=0;player_nav_retry=0.0;return true
	return false
func player_order(kind:String,uid:String,member:String="",value:String="")->void:
	player_nav_cancel()
	if ecology==null or not is_ecology_map(map_id) or not ecology.animals.has(uid):return
	player_intent={"kind":kind,"uid":uid,"member":member,"value":value,"map":map_id,"world":ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
	player_intent_clock=0.0
	player_intent_tick(0.0)
func player_intent_tick(delta:float)->void:
	if player_intent.is_empty():return
	var q:=player_intent.duplicate()
	if ecology==null or map_id!=q.map or ecology.get_instance_id()!=q.world:
		player_nav_cancel();return
	var available:bool=ecology.resource_at(q.point)==q.uid and ecology.resources.has(q.uid) if q.kind.begins_with("resource_") else ecology.animals.has(q.uid) and ecology.animals[q.uid].alive and (ecology.visible_body(ecology.animals[q.uid]) or (q.kind=="toggle" and Training.contained(ecology.animals[q.uid])))
	# Resource identity plus canonical grid coordinates, not raw JSON array
	# equality (restored integral coordinates can be represented as floats).
	if q.kind.begins_with("resource_build_"):available=Buildings.is_building(ecology.resources.get(q.uid,{})) and ecology.pos(ecology.resources[q.uid].cell)==q.point
	if q.kind in ["resource_drink","resource_fill"] and ecology.water_cells.has(ecology.key(q.point)):available=ecology.Entities.Basins.at(ecology,q.point).get("id","")==q.uid
	if not available or Time.get_ticks_msec()>int(q.deadline):
		auto_player.receipt(self,q,false)
		player_nav_cancel();player_feedback("目标已离开或等待超时");return
	if busy or dialog_open or autosave_suspended or ecology.biology_pending():return
	if q.kind.begins_with("resource_build_team_practice_skill:"):
		var uid:String=q.kind.trim_prefix("resource_build_team_practice_skill:")
		var trainee:Dictionary=ecology.animals.get(uid,{})
		if not trainee.is_empty() and Training.owned(trainee,Training.PLAYER) and Training.contact(ecology,Training.PLAYER,cell,trainee,6):
			player_intent.practice_authorized=true;q.practice_authorized=true
	if player_intent_ready(q,cell):
		if q.kind.begins_with("resource_build_team_practice_skill:"):
			var uid:String=q.kind.trim_prefix("resource_build_team_practice_skill:")
			var outcome:String=ecology.Realtime.Program.target_prepare(ecology,ecology.animals.get(uid,{}),ecology.resources[q.uid],Training.PLAYER,cell,q.get("practice_authorized",false))
			if outcome=="moving":
				player_nav_path.clear();player_nav_goal=Vector2i(-1,-1)
				player_feedback("伙伴正在寻找安全的训练位置…");return
			if outcome!="ready":
				auto_player.receipt(self,q,false);player_nav_cancel();player_feedback("无法训练：伙伴须在场、愿意行动且拥有通畅释放路线");return
		player_nav_cancel()
		if q.kind in ["approach","resource_approach"]:
			auto_player.receipt(self,q,true);return
		if q.kind=="human_attack":
			if not human_fight.start(self,q.uid,q.value):player_feedback("目标或自身技能不可用")
			return
		if q.kind=="resource_inspect":
			ecology_view.formal_inspect_open=true;ecology_view.inspect_at(q.point);return
		if q.kind=="resource_drink":
			sync_player_needs()
			var ok:=Survival.drink(ecology,player_survival,cell,q.point)
			auto_player.receipt(self,q,ok)
			player_feedback("已饮用水源" if ok else "水源不可饮用、已耗尽或不需要饮水")
			_commit_autosave();return
		if q.kind=="resource_fill":
			var ok:=Equipment.fill_canteen(ecology,cell,q.point)
			auto_player.receipt(self,q,ok)
			player_feedback("水壶已装满" if ok else "没有空壶、水源不足或不可饮用")
			if ok:live_save_dirty=true;_commit_autosave()
			return
		if q.kind.begins_with("resource_build_"):
			sync_player_needs()
			var ok:=building_action(ecology.resources[q.uid],q.kind.trim_prefix("resource_build_"),q.get("auto",false))
			auto_player.receipt(self,q,ok)
			if ok:live_save_dirty=true
			return
		if q.kind=="resource_fiber":
			cancel_craft("采集中断制作，未扣除材料");sync_player_needs()
			var n:=Survival.fiber(ecology,player_survival,ecology.resources[q.uid],cell)
			auto_player.receipt(self,q,n>0)
			if n>0:player_gesture("","work");live_save_dirty=true
			player_feedback("采集植物纤维 ×%d"%n if n>0 else "草丛不足或体力不足")
			return
		if q.kind in ["resource_break","resource_material"]:
			cancel_craft("采集中断制作，未扣除材料")
			sync_player_needs()
			var resource:Dictionary=ecology.resources[q.uid]
			var tool:=Equipment.work(ecology,player_equipment,Survival.material_kind(resource))
			var result:=Survival.gather(ecology,player_survival,resource,cell,q.kind=="resource_break",tool)
			auto_player.receipt(self,q,result.ok)
			if not result.ok:player_feedback(result.reason);return
			if result.get("tool_used",false):
				Equipment.damage(ecology,player_equipment,tool.id,1)
				player_tool_visual(tool.id,Vector2(cell).direction_to(Vector2(q.point)))
			player_gesture("","work")
			if result.get("treasure","")!="":
				var witnesses:Array[String]=ecology.Experience.shared_observation(ecology,Training.PLAYER,cell,{},"\u73cd\u7a00\u77ff\u7269 "+ecology.individual.catalog.display_name("items",result.treasure),q.point,q.uid)
				player_feedback("发现珍稀矿物！ "+ecology.individual.catalog.display_name("items",result.treasure)+" ×1"+(" \u00b7 "+str(witnesses.size())+" \u4f4d\u4f19\u4f34\u7559\u4e0b\u5171\u540c\u7ecf\u5386" if not witnesses.is_empty() else ""))
			elif result.amount>0:player_feedback("已采集 %s ×%d"%[ecology.individual.catalog.display_name("items",result.item),result.amount])
			else:player_feedback("资源耐久 %.0f/100"%result.health)
			ecology_view.sync_actors();_commit_autosave();return
		if q.kind=="resource_harvest":
			var r:Dictionary=ecology.resources[q.uid]
			var drop:String=ecology.Entities.Berries.harvest(ecology,r,cell,Training.PLAYER,3 if q.get("auto",false) else 32)
			auto_player.receipt(self,q,drop!="")
			player_feedback("果实已落地，请拾取" if drop!="" else "没有成熟果实或附近无落果空间")
			if drop!="":
				ecology_view.local_resource_minute=-1;ecology_view.make_resources();live_save_dirty=true
			return
		if q.kind in ["resource_irrigate","resource_compost"]:
			cancel_craft();sync_player_needs()
			var ok:bool=ecology.Entities.Berries.tend(ecology,ecology.resources[q.uid],cell,player_survival,q.kind=="resource_irrigate")
			if ok:player_gesture("","work");live_save_dirty=true
			player_feedback("土壤已改良" if ok else "材料、体力不足或土壤已接近饱和")
			return
		if q.kind=="resource_pickup":
			if not ecology.trainers.has(Training.PLAYER) and not Training.register(ecology,Training.PLAYER,Training.STARTER_BALLS):
				player_feedback("无法初始化原生背包");return
			var n:int=ecology.Entities.Berries.pickup(ecology,ecology.resources[q.uid],cell,Training.PLAYER)
			auto_player.receipt(self,q,n>0)
			if n>0:live_save_dirty=true
			player_feedback("已拾取果实 ×%d"%n if n>0 else "果实已被取走或背包已满")
			return
		if q.kind=="inspect":
			ecology_view.selected=q.uid;ecology_view.formal_inspect_open=true;ecology_view.update_hud();return
		if q.kind=="start":
			trainer_battle_notice("start","",trainer_battle_action("start","",q.uid,"always",q.member));return
		if q.kind=="partner_feed":
			var a:Dictionary=ecology.animals.get(q.uid,{})
			var ok:bool=Training.owned(a,Training.PLAYER) and not Training.contained(a) and not ecology.Defense.active(a) and Training.contact(ecology,Training.PLAYER,cell,a,3) and (a.hunger>=10 or a.thirst>=10) and ecology.Entities.Berries.taste(a,q.value)>0 and ecology.Entities.Berries.feed_from_bag(ecology,q.value,q.uid,Training.PLAYER)
			if ok:
				live_save_dirty=true;player_gesture(q.uid,"greet")
				player_feedback(ecology.Profiles.name_of(a.species_id)+" 吃下喜欢的 "+ecology.individual.catalog.display_name("items",q.value))
				_commit_autosave()
			else:player_feedback("暂时无法投喂：距离、状态或背包物品已变化")
			return
		var result:=trainer_action(q.kind,q.uid,q.value if q.value!="" else player_ball_choice)
		auto_player.receipt(self,q,result.get("ok",false))
		if result.get("ok",false) and q.kind=="greet":player_gesture(q.uid,"greet")
		trainer_notice(q.kind,result);return
	player_intent_clock-=delta
	if player_intent_clock>0.0:return
	player_intent_clock=0.35
	if player_nav_goal.x>=0 and player_intent_ready(q,player_nav_goal) and not player_nav_path.is_empty():return
	if not player_intent_route(q):
		auto_player.receipt(self,q,false)
		player_nav_cancel();player_feedback("没有可安全接近目标的路线");return
	player_feedback("正在接近目标…")
func player_party_select(uid:String)->void:
	var ids:=Training.team(ecology,Training.PLAYER)
	if uid not in ids or ecology.animals[uid].is_egg:return
	trainer_cursor=ids.find(uid)
	if is_instance_valid(ecology_view):
		ecology_view.selected=uid;ecology_view.update_hud()
	trainer_panel_key="";trainer_panel_clock=0.0;player_party_key=""
	if is_instance_valid(trainer_panel):trainer_panel.hide()
	trainer_panel_update()
	player_party_refresh()
func player_party_toggle(uid:String)->void:
	if ecology.animals[uid].is_egg:return
	player_party_select(uid)
	if Training.contained(ecology.animals[uid]):trainer_notice("toggle",trainer_action("toggle",uid))
	else:player_order("toggle",uid)
func player_party_refresh()->void:
	if not is_instance_valid(player_party_panel) or ecology==null:return
	var ids:=Training.team(ecology,Training.PLAYER)
	var parts:Array=[]
	var bag=Training.bag(ecology,Training.PLAYER)
	var count:int=bag.quantity(player_ball_choice) if bag!=null else Training.STARTER_BALLS if player_ball_choice=="POKEBALL" else 0
	var selected:=trainer_battle_member()
	for uid in ids:
		var a:Dictionary=ecology.animals[uid]
		parts.append([uid,"egg" if a.is_egg else a.species_id,Training.contained(a),a.get("level",1)])
	var stamp:=str([parts,selected,player_ball_choice,count])
	if stamp!=player_party_key:
		player_party_key=stamp
		for child in player_party_row.get_children():player_party_row.remove_child(child);child.queue_free()
		for i in range(ids.size()):
			var slot:=VBoxContainer.new();slot.add_theme_constant_override("separation",0);player_party_row.add_child(slot)
			var pick:=Button.new();pick.custom_minimum_size=Vector2(42,36);pick.focus_mode=Control.FOCUS_NONE;pick.expand_icon=true
			slot.add_child(pick)
			for state in ["normal","hover","pressed","disabled","focus"]:
				var skin:=PlayerUI.compact_skin(Color("d2f5ff") if state=="hover" else Color("a7d6ef") if state=="pressed" else Color.WHITE,4)
				for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:skin.set_content_margin(side,4)
				pick.add_theme_stylebox_override(state,skin)
			if i>=ids.size():
				pick.icon=PlayerUI.texture("ball_icon");pick.modulate.a=0.40;pick.disabled=true
				var empty:=Label.new();empty.text="—";empty.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;empty.modulate.a=0.45;slot.add_child(empty);continue
			var uid:String=ids[i];var a:Dictionary=ecology.animals[uid]
			pick.set_meta("party_uid",uid)
			pick.icon=null if a.is_egg else PlayerUI.party_icon(a.species_id)
			if a.is_egg:pick.text="蛋";pick.disabled=true
			if pick.icon==null and not a.is_egg:pick.text=ecology.Profiles.name_of(a.species_id)
			pick.tooltip_text=("孵化剩余 %d 分钟"%maxi(0,ecology.Reproduction.incubation(a)-int(a.stage_age))) if a.is_egg else ("%s Lv.%d | HP %d/%d"%[ecology.Profiles.name_of(a.species_id),a.level,a.hp,ecology.Vitals.maximum(a)])
			pick.modulate=Color("b9e6ff") if uid==selected else Color.WHITE
			pick.pressed.connect(func():player_party_select(uid))
			pick.gui_input.connect(func(e:InputEvent):
				if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_RIGHT and trainer_input_ready():
					player_party_select(uid);ecology_view.formal_inspect_open=true;ecology_view.update_hud();pick.accept_event())
			var toggle:=Button.new();toggle.text="放出" if Training.contained(a) else "收回";toggle.focus_mode=Control.FOCUS_NONE;toggle.custom_minimum_size=Vector2(42,23)
			toggle.add_theme_font_size_override("font_size",12);slot.add_child(toggle)
			if a.is_egg:toggle.text="孵化中";toggle.disabled=true
			toggle.pressed.connect(func():player_party_toggle(uid))
		var ball:=Button.new();ball.icon=PlayerUI.item_icon(player_ball_choice);ball.text="×%d"%count;ball.focus_mode=Control.FOCUS_NONE;ball.tooltip_text=player_ball_choice+" · Q"
		ball.pressed.connect(func():player_ball_picker());player_party_row.add_child(ball)
		player_party_panel.reset_size()
	for slot in player_party_row.get_children():
		if slot is VBoxContainer and slot.get_child_count()>0:
			var pick:Button=slot.get_child(0)
			var uid:String=pick.get_meta("party_uid","")
			if ecology.animals.has(uid):
				var a:Dictionary=ecology.animals[uid]
				pick.tooltip_text=("孵化剩余 %d 分钟"%maxi(0,ecology.Reproduction.incubation(a)-int(a.stage_age))) if a.is_egg else ("%s Lv.%d | HP %d/%d\n%s\n右键查看成长与经历"%[ecology.Profiles.name_of(a.species_id),a.level,a.hp,ecology.Vitals.maximum(a),Training.Partner.summary(a,Training.PLAYER)])
	player_party_panel.position=Vector2(maxf(8,(get_viewport().get_visible_rect().size.x-player_party_panel.size.x)*0.5),maxf(8,get_viewport().get_visible_rect().size.y-player_party_panel.size.y-10))
func player_ball_picker()->void:
	if ecology==null or not is_ecology_map(map_id) or dialog_open:return
	if not is_instance_valid(player_ball_menu):
		player_ball_menu=PopupMenu.new();player_ball_menu.theme=player_ui_theme;add_child(player_ball_menu)
		player_ball_menu.id_pressed.connect(func(i:int):
			player_ball_choice=str(player_ball_menu.get_item_metadata(i));player_party_key="";player_feedback("已选择："+str(ecology.individual.catalog.get_record("items",player_ball_choice).get("real_name",player_ball_choice)))
		)
	player_ball_menu.clear()
	var bag=Training.bag(ecology,Training.PLAYER)
	var names:Array=bag.counts.keys() if bag!=null else ["POKEBALL"]
	for id in names:
		if id not in Training.Capture.BALLS:continue
		var count:int=bag.quantity(id) if bag!=null else Training.STARTER_BALLS
		if count<=0:continue
		var row:Dictionary=ecology.individual.catalog.get_record("items",id)
		var i:=player_ball_menu.item_count
		player_ball_menu.add_icon_item(PlayerUI.item_icon(id),("%s  ×%d"%[row.get("real_name",id),count]),i)
		player_ball_menu.set_item_metadata(i,id)
	if player_ball_menu.item_count==0:player_feedback("背包里没有可用精灵球");return
	player_ball_menu.reset_size()
	var pos:=Vector2i(player_party_panel.position-Vector2(0,player_ball_menu.get_contents_minimum_size().y+12))
	player_ball_menu.popup(Rect2i(pos+get_window().position if not get_window().gui_embed_subwindows else pos,Vector2i.ZERO))
func player_gesture(uid:String,kind:String)->void:
	if native_avatar.active() and kind=="throw" and ecology.animals.has(uid) and is_instance_valid(ecology_view):
		var a:Dictionary=native_avatar.body(self)
		var d:Vector2=ecology.Motor.point(ecology.animals[uid])-ecology.Motor.point(a)
		if d.length()>0.1:a.direction=6 if absf(d.x)>absf(d.y) and d.x>0 else 4 if absf(d.x)>absf(d.y) else 2 if d.y>0 else 8
		var n:Node2D=ecology_view.actors.get(a.uid)
		if is_instance_valid(n) and ecology_view.actor_node_visible(a.uid):
			ecology_view.animator.cue_attack(n,"throw",ecology_view.actor_foot(ecology.animals[uid]),"POKEBALL","")
		return
	if not is_instance_valid(sprite) or busy:return
	if ecology.animals.has(uid) and ecology.visible_body(ecology.animals[uid]):
		var d:Vector2i=ecology.pos(ecology.animals[uid].cell)-cell
		if d!=Vector2i.ZERO:direction=6 if absi(d.x)>absi(d.y) and d.x>0 else 4 if absi(d.x)>absi(d.y) else 2 if d.y>0 else 8
	if player_pose_tween!=null and player_pose_tween.is_valid():player_pose_tween.kill();sprite.position=player_pose_base;sprite.rotation=0.0
	player_pose_base=sprite.position;_update_sprite(1)
	var side:float=-1.0 if direction==4 else 1.0 if direction==6 else 0.0
	player_pose_tween=create_tween()
	player_pose_tween.tween_property(sprite,"position",player_pose_base+Vector2(side*2,-3),0.09)
	player_pose_tween.parallel().tween_property(sprite,"rotation",side*0.08,0.09)
	player_pose_tween.tween_callback(func():_update_sprite(3))
	player_pose_tween.tween_property(sprite,"position",player_pose_base,0.17)
	player_pose_tween.parallel().tween_property(sprite,"rotation",0.0,0.17)
	player_pose_tween.tween_callback(func():
		if not busy:_update_sprite(0)
	)

func show_hud_more()->void:
	if not is_instance_valid(hud_more):
		hud_more=PopupMenu.new();hud_more.theme=player_ui_theme;add_child(hud_more)
		hud_more.id_pressed.connect(func(i:int):
			match i:
				0:open_equipment()
				1:player_rest_toggle("rest")
				2:player_rest_toggle("sleep")
				3:player_auto_toggle()
				4:open_human_editor()
				5:player_research_open()
				6:player_energy_open()
				7:close_player_panels("atlas");toggle_region_atlas()
		)
	hud_more.clear()
	hud_more.add_item("休息",1);hud_more.add_item("睡觉",2)
	hud_more.add_item("停止托管" if auto_player.enabled else "开启托管",3)
	if is_ecology_map(map_id):
		hud_more.add_item("装备",0);hud_more.add_item("自身招式研发",4)
		var chosen:String=ecology_view.selected if is_instance_valid(ecology_view) else ""
		if ecology.animals.has(chosen) or trainer_battle_member()!="":
			hud_more.add_item("宝可梦研发",5);hud_more.add_item("能量",6)
		hud_more.add_item("地区地图",7)
	hud_more.reset_size()
	var pos:=Vector2i(hud_more_button.get_global_rect().position+Vector2(0,hud_more_button.size.y))
	hud_more.popup(Rect2i(pos+get_window().position if not get_window().gui_embed_subwindows else pos,Vector2i.ZERO))
func make_player_hud()->void:
	player_ui_theme=PlayerUI.compact_theme()
	player_hud=CanvasLayer.new();player_hud.name="PlayerHUD";player_hud.layer=19;add_child(player_hud)
	orbit_hint=Label.new();orbit_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE;orbit_hint.add_theme_font_size_override("font_size",13);orbit_hint.add_theme_constant_override("outline_size",4);player_hud.add_child(orbit_hint)
	player_hud_panel=PanelContainer.new();player_hud_panel.theme=player_ui_theme;player_hud_panel.position=Vector2(10,10);player_hud_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	player_hud.add_child(player_hud_panel)
	player_hud_clock=Label.new();player_hud_clock.mouse_filter=Control.MOUSE_FILTER_IGNORE;player_hud_clock.add_theme_font_size_override("font_size",14);player_hud_panel.add_child(player_hud_clock)
	player_hud_notice_panel=PanelContainer.new();player_hud_notice_panel.theme=player_ui_theme;player_hud_notice_panel.position=Vector2(10,54);player_hud_notice_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	player_hud.add_child(player_hud_notice_panel)
	player_hud_notice=Label.new();player_hud_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE;player_hud_notice.add_theme_font_size_override("font_size",13);player_hud_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;player_hud_notice.max_lines_visible=3;player_hud_notice.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	player_hud_notice.custom_minimum_size.x=248;player_hud_notice_panel.add_child(player_hud_notice);player_hud_notice_panel.hide()
	player_party_panel=PanelContainer.new();player_party_panel.theme=player_ui_theme;player_hud.add_child(player_party_panel)
	var party_skin:=PlayerUI.compact_skin()
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:party_skin.set_content_margin(side,6)
	player_party_panel.add_theme_stylebox_override("panel",party_skin)
	player_party_row=HBoxContainer.new();player_party_row.add_theme_constant_override("separation",4);player_party_panel.add_child(player_party_row)
	player_speed_button=OptionButton.new();player_speed_button.theme=player_ui_theme;player_speed_button.focus_mode=Control.FOCUS_NONE;player_speed_button.position=Vector2(10,54);player_hud.add_child(player_speed_button)
	for n in [1,3,5,10]:player_speed_button.add_item("×%d"%n,n)
	player_speed_button.item_selected.connect(func(i:int):set_ecology_speed(float(player_speed_button.get_item_id(i))))
	player_hud_notice_panel.position=Vector2(10,94)
	survival_panel=PanelContainer.new();survival_panel.theme=player_ui_theme;survival_panel.position=Vector2(10,54);player_hud.add_child(survival_panel)
	var survival_box:=VBoxContainer.new();survival_box.add_theme_constant_override("separation",3);survival_panel.add_child(survival_box)
	var overview:=HBoxContainer.new();survival_box.add_child(overview)
	survival_label=Label.new();survival_label.text="生命 100 · 体力 100";overview.add_child(survival_label)
	hud_details_button=Button.new();hud_details_button.text="▾";hud_details_button.focus_mode=Control.FOCUS_NONE;hud_details_button.tooltip_text="展开状态";overview.add_child(hud_details_button)
	hud_details_button.pressed.connect(func():hud_details=not hud_details;refresh_player_hud(1.0))
	for row in [["hp","生命",0.98],["energy","体力",0.45],["hunger","饱食",0.10],["thirst","水分",0.59],["sleep_pressure","清醒",0.78]]:
		var h:=HBoxContainer.new();h.add_theme_constant_override("separation",5);survival_box.add_child(h)
		var title:=Label.new();title.text=row[1];title.custom_minimum_size.x=36;h.add_child(title)
		var bar:=TextureProgressBar.new();bar.max_value=100;bar.value=100;bar.texture_progress=PlayerUI.status_texture(float(row[2]));bar.nine_patch_stretch=true;bar.custom_minimum_size=Vector2(96,9);bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		bar.texture_under=PlayerUI.status_texture(-1.0);h.add_child(bar)
		var n:=Label.new();n.text="100";n.custom_minimum_size.x=27;n.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;h.add_child(n)
		survival_bars[row[0]]={"bar":bar,"number":n,"row":h};h.hide()
	var actions:=HBoxContainer.new();survival_box.add_child(actions);hud_extra_rows.append(actions);actions.hide()
	for row in [["休息","rest"],["睡觉","sleep"]]:
		var b:=Button.new();b.text=row[0];b.focus_mode=Control.FOCUS_NONE;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;actions.add_child(b);var mode:String=row[1];b.pressed.connect(func():player_rest_toggle(mode))
	var skill_row:=HBoxContainer.new();survival_box.add_child(skill_row);hud_extra_rows.append(skill_row);skill_row.hide()
	human_skill_button=Button.new();human_skill_button.text="自身研发";human_skill_button.focus_mode=Control.FOCUS_NONE;human_skill_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;skill_row.add_child(human_skill_button);human_skill_button.pressed.connect(open_human_editor)
	human_power_button=Button.new();human_power_button.text="能力研习";human_power_button.focus_mode=Control.FOCUS_NONE;human_power_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;skill_row.add_child(human_power_button);human_power_button.pressed.connect(open_human_powers)
	var craft_row:=HBoxContainer.new();survival_box.add_child(craft_row);craft_row.hide()
	craft_button=Button.new();craft_button.text="制作";craft_button.icon=PlayerUI.item_icon("ECO_STONE_HAMMER");craft_button.add_theme_constant_override("icon_max_width",18);craft_button.focus_mode=Control.FOCUS_NONE;craft_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;craft_row.add_child(craft_button);craft_button.pressed.connect(open_craft)
	gear_button=Button.new();gear_button.text="装备";gear_button.focus_mode=Control.FOCUS_NONE;gear_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;craft_row.add_child(gear_button);gear_button.pressed.connect(open_equipment)
	build_button=Button.new();build_button.text="建造";build_button.focus_mode=Control.FOCUS_NONE;survival_box.add_child(build_button);build_button.pressed.connect(open_build)
	auto_button=Button.new();auto_button.text="托管：关";auto_button.focus_mode=Control.FOCUS_NONE;survival_box.add_child(auto_button);auto_button.pressed.connect(player_auto_toggle);hud_extra_rows.append(auto_button);auto_button.hide()
	auto_label=Label.new();auto_label.text="手动";auto_label.add_theme_font_size_override("font_size",12);auto_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;auto_label.custom_minimum_size.x=174;auto_label.hide();survival_box.add_child(auto_label)
	player_tools=PanelContainer.new();player_tools.theme=player_ui_theme;player_hud.add_child(player_tools)
	var tools_row:=HBoxContainer.new();player_tools.add_child(tools_row)
	player_research_button=Button.new();player_research_button.text="研发";player_research_button.icon=PlayerUI.item_icon("BLANKTM");player_research_button.focus_mode=Control.FOCUS_NONE;tools_row.add_child(player_research_button);player_research_button.pressed.connect(func():player_research_open())
	var bag_button:=Button.new();bag_button.text="背包";bag_button.icon=PlayerUI.texture("ball_icon");bag_button.focus_mode=Control.FOCUS_NONE;tools_row.add_child(bag_button);bag_button.pressed.connect(player_bag_toggle)
	player_energy_button=Button.new();player_energy_button.text="能量";player_energy_button.icon=PlayerUI.texture("star");player_energy_button.focus_mode=Control.FOCUS_NONE;tools_row.add_child(player_energy_button);player_energy_button.pressed.connect(func():player_energy_open())
	player_research_button.hide();player_energy_button.hide()
	craft_button.reparent(tools_row);build_button.reparent(tools_row)
	hud_more_button=Button.new();hud_more_button.text="更多";hud_more_button.focus_mode=Control.FOCUS_NONE;tools_row.add_child(hud_more_button);hud_more_button.pressed.connect(show_hud_more)
	for b in [bag_button,craft_button,build_button,hud_more_button]:b.custom_minimum_size=Vector2(58,27);b.add_theme_constant_override("icon_max_width",18)
	orbit_hint.hide()
func player_energy_open()->void:
	if ecology==null:return
	var chosen:String=ecology_view.selected if is_instance_valid(ecology_view) else trainer_cave_selected if is_instance_valid(cave_view) else ""
	var uid:String=chosen if ecology.animals.has(chosen) else trainer_battle_member()
	if not ecology.animals.has(uid):player_feedback("请先选择宝可梦");return
	close_player_panels("energy")
	if is_instance_valid(ecology_view) and is_instance_valid(ecology_view.skill_editor) and ecology_view.skill_editor.visible:ecology_view.skill_editor.hide()
	if not is_instance_valid(player_energy_view):player_energy_view=EnergyView.new();add_child(player_energy_view)
	player_energy_view.open_for(ecology,ecology.animals[uid])
	player_feedback("正在查看 "+ecology.Profiles.name_of(ecology.animals[uid].species_id)+" 的能量")
func player_research_open(uid:String="")->void:
	# Opening a draft is read-only. A partially processed biological tick
	# must not make the HUD unusable at high speed.
	if ecology==null or not is_instance_valid(ecology_view) or not is_ecology_map(map_id):
		player_feedback("当前地图没有地面研发界面");return
	if not region_pending.is_empty() or dialog_open:
		player_feedback("请先结束换区或剧情对话");return
	if uid=="":uid=ecology_view.selected if ecology.animals.has(ecology_view.selected) else trainer_battle_member()
	if not ecology.animals.has(uid):player_feedback("请先点击附近宝可梦");return
	close_player_panels("research")
	if is_instance_valid(player_energy_view):player_energy_view.hide()
	ecology_view.selected=uid;player_nav_cancel();ecology_view.request_research_editor(cell)
	var ed=ecology_view.skill_editor
	if not is_instance_valid(ed) or not ed.visible:
		player_feedback(ecology_view.interaction_notice);return
	if not ed.equip_requested.is_connected(player_research_equip):ed.equip_requested.connect(player_research_equip)
	player_feedback("已打开研发草稿；提交时核对个体状态")
func player_research_equip()->void:
	if not is_instance_valid(ecology_view):return
	var ed=ecology_view.skill_editor
	if not is_instance_valid(ed) or ed.world!=ecology:return
	ecology_view.queue_research_action("equip",{})
func refresh_player_hud(delta:float)->void:
	if not is_instance_valid(player_hud) or ecology==null:return
	player_hud_elapsed+=delta;player_hud_timeout=maxf(0.0,player_hud_timeout-delta)
	if player_hud_elapsed<0.12:return
	player_hud_elapsed=0.0
	player_hud.visible=player_hud_enabled
	if is_instance_valid(orbit_hint):
		orbit_hint.visible=orbit_mouse and not primary_panel_open()
		orbit_hint.text="松开中键结束旋转"
		orbit_hint.position=Vector2(maxf(4.0,get_viewport().get_visible_rect().size.x-245.0),get_viewport().get_visible_rect().size.y-25.0)
	if is_instance_valid(survival_panel):
		survival_panel.visible=is_ecology_map(map_id) or is_cave_map(map_id)
		survival_label.text="生命 %d · 体力 %d"%[roundi(player_survival.hp),roundi(player_survival.energy)]
		if player_survival.hp<=0:survival_label.text="虚弱"
		elif not craft_job.is_empty():survival_label.text+=" · 制作中"
		elif player_survival.activity!="awake":survival_label.text+=" · "+{"rest":"休息","sleep":"睡眠"}.get(player_survival.activity,"")
		hud_details_button.text="▴" if hud_details else "▾"
		for row in hud_extra_rows:row.hide()
		if is_instance_valid(auto_button):
			auto_button.text="托管：开" if auto_player.enabled else "托管：关"
			auto_label.visible=auto_player.enabled and hud_details and not primary_panel_open()
			auto_label.text=auto_player.status
		if is_instance_valid(gear_button):
			var hand:=Equipment.equipped(ecology,player_equipment,"hand")
			gear_button.tooltip_text="当前主手： "+(str(hand.name)+" %d/%d"%[hand.remaining,hand.durability] if not hand.is_empty() else "空手")
		for k in survival_bars:
			var v:float=float(player_survival[k])
			if k in ["hunger","thirst","sleep_pressure"]:v=100.0-v
			survival_bars[k].bar.value=v;survival_bars[k].number.text=str(roundi(v))
			survival_bars[k].row.visible=hud_details or (k in ["hunger","thirst","sleep_pressure"] and v<=35.0)
		survival_panel.reset_size()
		player_hud_notice_panel.position.y=survival_panel.position.y+survival_panel.size.y+6
	player_hud_clock.text="第%d日 %02d:%02d · ×%.1f"%[ecology.minute/1440+1,ecology.minute%1440/60,ecology.minute%60,live_actual_speed]
	var climate:Dictionary=Climate.daily(ecology)
	player_hud_clock.text+="  |  %s %s %.0f°C"%[{"spring":"春","summer":"夏","autumn":"秋","winter":"冬"}[climate.season],{"clear":"晴","cloud":"阴","rain":"雨","storm":"雷雨","snow":"雪","blizzard":"暴雪"}[climate.weather],Climate.air_temperature(ecology)]
	if is_ecology_map(map_id) and Buildings.indoor(ecology,cell):
		player_hud_clock.text+=" · 室内 %.0f°C"%Buildings.local_temperature(ecology,cell,Climate.air_temperature(ecology))

	var waiting:int=trainer_input_queue.size()+(0 if player_intent.is_empty() else 1)
	if is_ecology_map(map_id) and native_avatar.active():
		player_hud_clock.text+="  |  F 野外"
		if not fieldwork.focus.is_empty() and fieldwork.owner==ecology.get_instance_id():player_hud_clock.text+=" · "+fieldwork.bearing(fieldwork.focus.p-cell)
	if waiting>0:player_hud_clock.text+="  · 待办 %d"%waiting
	player_speed_button.tooltip_text="目标 ×%d / 实际 ×%.2f / 待模拟 %.2f 秒"%[int(ecology_time_multiplier),live_actual_speed,maxf(0.0,ecology.rt_fraction)]
	if ecology.work_limits_enabled():
		var n:Vector2i=ecology.work_motion_counts()
		player_speed_button.tooltip_text+="\n移动 %d/%d · 空间 %d/%d · 战斗 %d/%d · 复杂载体 %d/%d\n危急移动优先，已开始的动作继续结算。"%[n.x,ecology.WORK_MOTION_LIMIT,n.y,ecology.WORK_SPACE_LIMIT,ecology.work_combat_count(),ecology.WORK_COMBAT_LIMIT,ecology.work_carrier_count(),ecology.WORK_CARRIER_LIMIT]

	player_speed_button.select(player_speed_button.get_item_index(int(ecology_time_multiplier)))
	player_hud_panel.reset_size()
	player_speed_button.position=Vector2(player_hud_panel.position.x+player_hud_panel.size.x+6,10)
	player_tools.reset_size()
	player_tools.position=Vector2(maxf(8,get_viewport().get_visible_rect().size.x-player_tools.size.x-10),10)
	craft_button.visible=is_ecology_map(map_id) and build_mode==""
	build_button.visible=is_ecology_map(map_id)
	player_research_button.disabled=not is_instance_valid(ecology_view)
	player_energy_button.disabled=not is_instance_valid(ecology_view) and not is_instance_valid(cave_view)
	player_party_panel.visible=is_ecology_map(map_id) and not primary_panel_open() and build_mode==""
	if player_hud_enabled and player_party_panel.visible:player_party_refresh()
	var notice:=""
	if is_instance_valid(ecology_view):
		if ecology.minute<=ecology_view.notice_until or player_hud_timeout>0.0:notice=ecology_view.interaction_notice
		if ecology_view.save_blocked:notice="存档异常，原文件已保护"
	elif is_instance_valid(cave_view):notice=message_label.text
	if notice!=player_hud_last:
		player_hud_last=notice;player_hud_timeout=4.0
		player_hud_notice.text=notice
		player_hud_notice_panel.reset_size()
	player_hud_notice_panel.visible=notice!="" and (player_hud_timeout>0.0 or dialog_open or autosave_suspended)
func incident_destination(at:Vector2i)->bool:
	player_auto_manual();player_nav_cancel()
	player_nav_goal=player_nav_choose(at)
	player_nav_world=ecology.get_instance_id();player_nav_map=map_id
	if player_nav_goal.x<0:
		player_feedback("旧址无法到达");return false
	if is_instance_valid(player_click_fx):player_click_fx.queue_free()
	player_click_fx=PlayerUI.pulse(actor_layer,OrbitProjection.project_cell(ecology,at,Vector2(TILE*0.5,TILE*0.7)),true)
	player_feedback("前往历史现场，抵达后按 F 实地调查（非实时追踪）")
	return true

# Historical report is read from a real dormant checkpoint, never a
# fabricated quest or a remote live actor. Native movement pays the trip.
func investigate_remote_incident(r:Dictionary,target:String)->bool:
	if busy or ecology.biology_pending() or not native_avatar.active() or not player_nav_full_region() or not Buildings.near(ecology,r,cell) or Buildings.radio_incidents(ecology,r).is_empty() or not region_dormant.has(target):return false
	var delta:=RegionAtlas.point(target)-RegionAtlas.point(region_active)
	if absi(delta.x)+absi(delta.y)!=1:return false
	var state:Variant=RegionSession.decode(region_dormant[target])
	if not state is Dictionary:return false
	var report:=Buildings.radio_incidents_from_snapshot(state,RegionSession.Atlas.dimensions(target))
	if report.get("rows",[]).is_empty():player_feedback("邻区暂无已核实奇遇");return false
	var row:Dictionary=report.rows[0]
	var a:Dictionary=native_avatar.body(self)
	var heading:int=-1
	for d in STEPS:
		if STEPS[d]==delta:heading=d;break
	if heading<0:return false
	player_auto_manual();player_nav_cancel()
	var along:int=cell.y if delta.x!=0 else cell.x
	var limit:int=ecology.map_height if delta.x!=0 else ecology.map_width
	for offset in [0,1,-1,2,-2,4,-4,8,-8,16,-16,32,-32]:
		var v:int=along+offset
		if v<0 or v>=limit:continue
		var p:Vector2i=ecology.RegionalMigration.edge_cell(ecology,a,delta,v)
		if not player_nav_candidate(p):continue
		var route:=player_nav_route(p)
		if p!=cell and route.is_empty():continue
		player_nav_goal=p;player_nav_path=route
		player_nav_world=ecology.get_instance_id();player_nav_map=map_id
		player_regional_incident={"region":target,"cell":row.cell.duplicate(),"kind":row.kind,"minute":row.minute,"direction":heading}
		player_feedback("步行前往邻区 "+target+" 的历史现场")
		return true
	player_feedback("邻区边界暂不可达");return false

var player_decor_pending:Dictionary={}
func player_nest_source_at(p:Vector2i,nest_id:String)->Dictionary:
	# Resolve physical nest ownership from the existing sparse tree index.
	# resource_at() can return a different item sharing that tree cell.
	for id in ecology.indexed_resource_ids("tree",p,0):
		var tree:Dictionary=ecology.resources.get(id,{})
		if tree.get("kind","")!="tree" or ecology.pos(tree.cell)!=p:continue
		for n in ecology.Nests.entries(tree):
			if str(n.get("id",""))==nest_id:return {"tree":tree,"nest":n}
	return {}
func player_decor_live(q:Dictionary)->bool:
	if q.is_empty() or ecology==null or not is_ecology_map(map_id) or ecology.get_instance_id()!=int(q.get("world",-1)) or map_id!=int(q.get("map",-1)):return false
	var p:Vector2i=q.get("point",Vector2i(-1,-1))
	if not ecology.inside(p):return false
	if q.get("kind","")=="portal":
		var portal:Dictionary=player_surface_portal_at(p)
		return not portal.is_empty() and str(portal.get("cave",""))+":"+str(portal.get("index",-1))==str(q.get("id",""))
	if q.get("kind","")=="nest":
		return not player_nest_source_at(p,str(q.get("id",""))).is_empty()
	return false
func player_decor_inspect(q:Dictionary)->bool:
	if not player_decor_live(q):return false
	var p:Vector2i=q.point
	if q.kind=="portal":
		ecology_view.inspect_at(p)
		player_feedback(ecology_view.interaction_notice)
		return true
	var found:Dictionary=player_nest_source_at(p,str(q.id))
	if found.is_empty():return false
	var n:Dictionary=found.nest
	player_feedback("巢穴 · 材料%d · %s"%[int(n.get("materials",0)),"有蛋" if str(n.get("egg",""))!="" else "暂时无蛋"])
	return true
func player_nav_cancel()->void:
	player_regional_incident.clear()
	player_decor_pending.clear()
	fieldwork.focus={}
	player_intent.clear();player_nav_path.clear();player_nav_goal=Vector2i(-1,-1);player_nav_failures=0;player_nav_retry=0.0
func player_nav_mask()->Dictionary:
	var blocked:Dictionary={}
	if not is_ecology_map(map_id):return blocked
	for a in ecology.animals.values():
		if not ecology.visible_body(a) or a.attached!="" or ecology.Motor.point3(ecology,a).z>24:continue
		var c:Vector2i=ecology.pos(a.cell)
		if c!=cell:blocked[ecology.key(c)]=true
	return blocked
func player_nav_full_region()->bool:
	return native_avatar.active() and is_ecology_map(map_id) and is_instance_valid(ecology_view) and ecology_view.full_region_render()
func player_nav_in_bounds(p:Vector2i)->bool:
	return ecology.inside(p) if player_nav_full_region() else in_bounds(p,current)
func player_nav_candidate(p:Vector2i)->bool:
	if not player_nav_in_bounds(p):return false
	var record:Dictionary=get_map_data(ecology.region_id(p) if player_nav_full_region() else map_id)
	if not standable(record,p) and not (is_ecology_map(map_id) and native_avatar.active() and ecology.Entities.surface_swimming(ecology,native_avatar.body(self),p)):return false
	return p==cell or not occupied(record,p) and (not is_ecology_map(map_id) or ecology.SpatialMotion.player_clear(ecology,p,p))
func player_nav_route(goal:Vector2i)->Array[Vector2i]:
	if goal==cell:return []
	if is_ecology_map(map_id):
		var blocked:=player_nav_mask()
		var route:Array[Vector2i]=[]
		if native_avatar.active():
			var a:Dictionary=native_avatar.body(self)
			var area:=Rect2i(0,0,ecology.map_width,ecology.map_height) if player_nav_full_region() else ecology_region_rect(map_id)
			route=ecology.RegionalMigration.Reach.actor_route(ecology,a,goal,blocked,area)
		else:route=ecology.route(cell,goal,false,blocked)
		if route.any(func(p):return not player_nav_in_bounds(p)):return []
		return route
	if is_cave_map(map_id):
		var grid:=AStarGrid2D.new();grid.region=Rect2i(0,0,int(current.width),int(current.height));grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
		var cave:Dictionary=ecology.caves[Caves.map_cave(map_id)]
		var record:=get_map_data(map_id)
		for y in range(int(current.height)):
			for x in range(int(current.width)):
				var p:=Vector2i(x,y)
				if p!=cell and (not Caves.fits(cave,p,32.0) or occupied(record,p)):grid.set_point_solid(p)
		if grid.is_point_solid(goal):return []
		var route:=grid.get_id_path(cell,goal)
		if not route.is_empty():route.pop_front()
		return route
	return []
func player_nav_choose(request:Vector2i)->Vector2i:
	if not player_nav_in_bounds(request):return Vector2i(-1,-1)
	for radius in range(3):
		var candidates:Array[Vector2i]=[]
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var p:=request+Vector2i(x,y)
				if not player_nav_candidate(p):continue
				candidates.append(p)
		candidates.sort_custom(func(a,b):return a.distance_squared_to(cell)<b.distance_squared_to(cell))
		for p in candidates:
			var route:=player_nav_route(p)
			if p==cell or not route.is_empty():
				player_nav_path=route;return p
	return Vector2i(-1,-1)
func player_click_move(screen:Vector2)->bool:
	if not input_enabled or dialog_open or autosave_suspended or ecology==null or not is_instance_valid(actor_layer) or not region_pending.is_empty() or (is_instance_valid(region_panel) and region_panel.visible):return false
	if not is_ecology_map(map_id) and not is_cave_map(map_id):return false
	player_auto_manual()
	var local:=actor_layer.get_global_transform_with_canvas().affine_inverse()*screen
	var request:Vector2i=orbit_pick(local)
	player_nav_cancel()
	if native_avatar.active() and is_ecology_map(map_id) and Input.is_key_pressed(KEY_SHIFT) and ecology.distance(cell,request)==1 and not ecology.Entities.Heightfield.edge_allowed(ecology,cell,request):
		if not native_avatar.step_input(self,request-cell,true):player_feedback("无法攀越：地形、体力或碰撞阻碍")
		return true
	if native_avatar.active() and Buildings.deck_supported(ecology,native_avatar.body(self)):
		if ecology.distance(cell,request)==1:native_avatar.step_input(self,request-cell)
		else:player_feedback("高架层请点击相邻平台或使用方向键")
		return true
	player_nav_goal=player_nav_choose(request)
	player_nav_world=ecology.get_instance_id();player_nav_map=map_id
	if is_instance_valid(player_click_fx):player_click_fx.queue_free()
	var marker_anchor:=Vector2(TILE*0.5,TILE*0.7)
	player_click_fx=PlayerUI.pulse(actor_layer,OrbitProjection.project_cell(ecology,request,marker_anchor) if is_ecology_map(map_id) else OrbitProjection.cave_project(ecology,Vector2(request)*TILE+marker_anchor,marker_anchor),player_nav_goal.x>=0)
	if player_nav_goal.x<0:region_notice("目标不可达，请选择附近可行走位置")
	return true
func player_nav_step(delta:float)->void:
	if player_nav_goal.x<0:return
	if ecology==null or ecology.get_instance_id()!=player_nav_world or map_id!=player_nav_map:
		player_nav_cancel();return
	if not input_enabled or busy or dialog_open or autosave_suspended or not region_pending.is_empty():return
	# A partially settled biology transaction cannot admit a native step.
	# Waiting for publication is not a physical path failure.
	if ecology.biology_pending():return
	if cell==player_nav_goal:
		if not player_decor_pending.is_empty():
			var decor:Dictionary=player_decor_pending.duplicate()
			player_nav_cancel()
			if not player_decor_live(decor):
				player_feedback("已抵达，但原洞口或巢穴状态已经改变");return
			if decor.kind=="nest":
				player_decor_inspect(decor);return
			if cell==decor.point and mountain_portal():return
			player_feedback("已抵达洞口，但当前无法实际进入，请检查位置、战斗和入口状态")
			return
		if not player_regional_incident.is_empty():
			if not begin_region_travel(int(player_regional_incident.direction)):
				player_nav_cancel();region_notice("越界受阻，已停止调查路线")
			return
		player_nav_goal=Vector2i(-1,-1);player_nav_path.clear();return
	player_nav_retry=maxf(0.0,player_nav_retry-delta)
	if player_nav_retry>0:return
	if player_nav_path.is_empty():
		player_nav_path=player_nav_route(player_nav_goal)
	if not player_nav_path.is_empty():
		var diff:Vector2i=player_nav_path[0]-cell
		for d in STEPS:
			if STEPS[d]==diff and request_step(d):
				player_nav_path.pop_front();player_nav_failures=0;return
	player_nav_path.clear();player_nav_failures+=1;player_nav_retry=0.25
	if player_nav_failures>=12:
		player_nav_cancel();region_notice("前方持续受阻，请重新选择目的地")
func player_manual_direction()->Vector2:
	if not input_enabled:return Vector2.ZERO
	var down:=Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S)
	var up:=Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W)
	var left:=Input.is_action_pressed("ui_left") or Input.is_physical_key_pressed(KEY_A)
	var right:=Input.is_action_pressed("ui_right") or Input.is_physical_key_pressed(KEY_D)
	return Vector2(int(right)-int(left),int(down)-int(up))
func player_motion_due()->bool:
	return input_enabled and not busy and not dialog_open and not autosave_suspended and not primary_panel_open() and region_pending.is_empty() and (player_nav_goal.x>=0 or not player_intent.is_empty() or player_manual_direction()!=Vector2.ZERO)
func _physics_process(delta:float)->void:
	if simulation_owner.active():simulation_physics_elapsed+=delta;return
	if player_bag_open():return
	# Right-click is the default. Manual movement is retained as an optional
	# override and cancels the current destination, rather than fighting it.
	var heading:=player_manual_direction()
	if heading!=Vector2.ZERO:
		player_auto_manual();player_nav_cancel()
		if not input_enabled or busy or dialog_open or ecology==null or ecology.biology_pending():return
		orbit_walk(heading)
	else:
		player_intent_tick(delta);player_nav_step(delta)
func player_interact()->void:
	player_nav_cancel()
	if busy:return
	if dialog_open:interact();return
	if native_avatar.active() and native_avatar.mine_wall(self):return
	if is_instance_valid(ecology_view):
		if ecology_view.formal_inspect_open:
			ecology_view.formal_inspect_open=false;ecology_view.inspector.hide();return
		if mountain_portal():return
		var uid:String=ecology_view.selected
		if ecology.animals.has(uid) and ecology.visible_body(ecology.animals[uid]) and ecology.distance(cell,ecology.pos(ecology.animals[uid].cell))<=4:
			ecology_view.formal_inspect_open=true;ecology_view.update_hud();return
		ecology_view.formal_inspect_open=true
		ecology_view.inspect_at(cell)
		if not ecology_view.inspector.visible and ecology_view.detail.text!="":
			ecology_view.interaction_notice=ecology_view.detail.text;ecology_view.notice_until=ecology.minute+10
		return
	interact()
func player_custody_tick()->void:
	if ecology==null or not is_instance_valid(actor_layer) or not is_instance_valid(ecology_view):
		player_custody_visuals.clear();return
	var ids:=Training.team(ecology,Training.PLAYER)
	for uid in ids:
		var a:Dictionary=ecology.animals[uid]
		var contained:bool=Training.contained(a)
		var point:Vector3=ecology.Motor.point3(ecology,a)
		var at:Vector2=ecology.Entities.Heightfield.project(ecology,point,Vector2(16,18))
		var body_snapshot:Dictionary={}
		var node:Node2D=ecology_view.actors.get(uid)
		if is_instance_valid(node) and not contained:
			var s:Sprite2D=node.get_node("Sprite")
			if s.texture!=null:
				at=actor_layer.to_local(node.to_global(ecology_view.animator.body.anchor(s,a,"hit")))
				body_snapshot=PlayerUI.body_snapshot(actor_layer,s)
		var old:Dictionary=player_custody_visuals.get(uid,{})
		if not old.is_empty() and old.contained!=contained:
			var spot:Vector2=old.point if contained else at
			PlayerUI.custody(actor_layer,spot,player.position-Vector2(0,16),contained,BallFlight.load_ball(a.ball,false),BallFlight.load_ball(a.ball,true),old.get("body",{}))
			if not contained and is_instance_valid(node):
				node.set_meta("custody_reveal",Time.get_ticks_msec())
				node.get_node("Sprite").modulate.a=0.0
		player_custody_visuals[uid]={"contained":contained,"point":at,"body":body_snapshot}
	for uid in player_custody_visuals.keys():
		if uid not in ids:player_custody_visuals.erase(uid)

var trainer_cursor:=-1
var trainer_input_queue:Array=[]
var trainer_receipt_world:=0
var trainer_receipt_last:Dictionary={}
var trainer_receipt_initialized:=false
const TRAINER_FEEDBACK_EVENTS=["trainer_order_executed","trainer_order_expired","trainer_order_refused","trainer_order_cancelled","trainer_recall_failed","partner_tactical_followup","partner_tactical_effect","partner_training_gain","partner_training_progress","partner_growth"]
func trainer_receipt_feedback()->void:
	if ecology==null:return
	var world_id:int=ecology.get_instance_id()
	if trainer_receipt_world!=world_id:
		trainer_receipt_world=world_id;trainer_receipt_initialized=false;trainer_receipt_last.clear()
	var latest:Dictionary={}
	for kind in TRAINER_FEEDBACK_EVENTS:
		var rows:Array=ecology.recent_events(kind)
		if rows.is_empty():continue
		var previous:Variant=trainer_receipt_last.get(kind)
		if trainer_receipt_initialized:
			for i in range(rows.size()-1,maxi(-1,rows.size()-33),-1):
				var e:Dictionary=rows[i]
				if is_same(e,previous):break
				if not ecology.animals.has(e.uid) or not Training.owned(ecology.animals[e.uid],Training.PLAYER):continue
				if latest.is_empty() or e.minute>latest.minute or e.minute==latest.minute and int(e.data.get("tick",0))>=int(latest.data.get("tick",0)):latest=e
				break
		trainer_receipt_last[kind]=rows.back()
	trainer_receipt_initialized=true
	if latest.is_empty():return
	if latest.kind=="partner_tactical_followup":
		player_feedback(ecology.Profiles.name_of(ecology.animals[latest.uid].species_id)+" · "+Training.Partner.tactic_name(latest.data.kind)+" · 加快准备动作");return
	if latest.kind=="partner_tactical_effect":
		player_feedback(ecology.Profiles.name_of(ecology.animals[latest.uid].species_id)+" · "+Training.Partner.tactic_name(latest.data.kind));return
	if latest.kind=="partner_training_gain":
		player_feedback(ecology.Profiles.name_of(ecology.animals[latest.uid].species_id)+" · 有效训练 · "+("物攻" if latest.data.stat=="ATTACK" else "特攻")+"努力值 +%d"%latest.data.gain);return
	if latest.kind=="partner_training_progress":
		player_feedback(ecology.Profiles.name_of(ecology.animals[latest.uid].species_id)+" · 实战训练 · "+ecology.individual.catalog.display_name("moves",latest.data.move)+"熟练度提升");return
	if latest.kind=="partner_growth":
		var a:Dictionary=ecology.animals[latest.uid]
		player_feedback(ecology.Profiles.name_of(a.species_id)+" · 形成新专长！右键队伍查看成长");return
	var action:String=latest.data.get("kind","")
	var names={"evade":"闪避","stop":"停止攻击","guard":"防御","jump":"跃起","retreat":"撤离","counter":"反击"}
	var title:String=trainer_move_name(latest.data.get("move",""),latest.uid) if action=="move" else names.get(action,"收回" if latest.kind=="trainer_recall_failed" else "指令")
	var outcome:String="已开始执行" if latest.kind=="trainer_order_executed" else "等待超时：没有合法执行机会" if latest.kind=="trainer_order_expired" else "已取消：原战斗结束或伙伴退出" if latest.kind=="trainer_order_cancelled" else "未能执行：状态或距离不符"
	player_feedback(ecology.Profiles.name_of(ecology.animals[latest.uid].species_id)+" · "+title+" · "+outcome)
# Scene-local intent buffer, never a second inventory or combat owner.
func trainer_buffer(channel:String,kind:String,uid:String,value:String="",target:String="",condition:Variant="always")->Dictionary:
	var row:Dictionary={"channel":channel,"kind":kind,"uid":uid,"value":value,"target":target,"condition":condition,"world":ecology.get_instance_id(),"map":map_id,"expires":Time.get_ticks_msec()+20000,"session":ecology.duel_of(uid) if channel=="battle" and kind!="start" and ecology.animals.has(uid) else ""}
	# Repeated keypresses cannot double-toggle or consume two balls while waiting.
	for i in range(trainer_input_queue.size()):
		var prior:Dictionary=trainer_input_queue[i]
		if prior.uid==uid and prior.channel==channel and (prior.kind==kind or channel=="field" or channel=="battle" and prior.kind!="start" and kind!="start"):
			trainer_input_queue[i]=row;return {"ok":true,"pending":true,"reason":"input_buffered","uid":uid}
	if trainer_input_queue.size()>=8:return {"ok":false,"reason":"input_queue_full","uid":uid}
	trainer_input_queue.append(row)
	return {"ok":true,"pending":true,"reason":"input_buffered","uid":uid}
func pump_trainer_input()->void:
	if trainer_input_queue.is_empty():return
	var q:Dictionary=trainer_input_queue[0]
	if ecology==null:return
	# Independent partners need not wait behind an assembling encounter.
	var index:=-1;var blocked:Dictionary={}
	for i in range(trainer_input_queue.size()):
		var row:Dictionary=trainer_input_queue[i]
		if row.world!=ecology.get_instance_id() or row.map!=map_id or Time.get_ticks_msec()>int(row.expires):index=i;break
		if blocked.has(row.uid):continue
		if row.channel=="battle" and row.kind!="start" and ecology.animals.has(row.uid):
			var sid:String=ecology.duel_of(row.uid)
			if sid!="" and sid==row.get("session","") and ecology.duels[sid].phase!="realtime":blocked[row.uid]=true;continue
		index=i;break
	if index<0:return
	q=trainer_input_queue[index]
	if ecology.get_instance_id()!=q.world or map_id!=q.map:
		trainer_input_queue.remove_at(index);return
	if Time.get_ticks_msec()>int(q.expires):
		trainer_input_queue.remove_at(index)
		var r:Dictionary={"ok":false,"reason":"input_timeout","uid":q.uid}
		if q.channel=="battle":trainer_battle_notice(q.kind,q.value,r)
		elif q.channel=="field":player_feedback("野外行动等待超时，请重新观察现场")
		else:trainer_notice(q.kind,r)
		return
	if busy or dialog_open or autosave_suspended or ecology.biology_pending() or not region_pending.is_empty():return
	trainer_input_queue.remove_at(index)
	if q.channel=="field":
		var slot:=int(q.value)
		if not trainer_input_ready() or slot<0 or slot>=fieldwork.rows.size() or fieldwork.rows[slot]!=q.condition or (q.condition.get("stale",false) and fieldwork.pursuit.get("id","")!=q.condition.id):
			player_feedback("野外线索已变化，请按 F 重新观察");return
		field_menu_action(q.kind,slot);return
	if q.channel=="battle" and q.kind!="start" and ecology.animals.has(q.uid) and ecology.duel_of(q.uid)!=q.get("session",""):
		trainer_battle_notice(q.kind,q.value,{"ok":false,"reason":"battle_changed","uid":q.uid});return
	if q.uid!="" and not ecology.animals.has(q.uid):
		var missing:Dictionary={"ok":false,"reason":"missing_target","uid":q.uid}
		if q.channel=="battle":trainer_battle_notice(q.kind,q.value,missing)
		else:trainer_notice(q.kind,missing)
		return
	if q.channel=="battle":trainer_battle_notice(q.kind,q.value,trainer_battle_action(q.kind,q.value,q.target,q.condition,q.uid))
	else:trainer_notice(q.kind,trainer_action(q.kind,q.uid,q.value))
func trainer_action(action:String,uid:String="",ball:String="POKEBALL")->Dictionary:
	if dialog_open or autosave_suspended or not is_ecology_map(map_id) or ecology==null or not is_instance_valid(ecology_view) or not region_pending.is_empty(): return {"ok":false,"reason":"unavailable"}
	if not "trainers" in ecology: return {"ok":false,"reason":"training_not_connected"}
	if action in ["toggle","mode"] and (not ecology.animals.has(uid) or not Training.owned(ecology.animals[uid],Training.PLAYER)):uid=trainer_battle_member()
	if action=="party":
		var ids:=Training.team(ecology,Training.PLAYER)
		if ids.is_empty():return {"ok":false,"reason":"empty_party"}
		for i in range(ids.size()):
			trainer_cursor=(trainer_cursor+1)%ids.size()
			if not ecology.animals[ids[trainer_cursor]].is_egg:
				ecology_view.selected="";return {"ok":true,"uid":ids[trainer_cursor]}
		return {"ok":false,"reason":"empty_party"}
	if busy or ecology.biology_pending():return trainer_buffer("world",action,uid,ball)
	var w=ecology
	var id:=Training.PLAYER
	var registered:=false
	if not w.trainers.has(id):
		if not Training.register(w,id,Training.STARTER_BALLS): return {"ok":false,"reason":"bag_initialization_failed"}
		registered=true
	var result:Dictionary={"ok":false,"reason":"empty_party"}
	if action=="throw":
		if trainer_ball_flight!=null: return {"ok":false,"reason":"ball_in_flight"}
		var token:=Training.begin_throw(w,id,cell,uid,ball)
		if token.get("ok",false):
			trainer_ball_flight=BallFlight.new()
			if trainer_ball_flight.start(w,token,ecology_view.actor_layer,ecology_view.effect_visible,ecology_view):
				result={"ok":true,"pending":true}
			else:
				result=Training.settle_throw(w,token,false); trainer_ball_flight=null
		else: result=token
	elif action=="greet":
		result={"ok":Training.greet(w,id,cell,uid),"reason":"greet_unavailable"}
	elif action=="join":
		result={"ok":Training.join(w,id,cell,uid,ball),"reason":"join_unavailable"}
	else:
		var ids:=Training.team(w,id)
		if uid not in ids and not ids.is_empty(): uid=ids[clampi(trainer_cursor,0,ids.size()-1)]
		if w.animals.has(uid) and uid in ids:
			var a:Dictionary=w.animals[uid]
			if action=="toggle":
				player_custody_tick()
				result={"ok":Training.release_actor(w,id,cell,uid),"uid":uid,"reason":"release_no_space"} if Training.contained(a) else Training.recall_result(w,id,cell,uid)
			elif action=="mode":
				var index:=Training.MODES.find(a.trainer_mode)
				result={"ok":Training.set_mode(w,id,uid,Training.MODES[(index+1)%Training.MODES.size()]),"uid":uid}
	if result.get("ok",false) or registered:
		ecology_view.sync_actors(false)
		if action=="throw" and result.get("pending",false):player_gesture(uid,"throw")
		if action=="toggle":
			ecology_view.animate_actors(0.0);player_gesture(uid,"toggle")
		player_custody_tick()
		if autosave_enabled: _commit_autosave()
	return result

func trainer_notice(action:String,result:Dictionary)->void:
	player_hud_timeout=4.0
	if not is_instance_valid(ecology_view) or ecology==null or not "trainers" in ecology: return
	var w=ecology
	var id:=Training.PLAYER
	var ids:=Training.team(w,id)
	var selected:String=str(result.get("uid",""))
	if result.get("reason")=="input_buffered":
		ecology_view.interaction_notice="操作已排队，当前生态动作结算后自动执行"
	elif result.get("pending",false):
		ecology_view.interaction_notice="正在收回，等待当前战斗动作结算…" if action=="toggle" else "精灵球飞行中…"
	elif not result.get("ok",false) and action=="toggle":
		var reason:String=result.get("reason","unavailable")
		var names={"recall_out_of_reach":"距离过远或视线受阻，请靠近","recall_reserved":"精灵正在执行不可直接中断的任务","recall_hunted":"精灵正在被捕猎","recall_special_bout":"特殊战斗尚未结束","recall_wait_combat":"正在承受攻击，请稍后重试","release_no_space":"附近没有可放出的安全位置","not_recallable":"该精灵无法收回","world_transaction_pending":"生态状态正在结算"}
		ecology_view.interaction_notice="收回/放出失败："+str(names.get(reason,"当前动作未结束（"+reason+"）"))
	elif result.get("ok",false) and selected!="" and w.animals.has(selected):
		var a:Dictionary=w.animals[selected]
		var label:String=str(w.individual.species(a).get("real_name",a.species_id))
		# Use species IDs if the imported native encoding is damaged.
		if label.contains("�"): label=a.species_id
		var r:=Training.relation(a,id)
		ecology_view.interaction_notice="%s | %s | %s | 信任 %d 亲密 %d"%[label, "球内" if Training.contained(a) else "场上",{"follow":"跟随","free":"自由","stay":"等待"}.get(a.trainer_mode,a.trainer_mode),int(r.trust),int(r.affinity)]
	elif not result.get("ok",false) and action!="toggle":
		var reason:String=result.get("reason","unavailable")
		var messages={"missing_target":"请先点击一个野生宝可梦","already_owned":"不能重复捕获已拥有的精灵","invalid_capture_target":"目标已失去战斗能力或不是可捕获个体","party_full":"队伍已满","target_out_of_reach":"目标过远、被遮挡或不可见","target_reserved":"目标正在执行不可中断任务","target_hunted":"目标正在被捕猎","target_special_bout":"当前特殊或多人战斗暂不支持捕获","no_ball":"没有可用精灵球","ball_in_flight":"上一颗球尚未结算","empty_party":"队伍没有伙伴","input_timeout":"操作等待超时","input_queue_full":"操作队列已满","world_transaction_pending":"生态正在结算","unavailable":"当前地图、对话或存档状态不允许操作","greet_unavailable":"目标当前无法交流或刚刚交流过","join_unavailable":"目标信任不足、正在忙碌或队伍已满"}
		ecology_view.interaction_notice=str(messages.get(reason,"操作未完成："+reason))
	elif action=="throw" and result.get("ok",false):
		ecology_view.interaction_notice="收服成功" if result.get("caught",false) else "精灵球未命中" if result.get("missed",false) else "宝可梦挣脱了"
	else:
		ecology_view.interaction_notice="交互成功" if result.get("ok",false) else "暂不可执行：距离、状态、队伍或权限不符"
	var b=Training.bag(w,id)
	if b!=null: ecology_view.interaction_notice+=" | 精灵球 %d | 队伍 %d/%d"%[b.quantity("POKEBALL"),ids.size(),Training.Party.PARTY_LIMIT]
	ecology_view.notice_until=w.minute+20
	ecology_view.update_hud()

# Native command panel; never owns combat or inventory state.
var trainer_panel:PanelContainer
var trainer_panel_layer:CanvasLayer
var trainer_panel_status:Label
var trainer_panel_portrait:TextureRect
var trainer_panel_portrait_id:=""
var trainer_panel_hp:ProgressBar
var trainer_panel_sp:ProgressBar
var trainer_panel_hp_skin:StyleBoxTexture
var trainer_panel_hp_band:=-1
var trainer_panel_buttons:VBoxContainer
var trainer_panel_key:=""
var trainer_panel_clock:=0.0
var trainer_condition:Variant="always"
var trainer_cave_selected:=""
var trainer_cave_context:=""
func trainer_ui_button(parent:Container,label:String,kind:String,value:String="")->Button:
	var button:=Button.new()
	button.text=label
	button.focus_mode=Control.FOCUS_NONE
	button.custom_minimum_size=Vector2(70,27)
	button.add_theme_font_size_override("font_size",13)
	button.pressed.connect(func():
		var selected:String=trainer_target()
		var target:=selected if kind=="start" else trainer_move_target(selected) if kind=="move" else ""
		trainer_battle_notice(kind,value,trainer_battle_action(kind,value,target,trainer_condition if kind=="move" else "always"))
		trainer_panel_clock=0.0
	)
	parent.add_child(button)
	return button

const SPECIAL_MOVE_LABELS={"MAXGUARD":"极巨防壁","GMAXVINELASH":"超极巨灰飞鞭灭","GMAXWILDFIRE":"超极巨地狱灭焰","GMAXCANNONADE":"超极巨水炮轰灭","GMAXBEFUDDLE":"超极巨蝶影蛊惑","GMAXVOLTCRASH":"超极巨万雷轰顶","GMAXCHISTRIKE":"超极巨会心一击","GMAXTERROR":"超极巨幻影幽魂","GMAXCUDDLE":"超极巨热情拥抱","GMAXREPLENISH":"超极巨资源再生","GMAXFOAMBURST":"超极巨激漩泡涡","GMAXRESONANCE":"超极巨极光旋律","GMAXGOLDRUSH":"超极巨特大金币","CATASTROPIKA":"皮卡皮卡必杀击","PULVERIZINGPANCAKE":"认真起来大爆击","GENESISSUPERNOVA":"起源超新星","EXTREMEEVOBOOST":"九彩升华齐聚顶"}
static func special_move_label(converted:Dictionary)->String:
	var id:String=converted.get("move","")
	if SPECIAL_MOVE_LABELS.has(id):return SPECIAL_MOVE_LABELS[id]
	if id.begins_with("MAX"):
		return str({"NORMAL":"极巨攻击","FIRE":"极巨火爆","WATER":"极巨水流","ELECTRIC":"极巨闪电","GRASS":"极巨草原","ICE":"极巨寒冰","FIGHTING":"极巨拳斗","POISON":"极巨酸毒","GROUND":"极巨大地","FLYING":"极巨飞冲","PSYCHIC":"极巨超能","BUG":"极巨虫蛊","ROCK":"极巨岩石","GHOST":"极巨幽魂","DRAGON":"极巨龙骑","DARK":"极巨恶霸","STEEL":"极巨钢铁","FAIRY":"极巨妖精"}.get(converted.get("type",""),id))
	return id

func trainer_move_name(move:String,actor_uid:String="")->String:
	if ecology!=null and not move.begins_with("recipe:"):
		var member:=actor_uid if actor_uid!="" else trainer_battle_member()
		if ecology.animals.has(member) and ecology.animals[member].has("dynamax_scale"):
			var special=preload("res://runtime/ecology/ecology_special_battle.gd")
			var converted:Dictionary=special.max_move(ecology,ecology.animals[member],ecology.Realtime.Program.native_recipe(ecology,move))
			if not converted.is_empty():return special_move_label(converted)
	if move.begins_with("recipe:") and ecology!=null:
		var uid:=trainer_battle_member()
		if ecology.animals.has(uid):
			var recipe:Dictionary=ecology.Realtime.Command.recipe_for(ecology,ecology.animals[uid],move)
			if not recipe.is_empty():return "自创 · "+ecology.Realtime.Program.describe(recipe)
	if ecology==null or not ecology.individual.catalog.has_record("moves",move): return move
	var row:Dictionary=ecology.individual.catalog.get_record("moves",move)
	return str(row.get("real_name",row.get("name",move)))

func trainer_target()->String:
	if is_instance_valid(ecology_view): return ecology_view.selected
	if not is_instance_valid(cave_view) or ecology==null: return ""
	if trainer_cave_context!=cave_view.cave_id:
		trainer_cave_context=cave_view.cave_id; trainer_cave_selected=""
	if cave_view.actors.has(trainer_cave_selected): return trainer_cave_selected
	return ""
func trainer_pick(screen:Vector2,select_actor:bool=true)->String:
	var view:Node2D=cave_view if is_instance_valid(cave_view) else ecology_view
	if not is_instance_valid(view) or ecology==null: return ""
	var nearest:=""; var best:=INF
	var depth_hit:Dictionary=native_orbit_depth.pick(screen) if is_instance_valid(native_orbit_depth) and native_orbit_depth.active else {}
	for uid in view.actors:
		if not depth_hit.is_empty() and depth_hit.get("actor","")!=uid:continue
		if not ecology.animals.has(uid): continue
		var a:Dictionary=ecology.animals[uid]
		var node:Node2D=view.actors[uid]
		if not is_instance_valid(node) or not node.is_visible_in_tree() or not a.alive or a.hp<=0 or Training.contained(a): continue
		var height:float=float(node.get_meta("physical_height",0.0))
		var transform:=node.get_global_transform_with_canvas()
		var center:=transform*Vector2(0,-height-8)
		var radius:=maxf(16.0,ecology.Realtime.BodySkill.Body.collision_volume(a).length()*0.65)*maxf(transform.x.length(),transform.y.length())
		var distance:=screen.distance_to(center)
		if depth_hit.get("actor","")==uid or (distance<=radius and distance<best): nearest=uid; best=distance
	if nearest!="" and select_actor:
		var ids:=Training.team(ecology,Training.PLAYER)
		if nearest in ids: trainer_cursor=ids.find(nearest)
		if is_instance_valid(cave_view):
			trainer_cave_context=cave_view.cave_id; trainer_cave_selected=nearest
			cave_view.selected=nearest
		elif is_instance_valid(ecology_view):
			ecology_view.selected=nearest; ecology_view.update_hud()
		trainer_panel_clock=0.0
	return nearest

func trainer_live_motor(uid:String)->Dictionary:
	if ecology==null or uid=="": return {}
	var sid:String=ecology.duel_of(uid)
	if sid=="" or not ecology.duels.has(sid) or ecology.duels[sid].phase!="realtime": return {}
	return ecology.duels[sid].rt.motors.get(uid,{})

func trainer_input_ready()->bool:
	return input_enabled and not dialog_open and not autosave_suspended and region_pending.is_empty() and not (is_instance_valid(region_panel) and region_panel.visible) and ecology!=null and (is_ecology_map(map_id) or is_cave_map(map_id))

const Fieldwork=preload("res://runtime/ecology/ecology_fieldwork.gd")
var fieldwork=Fieldwork.new()
var trainer_menu:PopupMenu
var trainer_menu_rows:Array=[]
var trainer_menu_member:=""
var trainer_menu_target:=""
func trainer_menu_item(label:String,kind:String,value:String="")->void:
	var i:=trainer_menu_rows.size()
	trainer_menu_rows.append({"kind":kind,"value":value})
	trainer_menu.add_item(label,i)
func context_group(row:Dictionary)->String:
	var kind:String=row.kind;var value:String=row.value
	if kind=="trainer_official":return "队伍挑战"
	if kind=="move":return "招式"
	if kind=="human":return "自身攻击"
	if kind in ["tactic","condition"]:return "战术"
	if kind in ["research","rampage"]:return "更多"
	if kind=="build_layer":return "其他建筑层"
	if value.begins_with("resource_build_configure:"):return "设置"
	if value.begins_with("resource_build_team_select_skill:"):return "选择训练招式"
	if value in ["resource_build_pack","resource_build_demolish","resource_build_team_demolish","resource_build_repair"]:return "维护"
	if value in ["resource_build_inspect_facility","resource_inspect","resource_approach","approach","inspect"]:return "观察"
	return ""
func compact_context_popup(screen:Vector2)->void:
	# Reuse the existing action ids/transaction dispatcher, only change presentation.
	for child in trainer_menu.get_children():
		if child is PopupMenu and child.has_meta("compact_group"):
			trainer_menu.remove_child(child);child.queue_free()
	var groups:Dictionary={};var primary:Array=[]
	for i in range(trainer_menu.item_count):
		if trainer_menu.is_item_separator(i):continue
		var id:int=trainer_menu.get_item_id(i)
		if id<0 or id>=trainer_menu_rows.size():continue
		var row:Dictionary={"id":id,"text":trainer_menu.get_item_text(i),"icon":trainer_menu.get_item_icon(i),"disabled":trainer_menu.is_item_disabled(i)}
		var group:=context_group(trainer_menu_rows[id])
		if group=="" and primary.size()<5:primary.append(row)
		else:
			if group=="":group="更多"
			if not groups.has(group):groups[group]=[]
			groups[group].append(row)
	trainer_menu.clear()
	for row in primary:append_context_item(trainer_menu,row)
	for group in groups:
		var entries:Array=groups[group]
		if entries.size()==1 and (trainer_menu.item_count<5 or group=="选择训练招式") and group not in ["维护","更多","其他建筑层"]:
			append_context_item(trainer_menu,entries[0]);continue
		var sub:=PopupMenu.new();sub.name="ContextGroup%d"%trainer_menu.get_child_count();sub.theme=player_ui_theme;sub.set_meta("compact_group",true);trainer_menu.add_child(sub)
		sub.id_pressed.connect(trainer_context_selected)
		for row in entries:append_context_item(sub,row)
		trainer_menu.add_submenu_item(group,str(sub.name))
	trainer_menu.reset_size()
	trainer_menu.popup(Rect2i(Vector2i(screen)+get_window().position if not get_window().gui_embed_subwindows else Vector2i(screen),Vector2i.ZERO))
func append_context_item(menu:PopupMenu,row:Dictionary)->void:
	if row.icon!=null:menu.add_icon_item(row.icon,row.text,row.id);menu.set_item_icon_max_width(menu.item_count-1,24)
	else:menu.add_item(row.text,row.id)
	menu.set_item_disabled(menu.item_count-1,row.disabled)
func player_material_menu(screen:Vector2)->bool:
	if not trainer_input_ready() or ecology.biology_pending():return false
	var local:=actor_layer.get_global_transform_with_canvas().affine_inverse()*screen
	var p:Vector2i=orbit_pick(local)
	var cave:String=Caves.map_cave(map_id) if is_cave_map(map_id) else ""
	for a in ecology.animals.values():
		if a.alive or a.has("corpse_height") or a.attached!="" or a.has("containment"):continue
		var loot:bool=a.held_item!="" and a.custody=="wild" and (int(a.get("corpse_until",-1))>ecology.minute or ecology.Meat.material_stock(a)>0)
		if ecology.Meat.material_stock(a)<=0 and not loot:continue
		var loc:Dictionary=ecology.Meat.location(a)
		if loc.cave!=cave or ecology.pos(loc.cell)!=p:continue
		if not is_instance_valid(trainer_menu):
			trainer_menu=PopupMenu.new();trainer_menu.theme=player_ui_theme;add_child(trainer_menu);trainer_menu.id_pressed.connect(trainer_context_selected)
		trainer_menu.clear();trainer_menu_rows.clear();trainer_menu_target=a.uid
		if ecology.Meat.material_stock(a)>0:trainer_menu_item("拾取%s x%d"%[ecology.Meat.REMAINS_NAMES[a.body_remains.kind],ecology.Meat.material_stock(a)],"body_material",cave)
		if loot:trainer_menu_item("拾取 "+ecology.individual.catalog.display_name("items",a.held_item),"body_item",cave)
		compact_context_popup(screen)
		return true
	return false
func player_world_decor_menu(screen:Vector2,hit:Dictionary)->bool:
	# A portal/nest comes from the very same native depth triangles used for
	# shadows and ordinary resources, not a new Canvas click projection.
	var portal_id:String=str(hit.get("portal",""))
	var nest_id:String=str(hit.get("nest",""))
	var p:Vector2i=hit.get("cell",Vector2i(-1,-1))
	if (portal_id=="" and nest_id=="") or not ecology.inside(p):return false
	var legitimate:=false
	if portal_id!="":
		for c in ecology.caves.values():
			for i in range(c.portals.size()):
				if c.id+":"+str(i)==portal_id and ecology.pos(c.portals[i].surface)==p:legitimate=true;break
	else:
		legitimate=not player_nest_source_at(p,nest_id).is_empty()
	if not legitimate:return false
	if not is_instance_valid(trainer_menu):
		trainer_menu=PopupMenu.new();trainer_menu.theme=player_ui_theme;add_child(trainer_menu);trainer_menu.id_pressed.connect(trainer_context_selected)
	trainer_menu.clear();trainer_menu_rows.clear()
	trainer_menu_target="@portal:"+portal_id if portal_id!="" else "@nest:"+nest_id
	player_resource_cell=p
	trainer_menu_item("查看洞口与洞内状态" if portal_id!="" else "观察巢穴", "world_decor", "inspect")
	if portal_id!="":trainer_menu_item("前往并尝试进入洞口", "world_decor", "enter")
	else:trainer_menu_item("前往巢穴", "world_decor", "approach")
	compact_context_popup(screen)
	return true
func player_resource_menu(screen:Vector2)->bool:
	if not trainer_input_ready() or not is_ecology_map(map_id):return false
	var visual_hit:Dictionary=native_orbit_depth.pick(screen) if is_instance_valid(native_orbit_depth) and native_orbit_depth.active else {}
	if visual_hit.has("actor"):return false
	if visual_hit.has("portal") or visual_hit.has("nest"):
		if player_world_decor_menu(screen,visual_hit):return true
	var local:=actor_layer.get_global_transform_with_canvas().affine_inverse()*screen
	var p:Vector2i=ecology.Entities.Heightfield.pick(ecology,local)
	var id:String=ecology.resource_at(p)
	var hit:Dictionary=ecology_view.pick_building(screen,p,8) if is_instance_valid(ecology_view) and orbit_continuous else {}
	if is_instance_valid(native_orbit_depth) and native_orbit_depth.active:
		var visible_hit:Dictionary=visual_hit
		if visible_hit.has("actor"):return false
		if visible_hit.has("resource") and ecology.resources.has(visible_hit.resource):
			hit={"resource":ecology.resources[visible_hit.resource]}
		elif not visible_hit.is_empty():hit={}
	if not hit.is_empty():
		id=hit.resource.id;p=ecology.pos(hit.resource.cell)
	elif Buildings.actor_upper(ecology,Training.PLAYER):
		var upper_point:=p+Vector2i.DOWN
		var upper_resource:=Buildings.upper_at(upper_point,ecology.resources)
		if not upper_resource.is_empty() and ecology.distance(cell,upper_point)<=1:
			p=upper_point;id=upper_resource.id
		elif not Buildings.upper_at(p,ecology.resources).is_empty():
			id=Buildings.upper_at(p,ecology.resources).id
	if hit.is_empty() and ecology.water_cells.has(ecology.key(p)):
		if not Survival.fiber_source(ecology,ecology.resources.get(id,{})):id=ecology.Entities.Basins.at(ecology,p).get("id",id)
	if id=="" or not ecology.resources.has(id):return false
	if ecology.resources[id].kind=="berry" and ecology.resources[id].stock<=0:return false
	if not is_instance_valid(trainer_menu):
		trainer_menu=PopupMenu.new();trainer_menu.theme=player_ui_theme;add_child(trainer_menu);trainer_menu.id_pressed.connect(trainer_context_selected)
	trainer_menu.clear();trainer_menu_rows.clear();trainer_menu_target=id;player_resource_cell=p
	var building:Dictionary=ecology.resources[id]
	if Buildings.is_building(building):
		var typ:String=Buildings.type_of(building)
		trainer_menu_item("耐久 %d/%d"%[building.building.hp,Buildings.TYPES[typ].hp],"resource","resource_approach")
		if Buildings.TYPES[typ].has("access"):trainer_menu_item("通过高架通路","resource","resource_build_cross")
		if Buildings.TYPES[typ].has("access") or (Buildings.elevated(building) and native_avatar.active() and Buildings.deck_supported(ecology,native_avatar.body(self))):trainer_menu_item("登上高架层","resource","resource_build_deck")
		if Buildings.gate(typ):trainer_menu_item("关闭门" if building.building.open else "打开门","resource","resource_build_door")
		if Buildings.TYPES[typ].get("cellar",false):trainer_menu_item("走到地窖入口（使用洞穴进入键）","resource","resource_approach")
		if Buildings.TYPES[typ].get("bath",false):trainer_menu_item("洗澡（5单位水）","resource","resource_build_bathe")
		if Buildings.TYPES[typ].get("toilet",false):trainer_menu_item("使用厕所（2单位水）","resource","resource_build_toilet")
		if Buildings.TYPES[typ].get("filter",false):trainer_menu_item("过滤相邻水域（木炭×1）","resource","resource_build_filter")
		if Buildings.storage_capacity(typ)>0:trainer_menu_item("打开"+Buildings.TYPES[typ].name,"resource","resource_build_storage")
		var spec:Dictionary=Buildings.TYPES[typ]
		if Buildings.duration(typ)>0:
			var burning:=Buildings.lit(ecology,building)
			var fuel_id:String=spec.get("fuel_item","ECO_WOOD")
			var fuel_name:String=ecology.individual.catalog.get_record("items",fuel_id).get("real_name",fuel_id)
			trainer_menu_item("熄灭"+spec.name if burning else "添加%s×%d"%[fuel_name,int(spec.fuel)],"resource","resource_build_extinguish" if burning else "resource_build_fuel")
		if spec.has("station_action") and (not spec.get("station_hot",false) or Buildings.lit(ecology,building)):
			trainer_menu_item(spec.station_label,"resource","resource_build_"+str(spec.station_action))
		if Buildings.sleep_bonus(building)>1.0:trainer_menu_item("在"+Buildings.TYPES[typ].name+"睡觉","resource","resource_build_sleep")
		if Buildings.rest_bonus(building)>1.0:trainer_menu_item("坐下休息","resource","resource_build_rest")
		if Buildings.water_capacity(typ)>0:
			var available:int=Buildings.network_water(ecology,building)
			var counts:=Equipment.counts(ecology)
			if available>0 and player_survival.thirst>0:trainer_menu_item("饮水 · 储水%d"%available,"resource","resource_build_water_drink")
			if counts.get("ECO_CANTEEN_FULL",0)>0 and Buildings.network_room(Buildings.network_stores(ecology,building))>=5:trainer_menu_item("倒入水壶","resource","resource_build_water_store")
			if available>=5 and counts.get("ECO_CANTEEN",0)>0:trainer_menu_item("装满水壶","resource","resource_build_water_fill")
		if spec.get("well",false):trainer_menu_item("从泉眼抽水（最多10单位）","resource","resource_build_water_pump")
		if spec.get("drain",false):trainer_menu_item("排入邻近土壤（最多5单位）","resource","resource_build_water_drain")
		if spec.get("pipe",false):trainer_menu_item("连通储水 %d 单位"%Buildings.network_water(ecology,building),"resource","resource_approach")
		if spec.get("sign",false):
			var name_:=preload("res://runtime/ecology/ecology_kanto_urban.gd").label_at(ecology,p)
			trainer_menu_item(("%s · "%name_ if name_!="" else "路标 · ")+"%d,%d"%[p.x,p.y],"resource","resource_approach")
		if building.building.has("count"):trainer_menu_item("计数 %d / 重置"%building.building.count,"resource","resource_build_reset_counter")
		if int(building.building.get("sediment",0))>0:trainer_menu_item("排出沉淀","resource","resource_build_flush_sediment")
		if spec.has("production_recipe"):
			var recipe:String=spec.production_recipe
			trainer_menu_item(str(Equipment.RECIPES[recipe].get("name","加工材料")),"resource","resource_build_produce_"+recipe)
		if spec.get("inspect_actor",false) or spec.get("inspect_local",false):trainer_menu_item("查看信息","resource","resource_build_inspect_facility")
		var options:=Buildings.settings(building)
		for i in range(options.size()):
			trainer_menu_item(("✓ " if i==int(building.building.get("setting",0)) else "设置：")+str(options[i].label),"resource","resource_build_configure:"+str(i))
		if spec.has("ambient_capture"):trainer_menu_item("回收附近残余电能","resource","resource_build_capture_energy")
		if Buildings.work_capacity(typ)>0:
			trainer_menu_item("储存机械功 %d/%d"%[building.building.work,Buildings.work_capacity(typ)],"resource","resource_build_store_work")
			trainer_menu_item("释放机械功","resource","resource_build_release_work")
		if spec.get("treatment",false):trainer_menu_item("使用急救包扎","resource","resource_build_treat")
		if spec.get("service","")=="heal":
			var counts:=Equipment.counts(ecology)
			for uid in Training.team(ecology,Training.PLAYER):
				var member:Dictionary=ecology.animals[uid]
				if member.is_egg:continue
				trainer_menu_item("供电恢复 · "+ecology.Profiles.name_of(member.species_id),"resource","resource_build_service:restore:"+uid)
				for medicine in ["POTION","SUPERPOTION","HYPERPOTION","MAXPOTION","FULLRESTORE","FULLHEAL","REVIVE"]:
					if int(counts.get(medicine,0))<=0:continue
					trainer_menu_item("治疗 "+ecology.Profiles.name_of(member.species_id)+" · "+ecology.individual.catalog.display_name("items",medicine),"resource","resource_build_service:"+medicine+":"+uid)
		if spec.get("service","")=="tm_writer":
			for uid in Training.team(ecology,Training.PLAYER):
				var member:Dictionary=ecology.animals[uid]
				if member.is_egg or Training.contained(member) or not Training.contact(ecology,Training.PLAYER,cell,member,3):continue
				for machine in Training.writable_machines(ecology,member):
					trainer_menu_item("写入 · "+ecology.individual.catalog.display_name("moves",ecology.individual.catalog.get_record("items",machine).move)+" · "+ecology.Profiles.name_of(member.species_id),"resource","resource_build_service:"+machine+":"+uid)
		if spec.get("research_lab",false):
			for uid in Training.team(ecology,Training.PLAYER):
				if Training.contact(ecology,Training.PLAYER,cell,ecology.animals[uid],3):trainer_menu_item("读取实测 · "+ecology.Profiles.name_of(ecology.animals[uid].species_id),"resource","resource_build_research_read:"+uid)
		if spec.get("service","")=="radio":
			trainer_menu_item("读取在线环境信号","resource","resource_build_radio_report")
			trainer_menu_item("本地奇遇与遗迹旧闻","resource","resource_build_radio_incidents")
			var bulletin:Dictionary=Buildings.radio_incidents(ecology,building)
			for row in bulletin.get("rows",[]):
				var tag:String="%s:%d:%d:%d"%[row.kind,row.minute,row.cell[0],row.cell[1]]
				trainer_menu_item("调查旧址 "+ecology.LegacyWorld.KINDS[row.kind]+" "+str(row.cell),"resource","resource_build_investigate_incident:"+tag)
			for target in region_dormant:
				trainer_menu_item("读取地区检查点 "+target,"resource","resource_build_remote_radio:"+target)
				trainer_menu_item("地区奇遇旧闻 "+target,"resource","resource_build_remote_incidents:"+target)
				var delta:=RegionAtlas.point(target)-RegionAtlas.point(region_active)
				if absi(delta.x)+absi(delta.y)==1:trainer_menu_item("前往邻区最新旧址 "+target,"resource","resource_build_investigate_remote:"+target)
		if spec.get("service","")=="teleport":
			for target in region_dormant:trainer_menu_item("跨地区传送 "+target,"resource","resource_build_remote_portal:"+target)
			for target in Buildings.teleport_options(ecology,building):
				trainer_menu_item("传送至 "+str(ecology.resources[target].cell),"resource","resource_build_service:travel:"+target)
		if spec.get("service","")=="pc":trainer_menu_item("打开宝可梦电脑","resource","resource_build_pc")
		if spec.get("service","")=="incubator":
			trainer_menu_item("检测携带的蛋","resource","resource_build_incubator_status")
			var stock:=Equipment.counts(ecology)
			for fossil in Buildings.FOSSIL_SPECIES:
				if int(stock.get(fossil,0))>0:trainer_menu_item("化石复原 · "+ecology.individual.catalog.display_name("items",fossil),"resource","resource_build_service:fossil:"+fossil)
			for uid in Training.team(ecology,Training.PLAYER):
				if Training.incubating(ecology.animals[uid]):trainer_menu_item("恒温辅助 · "+ecology.Profiles.name_of(ecology.animals[uid].species_id),"resource","resource_build_service:warm:"+uid)
		if spec.get("training",false):
			trainer_menu_item("近身打击训练（体力4）","resource","resource_build_practice")
			trainer_menu_item("练习当前攻击招式","resource","resource_build_practice_skill")
			var trainee:=trainer_battle_member()
			if trainee!="":
				var a:Dictionary=ecology.animals[trainee]
				var recipe:Dictionary=a.get("skill_research",{}).get("recipe",{})
				var name:String=ecology.Profiles.name_of(a.species_id)
				if ecology.Realtime.Program.target_recipe(recipe):
					var detail:String=" · 本次可培养EV" if Training.Partner.reward_due(a,Training.PLAYER,"training",ecology.minute) else " · 培养间隔未到"
					trainer_menu_item(name+"练习："+ecology.Realtime.Program.describe(recipe)+detail,"resource","resource_build_team_practice_skill:"+trainee)
				elif not recipe.is_empty():
					trainer_menu_item(name+"当前实战培养："+ecology.Realtime.Program.describe(recipe),"resource","resource_inspect")
				for slot in a.moves:
					var native:Dictionary=ecology.Realtime.Program.training_recipe(ecology,a,slot.id)
					if native.is_empty() or ecology.Realtime.Program.same_recipe(recipe,native):continue
					var label:String=ecology.individual.catalog.display_name("moves",slot.id)+(" · 靶练/实战" if ecology.Realtime.Program.target_recipe(native) else " · 实战")
					trainer_menu_item(label,"resource","resource_build_team_select_skill:"+trainee+"|"+str(slot.id))
				trainer_menu_item("自由研发训练配方…","partner_training",trainee)
		if Buildings.mechanical_relay(building):
			trainer_menu_item("手动驱动（体力4）","resource","resource_build_crank")
			trainer_menu_item("队员协助驱动","resource","resource_build_team_crank")
		if Buildings.power_role(building)!="":
			trainer_menu_item("查看电气状态","resource","resource_build_inspect_facility")
			if spec.power=="switch":trainer_menu_item("断开电路" if building.building.enabled else "接通电路","resource","resource_build_power_toggle")
		if building.building.hp<Buildings.TYPES[typ].hp:trainer_menu_item("修理建筑","resource","resource_build_repair")
		trainer_menu_item("收起完整建筑","resource","resource_build_pack")
		trainer_menu_item("拆除（损坏30耐久）","resource","resource_build_demolish")
		trainer_menu_item("附近队员协助拆除","resource","resource_build_team_demolish")
		for l in [0,1]:
			var overlay:=Buildings.layer_at(ecology,p,l)
			if overlay.is_empty() or overlay.id==id:continue
			if Buildings.TYPES[Buildings.type_of(overlay)].get("mobile_platform",false):
				trainer_menu_item("移动平台货物","build_layer","storage|"+str(overlay.id))
				if Buildings.actor_upper(ecology,Training.PLAYER):trainer_menu_item("登上移动平台","build_layer","deck|"+str(overlay.id))
			trainer_menu_item("收起"+Buildings.TYPES[Buildings.type_of(overlay)].name,"build_layer","pack|"+str(overlay.id))
			trainer_menu_item("拆除"+Buildings.TYPES[Buildings.type_of(overlay)].name,"build_layer","demolish|"+str(overlay.id))
			if overlay.building.hp<Buildings.TYPES[Buildings.type_of(overlay)].hp:trainer_menu_item("修理"+Buildings.TYPES[Buildings.type_of(overlay)].name,"build_layer","repair|"+str(overlay.id))
		compact_context_popup(screen);return true
	trainer_menu_item("接近资源","resource","resource_approach");trainer_menu_item("观察资源","resource","resource_inspect")
	var r:Dictionary=ecology.resources[id]
	if r.kind in ["water","spring"]:trainer_menu_item("饮水","resource","resource_drink")
	if r.kind in ["water","spring"] and Equipment.counts(ecology).get("ECO_CANTEEN",0)>0:trainer_menu_item("灌装水壶","resource","resource_fill")
	if Survival.fiber_source(ecology,r) and r.stock>0 and r.get("environment",{}).get("health",0)>=15:
		trainer_menu_item("采集水草纤维" if r.kind=="aquatic" else "采集植物纤维","resource","resource_fiber")
	if r.kind=="aquatic":
		var basin:Dictionary=ecology.Entities.Basins.at(ecology,p)
		if not basin.is_empty():
			trainer_menu_item("饮水","water_resource","resource_drink")
			if Equipment.counts(ecology).get("ECO_CANTEEN",0)>0:trainer_menu_item("灌装水壶","water_resource","resource_fill")
	var material:=Survival.material_kind(r)
	if material!="":
		if r.kind in ["tree","rock"] and r.environment.health>0:
			trainer_menu_item(("砍树" if r.kind=="tree" else "挖石")+" · 耐久 %d%%"%roundi(r.environment.health),"resource","resource_break")
		elif ecology.Materials.source_stock(ecology,r,material)>0:
			trainer_menu_item("采集%s ×%d"%[ecology.individual.catalog.display_name("items",Survival.material_item(ecology,r)),ecology.Materials.source_stock(ecology,r,material)],"resource","resource_material")
	if ecology.Entities.Berries.is_plant(r):
		var name:String=ecology.Entities.Berries.rows()[ecology.Entities.Berries.harvest_id(r)].item.real_name
		var soil:Dictionary=ecology.Entities.soil_at(ecology,p)
		trainer_menu_item("浇水 · 湿度 %d/100（满水壶×1）"%soil.moisture,"resource","resource_irrigate")
		trainer_menu_item("施肥 · 肥力 %d/100（有机肥×1）"%soil.fertility,"resource","resource_compost")
		if int(r.environment.products.fruit)>0:trainer_menu_item("采摘%s ×%d"%[name,r.environment.products.fruit],"resource","resource_harvest")
	elif r.kind=="berry" and r.stock>0:
		var name:String=ecology.Entities.Berries.rows()[ecology.Entities.Berries.id_of(r)].item.real_name
		trainer_menu_item("拾取%s ×%d"%[name,r.stock],"resource","resource_pickup")
	compact_context_popup(screen);return true
func trainer_context(screen:Vector2,world_menu:bool=false)->bool:
	if not trainer_input_ready(): return false
	var picked:=trainer_pick(screen)
	if world_menu and picked=="":return false
	var uid:=trainer_battle_member()
	if uid=="" and not world_menu:return false
	var motor:=trainer_live_motor(uid)
	var target:=trainer_target()
	if not is_instance_valid(trainer_menu):
		trainer_menu=PopupMenu.new()
		trainer_menu.theme=player_ui_theme
		add_child(trainer_menu)
		trainer_menu.id_pressed.connect(trainer_context_selected)
	trainer_menu.clear(); trainer_menu_rows.clear()
	trainer_menu_member=uid; trainer_menu_target=picked if world_menu else target
	if world_menu and is_ecology_map(map_id):
		var a:Dictionary=ecology.animals[picked]
		if is_instance_valid(player_click_fx):player_click_fx.queue_free()
		var spot:Vector3=ecology.Motor.point3(ecology,a)
		player_click_fx=PlayerUI.pulse(actor_layer,Vector2(spot.x+16.0,spot.y+24.0-spot.z))
		trainer_menu_item("接近","world","approach")
		trainer_menu_item("观察","world","inspect")
		if a.species_id=="HUMAN" and not a.get("player_avatar",false):
			trainer_menu_item("交易","trade")
			trainer_menu_item("交谈 / 打听动静","field_rumor")
			var hero:Dictionary=player_native_actor()
			if uid!="" and ecology.HumanNPC.rival_ready(ecology,hero,a,uid):
				var rival_title:="宿敌复战" if ecology.HumanNPC.Adventure.rivalry_score(hero,a)>0 else "训练家切磋"
				trainer_menu_item(rival_title,"trainer_contest")
			var official:Dictionary=ecology.HumanNPC.Adventure.official(ecology,hero,a)
			var repeat:Dictionary=ecology.HumanNPC.Adventure.official(ecology,hero,a,true) if official.is_empty() else {}
			if not official.is_empty() or not repeat.is_empty():
				var scope:Dictionary=official if not official.is_empty() else repeat
				var title:String="\u7ee7\u7eed\u961f\u4f0d\u6311\u6218" if scope.continuing else "\u9053\u9986 / \u8054\u76df\u590d\u6218" if scope.repeat else "\u6b63\u5f0f\u961f\u4f0d\u6311\u6218"
				if scope.site=="league" and not scope.repeat:
					var round:int=ecology.HumanNPC.Adventure.progress(hero).get("league",[]).size()+1
					title=("\u56db\u5929\u738b %d/4"%round) if round<5 else "\u51a0\u519b\u6311\u6218"
				var adventure=ecology.HumanNPC.Adventure
				var preferred:String=adventure.next_member(ecology,scope.first,uid)
				var mode:String="repeat" if scope.repeat else "new"
				for member in adventure.ready_members(ecology,scope.first):
					var body:Dictionary=ecology.animals[member]
					var name_:String=ecology.Profiles.name_of(body.species_id)
					var state:String=" 球内" if Training.contained(body) else ""
					trainer_menu_item(("★ " if member==preferred else "")+title+" / "+name_+" Lv."+str(body.level)+state,"trainer_official",mode+"|"+member)
				if preferred=="":trainer_menu_item("队伍需恢复 / "+str(scope.first.size())+" vs "+str(scope.second.size()),"trainer_progress")
			if not hero.is_empty() and not hero.get("human_mind",{}).get("challenge",{}).is_empty():
				trainer_menu_item("\u7ed3\u675f\u5f53\u524d\u961f\u4f0d\u6311\u6218","trainer_challenge_cancel")
			if not hero.is_empty() and hero.has("human_mind") and a.human_mind.get("occupation",{}).get("role","")=="trainer":
				trainer_menu_item(ecology.HumanNPC.Adventure.label(hero),"trainer_progress")
			if not hero.is_empty() and ecology.Tribes.Diplomacy.available(ecology,hero,a):
				trainer_menu_item("商谈合作 · 每小时一次","faction_talk")
				var ours:String=ecology.Tribes.group_of(ecology,hero.uid)
				var theirs:String=ecology.Tribes.group_of(ecology,a.uid)
				if ecology.Tribes.Diplomacy.negotiated(hero,a,ecology.minute) and (ours=="" or theirs==""):
					trainer_menu_item("共同建立聚落" if ours=="" and theirs=="" else "加入当地聚落" if ours=="" else "邀请成为聚落成员","faction_join")
				if ours!="":
					trainer_menu_item("退出当前聚落","faction_leave")
					var group:Dictionary=ecology.tribes[ours]
					if group.leader==hero.uid and theirs==ours:
						trainer_menu_item("恢复自主建设","faction_priority","")
						for goal in ecology.Tribes.Settlement.PUBLIC:
							if goal==group.get("public_priority",""):continue
							trainer_menu_item("优先建设 · "+ecology.Entities.Buildings.TYPES[goal].name,"faction_priority",goal)
					if theirs!="" and theirs!=ours and group.leader==hero.uid and ecology.tribes[theirs].leader==a.uid and ecology.Tribes.Diplomacy.merge_possible(ecology,group,ecology.tribes[theirs]):
						trainer_menu_item("商议聚落合并","faction_merge")
			if uid!="" and Training.handover_offer(ecology,cell,uid,picked)!="":trainer_menu_item("托付当前伙伴…","handover")
		trainer_menu_item("研发招式","research")
		trainer_menu_item("关闭狂暴（G）" if ecology.rampage_ids.has(picked) else "开启狂暴（G）","rampage")
		if Training.owned(a,Training.PLAYER):
			trainer_menu_item("收回伙伴","world","toggle");trainer_menu_item("切换跟随方式","world","mode")
			# A visible, deliberate target action. The SpecialBattle owner alone
			# checks species, custody, battle and actual MAXSOUP consumption.
			var soup_bag=Training.bag(ecology,Training.PLAYER)
			if soup_bag!=null and soup_bag.quantity("MAXSOUP")>0 and ecology.Realtime.TransformSkill.SpecialBattle.gmax_form(a)!="" and not Training.stored(a) and ecology.duel_of(a.uid)=="" and Training.contact(ecology,Training.PLAYER,cell,a,4):
				trainer_menu_item("取消超极巨资质（极巨汤×1）" if a.get("gigantamax_factor",false) else "极巨汤培养（极巨汤×1）","max_soup")
			var favorite:String=ecology.Entities.Berries.favorite_in_bag(ecology,a,Training.PLAYER)
			if favorite!="" and not Training.contained(a) and not ecology.Defense.active(a):trainer_menu_item("喂喜欢的"+ecology.individual.catalog.display_name("items",favorite),"partner_feed",favorite)
			if not a.is_egg and Training.Partner.reward_due(a,Training.PLAYER,"company",ecology.minute):
				trainer_menu_item("陪伴交流","world","greet")
			if not a.is_egg and Training.quiet(ecology,a) and Training.contact(ecology,Training.PLAYER,cell,a,3):trainer_menu_item("放归野外…","release_wild")
		elif a.get("custody","")=="wild" and a.hp>0:
			if human_fight.valid_target(self,a):
				trainer_menu_item("自身拳击","human","punch")
				trainer_menu_item("自身踢击","human","kick")
				var weapon:=Equipment.weapon(ecology,player_equipment)
				if not weapon.is_empty():trainer_menu_item("使用 "+str(weapon.name),"human","weapon")
				if human_fight.selected(self,"recipe").carrier!="self_heal":trainer_menu_item("自身当前配方","human","recipe")
				if player_native_actor().has("skill_chain"):trainer_menu_item("自身技能链","human","chain")
			var bag=Training.bag(ecology,Training.PLAYER)
			if Training.slot(ecology,Training.PLAYER)>=0 and (bag==null or bag.quantity(player_ball_choice)>0):trainer_menu_item("投掷精灵球","world","throw")
			if ecology.duel_of(picked)=="" and not ecology.Defense.active(a):
				trainer_menu_item("打招呼","world","greet")
				if Training.willingness(a,Training.PLAYER)>=0.65:trainer_menu_item("邀请加入","world","join")
			if uid!="" and not Training.contained(ecology.animals[uid]) and motor.is_empty():trainer_menu_item("指挥伙伴挑战","world","start")
		if not motor.is_empty():
			trainer_menu.add_separator()
			var sid:String=ecology.duel_of(uid)
			var session:Dictionary=ecology.duels[sid]
			if picked in session.ids and ecology.Realtime.Group.opposing(session,uid,picked):
				var member:Dictionary=ecology.animals[uid]
				if ecology.Realtime.TransformSkill.SpecialBattle.can_tera(ecology,session,member,Training.PLAYER):trainer_menu_item("太晶化","tera")
				if ecology.Realtime.TransformSkill.SpecialBattle.can_dynamax(ecology,session,member,Training.PLAYER):trainer_menu_item("极巨化","dynamax")
				if ecology.Realtime.TransformSkill.SpecialBattle.can_mega(ecology,session,member,Training.PLAYER):trainer_menu_item("Mega进化","mega")
				for move in player_skill_ids(member):
					var recipe:Dictionary=ecology.Realtime.Command.recipe_for(ecology,member,move)
					if not ecology.Realtime.Program.knows(ecology,member,recipe) or not ecology.Realtime.Program.venue_permits(session,str(recipe.get("base",""))):continue
					var z:Dictionary=ecology.Realtime.TransformSkill.SpecialBattle.z_choice(ecology,session,member,Training.PLAYER,recipe)
					if not z.is_empty():trainer_menu_item("Z · "+(trainer_move_name(move,uid) if str(z.move).begins_with("Z-") else special_move_label(z)),"z_move",move)
					trainer_menu_item("使用 "+trainer_move_name(move),"move",move)
					var mix:Dictionary=recipe.get("mix",{})
					var icon:=PlayerUI.type_icon(str(mix.keys()[0])) if not mix.is_empty() else null
					if icon!=null:trainer_menu.set_item_icon(trainer_menu.item_count-1,icon);trainer_menu.set_item_icon_max_width(trainer_menu.item_count-1,32)
			trainer_menu_item("快闪开！","evade");trainer_menu_item("拉开距离","retreat");trainer_menu_item("挡下来","guard")
	elif motor.is_empty():
		if target!="" and target!=uid and not Training.owned(ecology.animals[target],Training.PLAYER) and not Training.contained(ecology.animals[uid]):
			trainer_menu_item("挑战目标","start")
		else: return false
	else:
		if ecology.Realtime.TransformSkill.SpecialBattle.can_tera(ecology,ecology.duels[ecology.duel_of(uid)],ecology.animals[uid],Training.PLAYER):trainer_menu_item("太晶化","tera")
		if ecology.Realtime.TransformSkill.SpecialBattle.can_dynamax(ecology,ecology.duels[ecology.duel_of(uid)],ecology.animals[uid],Training.PLAYER):trainer_menu_item("极巨化","dynamax")
		if ecology.Realtime.TransformSkill.SpecialBattle.can_mega(ecology,ecology.duels[ecology.duel_of(uid)],ecology.animals[uid],Training.PLAYER):trainer_menu_item("Mega进化","mega")
		trainer_menu_item("快闪开！","evade")
		if ecology.Realtime.Cognition.ground_jump_possible(ecology,ecology.duels[ecology.duel_of(uid)],ecology.animals[uid]) or ecology.duels[ecology.duel_of(uid)].get("airborne_combat",false) or ecology.duels[ecology.duel_of(uid)].get("water_combat",false):
			trainer_menu_item("向上闪避 / 跃起","jump")
		trainer_menu_item("拉开距离","retreat")
		trainer_menu_item("反击","counter")
		trainer_menu_item("挡下来","guard")
		trainer_menu_item("停下","stop")
		trainer_menu.add_separator()
		for value in ecology.Realtime.Command.TACTICS:
			trainer_menu_item({"auto":"自由发挥","attack":"进攻","defend":"防守","withdraw":"保持距离"}[value],"tactic",value)
		trainer_menu.add_separator()
		for pair in [["自主择机","always"],["敌人靠近后","near"],["目标被束缚后","bound"],["自身受伤后","wounded"]]:
			trainer_menu_item(("✓ " if trainer_condition==pair[1] else "")+pair[0],"condition",pair[1])
	compact_context_popup(screen)
	return true
# Visible finite fieldwork resources use the existing resource intent.
# Revalidate on selection; historical coordinates alone cannot authorize loot.
func field_site_action(kind:String,uid:String)->bool:
	if not trainer_input_ready() or not is_ecology_map(map_id) or busy or ecology.biology_pending() or human_fight.active():return false
	var clue:Dictionary={}
	if kind=="field_relic":clue=ecology.LegacyWorld.relic_clue(ecology,cell)
	elif kind=="field_ore":clue=ecology.LegacyWorld.local_clue(ecology,cell)
	if clue.get("id","")!=uid or uid=="" or not ecology.resources.has(uid):
		player_feedback("线索已变化，请重新观察");return false
	player_auto_manual();player_nav_cancel()
	var action:="resource_build_storage" if kind=="field_relic" else "resource_material"
	player_intent={"kind":action,"uid":uid,"point":clue.p,"map":map_id,"world":ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
	var stock:int=int(ecology.resources[uid].stock)
	player_intent_clock=0.0;player_intent_tick(0.0)
	return not player_intent.is_empty() or (kind=="field_relic" and is_instance_valid(storage_view) and storage_view.visible) or (kind=="field_ore" and int(ecology.resources.get(uid,{}).get("stock",0))<stock)
func field_study(token:String)->bool:
	if not trainer_input_ready() or not is_ecology_map(map_id) or busy or ecology.biology_pending() or human_fight.active() or not native_avatar.active():return false
	var hero:Dictionary=native_avatar.body(self)
	if not Survival.surface_owner_at(ecology,hero,Training.PLAYER,cell) or hero.energy<4.0 or ecology.duel_of(hero.uid)!="":return false
	for row in ecology.LegacyWorld.study_sites(ecology,cell):
		if row.id!=token:continue
		var credit:String=region_active+"|"+token
		if credit.length()>246 or not fieldwork.mark_credit(ecology,"trail",credit,0):return false
		ecology.Profiles.Size.pay_energy(hero,hero.energy-4.0)
		var xp:int=ecology.Experience.grant(ecology,hero,hero.level,5.0,"fieldwork",false,{"site":row.resource})
		ecology.event("field_site_studied",hero.uid,{"owner":Training.PLAYER,"id":token,"resource":row.resource,"item":row.item,"cell":ecology.xy(row.p)})
		var witnesses:Array[String]=ecology.Experience.shared_observation(ecology,Training.PLAYER,cell,{},"field study "+row.kind,row.p,row.resource)
		native_avatar.publish(self);player_gesture("","work");live_save_dirty=true;live_view_dirty=true
		player_feedback(ecology.LegacyWorld.KINDS[row.kind]+" \u00b7 \u8ffd\u8e2a+1 \u00b7 "+str(xp)+" EXP \u00b7 "+str(witnesses.size())+"\u4f4d\u4f19\u4f34\u7559\u4e0b\u7ecf\u5386")
		_commit_autosave();return true
	return false
func field_open()->void:
	fieldwork.open(self)
	if not is_instance_valid(trainer_menu) or not trainer_menu.visible:return
	var added:=false
	if is_ecology_map(map_id):
		for study in ecology.LegacyWorld.study_sites(ecology,cell):
			trainer_menu_item("\u5b9e\u5730\u8003\u5bdf \u00b7 "+ecology.LegacyWorld.KINDS[study.kind]+" \u00b7 -4\u4f53\u529b","field_study",study.id);added=true
	var relic:Dictionary=ecology.LegacyWorld.relic_clue(ecology,cell) if is_ecology_map(map_id) else {}
	if not relic.is_empty():
		trainer_menu_item("前往废弃储物箱并打开","field_relic",str(relic.id));added=true
	var ore:Dictionary=ecology.LegacyWorld.local_clue(ecology,cell) if is_ecology_map(map_id) else {}
	if not ore.is_empty():
		trainer_menu_item("前往异光矿脉并采集","field_ore",str(ore.id));added=true
	var member:=trainer_battle_member()
	var seen:Dictionary={}
	for i in range(fieldwork.rows.size()):
		var row:Dictionary=fieldwork.rows[i]
		if not row.get("stale",false) and fieldwork.actor_domain(row.kind) and ecology.animals.has(row.id):
			var observed_actor:Dictionary=ecology.animals[row.id]
			var acclaim:String=ecology.Combat.Traits.acclaim(observed_actor)
			if acclaim!="" and Training.physical_contact(ecology,cell,observed_actor,18):
				for j in range(trainer_menu_rows.size()):
					var option:Dictionary=trainer_menu_rows[j]
					if option.kind=="field" and str(option.value)==str(i):
						var index:int=trainer_menu.get_item_index(j)
						if index>=0:trainer_menu.set_item_text(index,trainer_menu.get_item_text(index)+" · "+acclaim);added=true
		if not seen.has(row.id) and field_spar_ready(row,member):
			var target:Dictionary=ecology.animals[row.id]
			trainer_menu_item("尝试友好切磋 · "+ecology.Profiles.name_of(target.species_id)+" Lv.%d"%int(target.level),"field_spar",str(i));seen[row.id]=true;added=true
		if row.kind not in ["shiny","talented"] or row.get("stale",false) or row.get("observed",false) or int(row.distance)>6:continue
		trainer_menu_item("退至观察距离 · "+str(row.label),"field_standoff",str(i));added=true
	if added:trainer_menu.reset_size();trainer_menu.popup_centered()
func field_spar_ready(row:Dictionary,member:String)->bool:
	if row.get("stale",false) or not fieldwork.actor_domain(row.kind) or not ecology.animals.has(member) or not ecology.animals.has(row.id):return false
	var a:Dictionary=ecology.animals[member];var b:Dictionary=ecology.animals[row.id]
	if not Training.owned(a,Training.PLAYER) or Training.contained(a) or b.get("custody","")!="wild" or b.species_id=="HUMAN" or b.is_egg:return false
	return Training.physical_contact(ecology,cell,b,18) and ecology.Combat.trainer_challenge_ready(ecology,a) and ecology.Combat.trainer_challenge_ready(ecology,b)
func field_standoff(slot:int)->void:
	# Route only from the witnessed location on the menu. The actual actor
	# may move, flee or become obscured; never chase its unseen coordinates.
	var row:Dictionary=fieldwork.rows[slot]
	if row.kind not in ["shiny","talented"] or row.get("stale",false) or fieldwork.owner!=ecology.get_instance_id() or human_fight.active():return
	var witnessed:Vector2i=row.p
	var options:Array[Vector2i]=[]
	for y in range(-8,9):
		for x in range(-8,9):
			if absi(x)+absi(y) not in [7,8]:continue
			var p:=witnessed+Vector2i(x,y)
			if not player_nav_in_bounds(p) or not ecology.walkable(p):continue
			if not ecology.Habitat.sight_clear(ecology,Vector3(p.x*32,p.y*32,16),Vector3(witnessed.x*32,witnessed.y*32,8)):continue
			options.append(p)
	options.sort_custom(func(p,q):return p.distance_squared_to(cell)<q.distance_squared_to(cell))
	player_nav_cancel()
	for p in options.slice(0,6):
		var goal:=player_nav_choose(p)
		if goal.x<0 or ecology.distance(goal,witnessed) not in [7,8]:continue
		player_nav_goal=goal;player_nav_world=ecology.get_instance_id();player_nav_map=map_id
		fieldwork.focus=row;player_feedback("退至目击地点外的观察距离，抵达后按 F；目标仍可能离开");return
	player_nav_cancel();player_feedback("附近没有可达观察位置，请手动绕行")
func field_menu_action(kind:String,slot:int)->void:
	if slot<0 or slot>=fieldwork.rows.size():return
	if kind=="field_standoff":field_standoff(slot);return
	var row:Dictionary=fieldwork.rows[slot].duplicate()
	if kind=="field_watch" and row.kind=="hunt":row.kind="watch"
	var rule:Dictionary=fieldwork.rule_for(row.kind)
	var landscape:bool=rule.get("run","") in ["observe_trace","observe_portal","observe_site","work_nest"]
	var shared:bool=kind in ["field","field_watch"] and (landscape or rule.get("observe",false) and rule.get("domain","")=="actor") and not row.get("stale",false) and not row.get("observed",false)
	var key:String=fieldwork.key(row,ecology) if shared else ""
	var before:int=fieldwork.state.recent.get(key,-1)
	fieldwork.choose(self,slot,kind=="field_ball",kind=="field_watch",kind=="field_medicine",kind=="field_offer",kind=="field_challenge",kind=="field_stray_ball",kind=="field_truce",0 if kind=="field_support_0" else 1 if kind=="field_support_1" else -1,kind=="field_adopt",kind=="field_approach")
	var after:int=fieldwork.state.recent.get(key,-1)
	if shared and after>ecology.minute and after!=before:
		var target:Dictionary={} if landscape else ecology.animals.get(row.id,{})
		var witnesses:Array[String]=ecology.Experience.shared_observation(ecology,Training.PLAYER,cell,target,"共同观察 · "+str(row.label),row.p if landscape else null,str(row.id) if landscape else "")
		if not witnesses.is_empty():
			live_save_dirty=true;live_view_dirty=true
			player_feedback(ecology_view.interaction_notice+" · "+"、".join(witnesses.map(func(uid):return ecology.Profiles.name_of(ecology.animals[uid].species_id)))+" 留下共同经历")
		elif not Training.team(ecology,Training.PLAYER).is_empty():
			player_feedback(ecology_view.interaction_notice+" · 伙伴未参与：下次让伙伴在场、靠近并看见目标")
func trainer_context_selected(index:int)->void:
	if not trainer_input_ready() or index<0 or index>=trainer_menu_rows.size(): return
	player_auto_manual()
	var item:Dictionary=trainer_menu_rows[index]
	if item.kind=="world_decor":
		var p:Vector2i=player_resource_cell
		var selected_portal:String=trainer_menu_target.trim_prefix("@portal:") if trainer_menu_target.begins_with("@portal:") else ""
		var decor:Dictionary={"kind":"portal" if selected_portal!="" else "nest","id":selected_portal if selected_portal!="" else trainer_menu_target.trim_prefix("@nest:"),"point":p,"map":map_id,"world":ecology.get_instance_id()}
		if not ecology.inside(p):return
		if item.value=="inspect":
			if selected_portal!="" and not player_decor_live(decor):
				# A sealed mountain mouth is still observable, but cannot grant
				# travel until the original physical portal opens.
				ecology_view.inspect_at(p)
				player_feedback(ecology_view.interaction_notice)
			elif not player_decor_inspect(decor):player_feedback("巢穴或洞口状态已变化")
			return
		if not player_decor_live(decor):
			player_feedback("原洞口已关闭，或目标巢穴已变化，不能按旧图像进入")
			return
		if selected_portal!="" and item.value=="enter" and cell==p:
			if not mountain_portal():player_feedback("洞口当前无法进入；检查战斗、入口状态或玩家位置")
			return
		player_nav_cancel()
		var goal:Vector2i=player_nav_choose(p)
		if goal.x<0 or (selected_portal!="" and goal!=p) or (selected_portal=="" and ecology.distance(goal,p)>1):
			player_nav_cancel();player_feedback("目前无法合法抵达洞口或巢穴附近，未移动或传送角色")
			return
		player_nav_goal=goal;player_nav_world=ecology.get_instance_id();player_nav_map=map_id
		player_decor_pending=decor
		player_feedback("正在沿真实路径前往洞口，抵达后尝试进入" if selected_portal!="" else "正在沿真实路径前往巢穴，抵达后观察")
		return
	if item.kind=="max_soup":
		var uid:String=trainer_menu_target
		var actor:Dictionary=ecology.animals.get(uid,{})
		if actor.is_empty() or busy or not Training.owned(actor,Training.PLAYER) or not Training.contact(ecology,Training.PLAYER,cell,actor,4):
			player_feedback("极巨汤需要选中身边、属于当前训练家的合适宝可梦");return
		var soup:Dictionary=ecology.Realtime.TransformSkill.SpecialBattle.max_soup(ecology,Training.PLAYER,uid)
		if not soup.get("ok",false):
			player_feedback("极巨汤无法使用：目标可能正在战斗、不适用超极巨化或材料不足");return
		live_save_dirty=true;live_view_dirty=true
		player_feedback("已用极巨汤取消超极巨资质" if not soup.get("factor",false) else "已用极巨汤培养超极巨资质，战斗中仍需合法极巨化")
		if is_instance_valid(player_bag_view) and player_bag_view.visible:player_bag_view.refresh(true)
		return
	if item.kind=="field_study":
		if not field_study(str(item.value)):player_feedback("\u73b0\u5730\u8bc1\u636e\u6216\u4f53\u529b\u4e0d\u8db3")
		return
	if item.kind in ["field_relic","field_ore"]:
		field_site_action(item.kind,str(item.value));return
	if item.kind=="field_spar":
		var slot:=int(item.value);var member:=trainer_battle_member()
		if slot<0 or slot>=fieldwork.rows.size() or fieldwork.owner!=ecology.get_instance_id() or not field_spar_ready(fieldwork.rows[slot],member):player_feedback("个体状态或可见条件已变化，请重新观察");return
		# Reuse normal approach, command hearing, willingness and combat
		# authorization. The menu never constructs or forces a session.
		player_order("start",fieldwork.rows[slot].id,member);return
	if item.kind in ["field","field_ball","field_watch","field_medicine","field_offer","field_challenge","field_stray_ball","field_truce","field_support_0","field_support_1","field_adopt","field_approach","field_standoff"]:
		var slot:=int(item.value)
		if slot<0 or slot>=fieldwork.rows.size():return
		if busy or ecology.biology_pending():
			var receipt:=trainer_buffer("field",item.kind,"",item.value,"",fieldwork.rows[slot].duplicate(true))
			player_feedback("等待当前生态结算后行动" if receipt.ok else "操作队列已满，请重新观察")
		else:
			for i in range(trainer_input_queue.size()-1,-1,-1):
				if trainer_input_queue[i].channel=="field":trainer_input_queue.remove_at(i)
			field_menu_action(item.kind,slot)
		return
	if item.kind=="body_item":
		if not ecology.animals.has(trainer_menu_target):return
		var ok:bool=ecology.Meat.collect_held(ecology,ecology.animals[trainer_menu_target],cell,item.value,Training.PLAYER)
		player_feedback("已拾取携带道具" if ok else "请靠近遗骸或清理背包")
		return
	if item.kind=="body_material":
		if not ecology.animals.has(trainer_menu_target):return
		var n:int=ecology.Meat.collect_material(ecology,ecology.animals[trainer_menu_target],cell,item.value,Training.PLAYER)
		player_feedback("已拾取 x%d"%n if n>0 else "请靠近遗骸或清理背包")
		return
	if item.kind in ["resource","water_resource"]:
		var target_id:String=ecology.Entities.Basins.id_at(ecology,player_resource_cell) if item.kind=="water_resource" else trainer_menu_target
		if target_id=="":return
		player_nav_cancel()
		player_intent={"kind":item.value,"uid":target_id,"point":player_resource_cell,"map":map_id,"world":ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		player_intent_clock=0.0;player_intent_tick(0.0);return
	if item.kind=="build_layer":
		var bits:PackedStringArray=str(item.value).split("|",false,1)
		if bits.size()!=2:return
		player_nav_cancel()
		player_intent={"kind":"resource_build_"+str(bits[0]),"uid":bits[1],"point":player_resource_cell,"map":map_id,"world":ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		player_intent_clock=0.0;player_intent_tick(0.0);return
	if item.kind=="trainer_progress":
		player_feedback(ecology.HumanNPC.Adventure.label(player_native_actor()));return
	if item.kind=="trainer_challenge_cancel":
		var cancelled:bool=ecology.HumanNPC.Adventure.cancel(ecology,player_native_actor())
		player_feedback("\u5df2\u7ed3\u675f\u6311\u6218" if cancelled else "\u6218\u6597\u8fdb\u884c\u4e2d\u65e0\u6cd5\u53d6\u6d88")
		if cancelled:live_save_dirty=true;_commit_autosave()
		return
	if item.kind in ["trainer_contest","trainer_official"]:
		var hero:Dictionary=player_native_actor();var other:Dictionary=ecology.animals.get(trainer_menu_target,{})
		var is_official:bool=item.kind=="trainer_official"
		var rematch:bool=item.value.get_slice("|",0)=="repeat"
		var member:String=item.value.get_slice("|",1) if is_official and item.value.contains("|") else trainer_menu_member
		if is_official and member!="":
			var scope:Dictionary=ecology.HumanNPC.Adventure.official(ecology,hero,other,rematch)
			if scope.is_empty() or member not in ecology.HumanNPC.Adventure.ready_members(ecology,scope.first):
				player_feedback("该伙伴已失去挑战资格");return
			player_party_select(member)
		var ok:bool=not busy and ecology.HumanNPC.contest_start(ecology,hero,other,member,is_official,rematch)
		if not ok and not busy and is_official and ecology.HumanNPC.prepare_challenge(ecology,hero,other,rematch,member):
			player_feedback("\u6b63\u5728\u51c6\u5907\u66ff\u8865\uff0c\u8bf7\u5728\u5ba4\u5185\u4e2d\u592e\u653e\u51fa\u4f19\u4f34")
			live_save_dirty=true;live_view_dirty=true;_commit_autosave();return
		if not ok and not busy and not is_official and ecology.HumanNPC.prepare_rival(ecology,hero,other,trainer_menu_member):
			player_feedback("对手正在准备伙伴，请放出自己的伙伴后再挑战")
			live_save_dirty=true;live_view_dirty=true;_commit_autosave();return
		player_feedback("切磋开始：使用原有战斗指挥" if ok else "双方需在场、伙伴已放出且健康愿战")
		if ok:live_save_dirty=true;live_view_dirty=true;_commit_autosave()
		return
	if item.kind=="trade":open_trade(trainer_menu_target);return
	if item.kind in ["faction_talk","faction_join","faction_leave","faction_priority","faction_merge"]:
		var hero:Dictionary=player_native_actor();var other:Dictionary=ecology.animals.get(trainer_menu_target,{})
		var D=ecology.Tribes.Diplomacy
		var ok:bool=false
		if item.kind=="faction_talk":ok=D.parley(ecology,hero,other)
		elif item.kind=="faction_join":ok=D.organize(ecology,hero,other)!=""
		elif item.kind=="faction_merge":ok=D.merge(ecology,hero,other)
		elif item.kind=="faction_priority":ok=D.available(ecology,hero,other) and ecology.Tribes.group_of(ecology,hero.uid)==ecology.Tribes.group_of(ecology,other.uid) and D.prioritize(ecology,hero,item.value)
		else:ok=D.depart(ecology,hero)
		player_feedback(("合作意愿提升" if item.kind=="faction_talk" else "聚落成员已更新") if ok else "需要双方在场、空闲且愿意合作；请稍后再商谈")
		if ok:live_save_dirty=true;_commit_autosave()
		return
	if item.kind=="field_rumor":player_feedback(fieldwork.npc_rumor(self,trainer_menu_target));return
	if item.kind=="handover":
		var member:=trainer_menu_member;var receiver:=trainer_menu_target;var world_id:int=ecology.get_instance_id()
		var confirm:=ConfirmationDialog.new()
		confirm.title="确认托付";confirm.dialog_text="伙伴将加入熟悉的训练家队伍。原有经历与原训练家记录保留，新关系独立发展。"
		add_child(confirm)
		confirm.confirmed.connect(func():
			if ecology!=null and ecology.get_instance_id()==world_id and trainer_input_ready() and Training.handover(ecology,cell,member,receiver):
				player_party_key="";live_save_dirty=true;player_feedback("伙伴已自愿托付，经历保留")
			else:player_feedback("无法托付：双方必须在场、空闲且伙伴愿意")
			confirm.queue_free())
		confirm.canceled.connect(confirm.queue_free);confirm.popup_centered();return
	if item.kind=="release_wild":
		var uid:=trainer_menu_target;var world_id:int=ecology.get_instance_id()
		var confirm:=ConfirmationDialog.new()
		confirm.title="确认放归";confirm.dialog_text="放归后将失去该伙伴的队伍位置和精灵球归属，但它仍真实生活在生态中。"
		add_child(confirm)
		confirm.confirmed.connect(func():
			if ecology!=null and ecology.get_instance_id()==world_id and trainer_input_ready() and Training.release_to_wild(ecology,Training.PLAYER,cell,uid):
				player_party_key="";live_save_dirty=true;player_feedback("已放归野外，原有经历保留")
			else:player_feedback("无法放归：请靠近并等待伙伴空闲")
			confirm.queue_free())
		confirm.canceled.connect(confirm.queue_free);confirm.popup_centered();return
	if item.kind=="research":player_research_open(trainer_menu_target);return
	if item.kind=="partner_feed":player_order("partner_feed",trainer_menu_target,"",item.value);return
	if item.kind=="partner_training":
		var uid:String=item.value
		if Training.owned(ecology.animals.get(uid,{}),Training.PLAYER):player_research_open(uid)
		return
	if item.kind=="human":cancel_craft("制作中断，未扣除材料");player_order("human_attack",trainer_menu_target,"",item.value);return
	if item.kind=="rampage":
		if is_instance_valid(ecology_view):ecology_view.selected=trainer_menu_target
		player_rampage_toggle();return
	if item.kind=="world":
		if item.value=="mode":trainer_notice("mode",trainer_action("mode",trainer_menu_target))
		else:player_order(item.value,trainer_menu_target,trainer_menu_member,player_ball_choice)
		return
	if trainer_battle_member()!=trainer_menu_member:return
	if item.kind=="condition":
		trainer_condition=item.value; trainer_panel_key=""; trainer_panel_clock=0.0; return
	trainer_battle_notice(item.kind,item.value,trainer_battle_action(item.kind,item.value,trainer_menu_target if item.kind in ["start","move","z_move"] else "",trainer_condition if item.kind in ["move","z_move"] else "always",trainer_menu_member))
	trainer_panel_key=""; trainer_panel_clock=0.0
func _unhandled_input(event:InputEvent)->void:
	if simulation_owner.active():get_viewport().set_input_as_handled();return
	if player_bag_open():return
	if not event is InputEventMouseButton or not event.pressed:return
	if build_mode!="" and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		queue_build(build_point(event.position),event.shift_pressed);get_viewport().set_input_as_handled();return
	if event.button_index==MOUSE_BUTTON_LEFT and trainer_input_ready():
		var uid:=trainer_pick(event.position)
		if uid!="":
			if event.double_click and is_ecology_map(map_id):player_order("inspect",uid)
			get_viewport().set_input_as_handled()
	elif event.button_index==MOUSE_BUTTON_RIGHT:
		if event.shift_pressed:
			if trainer_context(event.position):get_viewport().set_input_as_handled()
		elif player_material_menu(event.position):get_viewport().set_input_as_handled()
		elif trainer_pick(event.position,false)!="" and trainer_context(event.position,true):
			get_viewport().set_input_as_handled()
		elif player_resource_menu(event.position):get_viewport().set_input_as_handled()
		elif player_click_move(event.position):get_viewport().set_input_as_handled()
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and trainer_input_ready():
		player_zoom=clampf(player_zoom*(1.12 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.12),0.8,1.8)
		camera.zoom=Vector2.ONE*player_zoom;get_viewport().set_input_as_handled()
func player_skill_ids(a:Dictionary)->Array:
	var moves:Array=a.moves.map(func(slot):return str(slot.id))
	var program=ecology.Realtime.Program
	var active:Dictionary=a.get("skill_research",{})
	if not active.is_empty() and active.get("equipped",false):
		var custom:String="recipe:"+program.recipe_key(active.recipe)
		if not ecology.Realtime.Command.recipe_for(ecology,a,custom).is_empty():moves.append(custom)
	for p in program.chain_leaves(a.skill_chain) if a.has("skill_chain") else []:
		var custom:String="recipe:"+program.recipe_key(p)
		if custom not in moves and not program.native_valid(ecology,p) and not ecology.Realtime.Command.recipe_for(ecology,a,custom).is_empty():moves.append(custom)
	return moves
func player_battle_bar(parent:VBoxContainer,caption:String,texture:Texture2D)->ProgressBar:
	var row:=HBoxContainer.new();parent.add_child(row)
	var label:=Label.new();label.text=caption;label.custom_minimum_size.x=25;row.add_child(label)
	var bar:=ProgressBar.new();bar.show_percentage=false;bar.custom_minimum_size=Vector2(136,9);bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(bar)
	var fill:=StyleBoxTexture.new();fill.texture=texture;bar.add_theme_stylebox_override("fill",fill)
	var back:=StyleBoxFlat.new();back.bg_color=Color("415263");bar.add_theme_stylebox_override("background",back)
	return bar
func player_hp_art(band:int)->Texture2D:
	var key:="hpband:"+str(band)
	if not PlayerUI.textures.has(key):
		var atlas:=AtlasTexture.new();atlas.atlas=PlayerUI.texture("hp");atlas.region=Rect2(0,band*6,96,6);PlayerUI.textures[key]=atlas
	return PlayerUI.textures[key]
func trainer_panel_update()->void:
	var member:=trainer_battle_member() if ecology!=null and (is_ecology_map(map_id) or is_cave_map(map_id)) else ""
	if not player_hud_enabled or primary_panel_open() or build_mode!="" or member=="" or (not is_instance_valid(cave_view) and (not is_instance_valid(ecology_view) or not ecology_view.hud_canvas.visible)):
		if is_instance_valid(trainer_panel): trainer_panel.hide()
		return
	var a:Dictionary=ecology.animals[member]
	var sid:String=ecology.duel_of(member)
	var motor:Dictionary={}
	if sid!="" and ecology.duels[sid].phase=="realtime": motor=ecology.duels[sid].rt.motors[member]
	var active:=not motor.is_empty()
	if not active:
		trainer_panel_key=""
		if is_instance_valid(trainer_panel):trainer_panel.hide()
		return
	var moves:Array=player_skill_ids(a)
	if not is_instance_valid(trainer_panel):
		trainer_panel_layer=CanvasLayer.new()
		trainer_panel_layer.layer=20
		add_child(trainer_panel_layer)
		trainer_panel=PanelContainer.new()
		trainer_panel.theme=player_ui_theme
		var frame:=PlayerUI.compact_skin()
		for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:frame.set_content_margin(side,6)
		trainer_panel.add_theme_stylebox_override("panel",frame)
		trainer_panel_layer.add_child(trainer_panel)
		var box:=VBoxContainer.new();box.add_theme_constant_override("separation",3)
		trainer_panel.add_child(box)
		var head:=HBoxContainer.new();box.add_child(head)
		trainer_panel_portrait=TextureRect.new();trainer_panel_portrait.custom_minimum_size=Vector2(36,36);trainer_panel_portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;trainer_panel_portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;trainer_panel_portrait.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;head.add_child(trainer_panel_portrait)
		trainer_panel_status=Label.new()
		trainer_panel_status.add_theme_font_size_override("font_size",14);trainer_panel_status.size_flags_horizontal=Control.SIZE_EXPAND_FILL;trainer_panel_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;trainer_panel_status.custom_minimum_size.x=178
		head.add_child(trainer_panel_status)
		trainer_panel_hp=player_battle_bar(box,"HP",player_hp_art(0))
		trainer_panel_sp=player_battle_bar(box,"SP",PlayerUI.stamina_texture());trainer_panel_sp.max_value=100.0
		trainer_panel_hp_skin=trainer_panel_hp.get_theme_stylebox("fill")
		trainer_panel_portrait_id="";trainer_panel_hp_band=-1
		trainer_panel_buttons=VBoxContainer.new();trainer_panel_buttons.add_theme_constant_override("separation",3)
		box.add_child(trainer_panel_buttons)
		trainer_panel_key=""
	var pending:Dictionary=motor.get("trainer_order",{})
	var tactic:Dictionary={"auto":"自由发挥","attack":"进攻","defend":"防守","withdraw":"保持距离"}
	var states:Dictionary={"ready":"准备","windup":"蓄力","dash":"释放","recovery":"恢复","evade":"闪避"}
	var selected:String=trainer_target()
	var label:String=ecology.Profiles.name_of(a.species_id)
	var form:Dictionary=ecology.Realtime.TransformSkill.SpecialBattle.state(ecology,a)
	if form.get("kind")=="mega":label="Mega "+label
	elif form.get("kind")=="dynamax":label=("超极巨 " if form.has("form") else "极巨 ")+label
	elif form.get("kind")=="tera":label="太晶 "+label
	if trainer_panel_portrait_id!=a.species_id:
		trainer_panel_portrait_id=a.species_id;trainer_panel_portrait.texture=PlayerUI.party_icon(a.species_id)
	var maximum:float=maxf(1.0,ecology.Vitals.maximum(a))
	trainer_panel_hp.max_value=maximum;trainer_panel_hp.value=a.hp;trainer_panel_sp.value=a.energy
	var band:=0 if float(a.hp)/maximum>0.5 else 1 if float(a.hp)/maximum>0.2 else 2
	if band!=trainer_panel_hp_band:trainer_panel_hp_band=band;trainer_panel_hp_skin.texture=player_hp_art(band)
	trainer_panel_status.text="%s  HP %d/%d  SP %d%%  |  %s"%[label,a.hp,ecology.Vitals.maximum(a),int(a.energy), "球内" if Training.contained(a) else states.get(motor.get("phase"),"备战")]
	if active:
		trainer_panel_status.text+="\n战术："+tactic.get(motor.get("trainer_tactic","auto"),"自由发挥")
		if not pending.is_empty(): trainer_panel_status.text+="  |  指令："+(trainer_move_name(pending.move) if pending.kind=="move" else {"evade":"闪开","stop":"停下","retreat":"撤离","jump":"跃起","guard":"防御","counter":"反击"}.get(pending.kind,pending.kind))
	else:
		trainer_panel_status.text+="\nTab切换伙伴 · 点击野生目标后挑战"
	var key:=member+"|"+sid+"|"+str(ecology.Realtime.TransformSkill.SpecialBattle.state(ecology,a))+"|"+str(active)+"|"+str(Training.contained(a))+"|"+str(moves)+"|"+selected+"|"+str(motor.get("trainer_tactic","auto"))
	if key!=trainer_panel_key:
		trainer_panel_key=key
		for child in trainer_panel_buttons.get_children():
			trainer_panel_buttons.remove_child(child); child.queue_free()
		if not active:
			var row:=HBoxContainer.new(); trainer_panel_buttons.add_child(row)
			var start_button:=trainer_ui_button(row,"挑战","start")
			start_button.disabled=Training.contained(a) or selected=="" or selected==member or sid!=""
		else:
			var moves_grid:=GridContainer.new(); moves_grid.columns=2; trainer_panel_buttons.add_child(moves_grid)
			for move in moves:
				var button:=trainer_ui_button(moves_grid,trainer_move_name(move),"move",move)
				var recipe:Dictionary=ecology.Realtime.Command.recipe_for(ecology,a,move)
				button.disabled=not ecology.Realtime.Program.knows(ecology,a,recipe) or not ecology.Realtime.Program.venue_permits(ecology.duels[sid],str(recipe.get("base","")))
				button.set_meta("move_id",move)
				button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
				button.custom_minimum_size.x=132
				var mix:Dictionary=recipe.get("mix",{})
				button.icon=PlayerUI.type_icon(str(mix.keys()[0])) if not mix.is_empty() else null
				button.add_theme_constant_override("icon_max_width",36)
				if button.disabled:button.tooltip_text="尚未掌握或当前环境无法使用"
			var reaction:=HBoxContainer.new(); trainer_panel_buttons.add_child(reaction)
			for pair in [["闪避","evade"],["防御","guard"],["停下","stop"]]:
				trainer_ui_button(reaction,pair[0],pair[1])
			var strategies:=OptionButton.new(); strategies.focus_mode=Control.FOCUS_NONE;strategies.add_theme_font_size_override("font_size",13)
			var choices:Array=ecology.Realtime.Command.TACTICS
			for value in choices: strategies.add_item(tactic[value])
			strategies.select(maxi(0,choices.find(motor.get("trainer_tactic","auto"))))
			strategies.item_selected.connect(func(i:int):
				var value:String=choices[i]
				trainer_battle_notice("tactic",value,trainer_battle_action("tactic",value))
				trainer_panel_clock=0.0
			)
			trainer_panel_buttons.add_child(strategies)
			var hint:=Label.new()
			hint.text="右键敌人：招式与战术"
			hint.add_theme_font_size_override("font_size",12)
			trainer_panel_buttons.add_child(hint)
	var grid:GridContainer=trainer_panel_buttons.get_child(0)
	for btn in grid.get_children():
		var move:String=btn.get_meta("move_id","")
		if move=="":continue
		var stamina=ecology.Realtime.Stamina
		var recipe:Dictionary=ecology.Realtime.Command.recipe_for(ecology,a,move)
		var base_move:String=recipe.get("base",move)
		var cd:int=stamina.cooldown(a,base_move)
		var paid_cost:int=ecology.Realtime.Program.Energy.battle_cost(ecology,a,recipe) if not recipe.is_empty() else stamina.cost(base_move)
		var cost:float=float(paid_cost)/stamina.UNIT
		var waiting:bool=pending.get("kind")=="move" and pending.get("move")==move
		btn.text=trainer_move_name(move)+(" · 待命" if waiting else " · %.1fs"%(float(cd)/60.0) if cd>0 else " · SP不足" if stamina.units(a)<paid_cost else "")
		btn.disabled=not ecology.Realtime.Program.knows(ecology,a,recipe) or not ecology.Realtime.Program.venue_permits(ecology.duels[sid],base_move)
		btn.tooltip_text=("当前环境或身体无法施展" if btn.disabled else "消耗 %.1f SP · 可预先下令"%cost)
		if move.begins_with("recipe:") and not recipe.is_empty():btn.tooltip_text=ecology.Realtime.Program.describe(recipe)+"\n"+btn.tooltip_text
		if not recipe.is_empty():
			var factor:float=ecology.Realtime.Program.Energy.factor(ecology,a,recipe)
			if factor>1.0:btn.tooltip_text+="\n同耗输出 +%.1f%%"%((factor-1.0)*100.0)
	trainer_panel.reset_size()
	trainer_panel.show()
	trainer_panel.position=Vector2(12,maxf(12,get_viewport().get_visible_rect().size.y-trainer_panel.size.y-100))

func _process(delta:float)->void:
	if not simulation_try_acquire():
		simulation_held_frames+=1
		if orbit_mouse and independent_render_enabled:orbit_flush_input()
		simulation_render_frame(delta)
		simulation_visual_elapsed+=delta
		return
	delta+=simulation_visual_elapsed;simulation_visual_elapsed=0.0
	simulation_replay()
	fieldwork.consume(self)
	if orbit_mouse and (not input_enabled or primary_panel_open() or not orbit_available()):orbit_capture(false)
	orbit_flush_input()
	if observation_mode:
		if ecology!=null and is_instance_valid(ecology_view):
			super._process(delta)
			refresh_climate_visual()
		return
	if player_bag_pending!=0:
		if ecology==null or ecology.get_instance_id()!=player_bag_pending or not trainer_input_ready():player_bag_pending=0
		elif not ecology.biology_pending() and not busy:
			player_bag_pending=0;player_bag_toggle()
	if player_bag_open() and (player_bag_view.world!=ecology or not region_pending.is_empty()):player_bag_close()
	if is_instance_valid(player_energy_view) and player_energy_view.visible and (player_energy_view.world!=ecology or not region_pending.is_empty()):player_energy_view.hide()
	var phase_start:=Time.get_ticks_usec() if frame_profile_enabled else 0
	if not region_wild_pending.is_empty():
		var remote:bool=region_wild_pending.get("async",false)
		pump_wild_transition()
		if simulation_owner.active():return
		if not remote:
			if ecology_clock_enabled and ecology!=null:
				var now:=Time.get_ticks_usec()
				var elapsed:float=float(now-live_clock_wall_usec)/1000000.0 if live_clock_wall_usec>0 else delta
				live_clock_wall_usec=now
				ecology.rt_fraction+=requested_ecology_seconds(elapsed)
				sample_live_speed(elapsed,0)
			# The simulation boundary is locked, not the renderer. Keep the
			# existing presentation alive while native validation is isolated.
			if is_instance_valid(ecology_view):ecology_view.embedded_visual_tick(delta)
			sync_native_orbit_depth()
			profile_frame_stage("wild_transition",phase_start);return
	if not region_pending.is_empty():
		pump_region_travel();profile_frame_stage("region_travel",phase_start);return
	pump_trainer_input()
	# A queued research write gets the next completed biological boundary.
	# Do not start another tick first, and do not drain accumulated clock
	# debt synchronously. Retain the ordinary wall-clock accounting.
	var had_research_boundary:bool=is_instance_valid(ecology_view) and not ecology_view.research_pending.is_empty() and ecology.biology_pending()
	var defer_tick:bool=is_instance_valid(ecology_view) and not ecology_view.pump_research_action(2000)
	if had_research_boundary and not ecology.biology_pending():live_view_dirty=true;live_save_dirty=true
	var ready_resource:bool=not player_intent.is_empty() and (player_intent.kind.begins_with("resource_") or player_intent.kind=="human_attack") and player_intent.world==ecology.get_instance_id() and player_intent.map==map_id and player_intent_ready(player_intent,cell)
	var motion_due:=player_motion_due()
	if not defer_tick and (motion_due or ready_resource or not trainer_input_queue.is_empty() or not survival_food_pending.is_empty() or not human_pending.is_empty() or human_fight.active() or not gear_pending.is_empty() or not build_pending.is_empty() or not craft_job.is_empty() and ecology.minute>=int(craft_job.started)+int(craft_job.duration)) and ecology.biology_pending():
		defer_tick=not ecology.advance_biology(2000)
		if not defer_tick:live_view_dirty=true;live_save_dirty=true
	if not defer_tick:
		pump_trainer_input()
		sync_player_needs();pump_player_food()
		pump_human()
		pump_gear()
		pump_build()
		if ready_resource:player_intent_tick(0.0)
		human_clock_fraction+=minf(delta,0.12)*60.0
		var ticks:=floori(human_clock_fraction);human_clock_fraction-=ticks
		if not native_avatar.active() and ticks>0 and (player_skills.skill_clock.delay>0 or not player_skills.skill_clock.cooldowns.is_empty()):
			Human.Stamina.advance_clock(Human.projection(player_skills,player_survival),ticks)
		human_fight.step(self,delta)
		if native_avatar.active():native_avatar.sync_control(self)
		# Admit manual or queued navigation at the same complete publication
		# boundary as the other gameplay writes, before another tick starts.
		if motion_due and not ecology.biology_pending():_physics_process(0.0)
		# Navigation can start a transfer inside this frame, after the
		# earlier region_pending gate. Do not advance the source again
		# after the destination's catch-up clock has been captured.
		if not region_pending.is_empty():
			live_clock_wall_usec=0
			return
		if native_avatar.active():
			if auto_player.enabled:
				var a:Dictionary=native_avatar.body(self)
				auto_player.status="原生自主行动 · "+str(a.get("activity","idle"))
		elif build_mode=="" and not (is_instance_valid(storage_view) and storage_view.visible) and not (is_instance_valid(pc_view) and pc_view.visible):auto_player.tick(self,delta)
		# Submit UI transaction deltas before the native world consumes its tick.
		if native_avatar.active():native_avatar.push_ui(self)
	if not region_pending.is_empty():
		live_clock_wall_usec=0
		return
	live_clock_deferred=defer_tick
	super._process(delta)
	live_clock_deferred=false
	if native_avatar.active():native_avatar.sync_view(self)
	orbit_pump_grid_intent()
	if is_instance_valid(ecology_view) and orbit_continuous:
		var h:float=OrbitProjection.height(ecology,cell)
		if native_avatar.active():h+=ecology.Motor.point3(ecology,native_avatar.body(self)).z
		ecology_view.orbit_depth(player,h)
	if orbit_available() and camera.limit_left!=-10000000:orbit_center()
	orbit_player_visibility()
	phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
	region_surface_tick(delta)
	profile_frame_stage("region_surface",phase_start)
	phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
	sync_native_orbit_depth()
	profile_frame_stage("orbit_depth",phase_start)
	sync_player_needs()
	pump_trainer_input()
	tick_trainer_ball(delta)
	fieldwork.consume(self)
	player_custody_tick();refresh_climate_visual();refresh_camp(delta);refresh_player_hud(delta)
	if build_mode!="":update_build_preview()
	phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
	if ecology_clock_enabled and not autosave_suspended:
		pump_region_migration(delta)
		profile_frame_stage("migration",phase_start)
		if simulation_owner.active():return
		phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
		if region_offscreen_enabled and region_wild_pending.is_empty():pump_region_background(delta)
		profile_frame_stage("remote",phase_start)
	phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
	trainer_panel_clock-=delta
	if trainer_panel_clock<=0.0:
		trainer_panel_clock=0.15
		trainer_receipt_feedback();trainer_panel_update()
		if ecology!=null and not observation_mode and not busy and not primary_panel_open():fieldwork.hint(self)
	profile_frame_stage("trainer_panel",phase_start)
	simulation_submit()

func trainer_battle_member()->String:
	if ecology==null: return ""
	var ids:=Training.team(ecology,Training.PLAYER)
	if ids.is_empty(): return ""
	if is_instance_valid(ecology_view) and ecology_view.selected in ids and not ecology.animals[ecology_view.selected].is_egg:return ecology_view.selected
	for i in range(ids.size()):
		var uid:String=ids[posmod(maxi(0,trainer_cursor)+i,ids.size())]
		if not ecology.animals[uid].is_egg:return uid
	return ""

func trainer_move_target(selected:String)->String:
	var uid:=trainer_battle_member()
	if uid=="" or selected=="" or not ecology.animals.has(selected): return ""
	var sid:String=ecology.duel_of(uid)
	if sid=="" or not ecology.duels.has(sid): return ""
	var s:Dictionary=ecology.duels[sid]
	return selected if selected in s.ids and ecology.Realtime.Group.opposing(s,uid,selected) else ""

func trainer_battle_action(kind:String,value:String="",target:String="",condition:Variant="always",member:String="")->Dictionary:
	if dialog_open or autosave_suspended or (not is_ecology_map(map_id) and not is_cave_map(map_id)) or ecology==null or not region_pending.is_empty(): return {"ok":false,"reason":"unavailable"}
	var uid:=member if member!="" else trainer_battle_member()
	if uid=="": return {"ok":false,"reason":"empty_party"}
	if not ecology.animals.has(uid) or not Training.owned(ecology.animals[uid],Training.PLAYER):return {"ok":false,"reason":"not_owned"}
	var sid:String=ecology.duel_of(uid)
	if busy or ecology.biology_pending() or (kind!="start" and sid!="" and ecology.duels[sid].phase!="realtime"):return trainer_buffer("battle",kind,uid,value,target,condition)
	var result:Dictionary
	if kind=="start":
		var started:bool=ecology.Realtime.Command.start(ecology,Training.PLAYER,cell,uid,target)
		result={"ok":started,"uid":uid,"reason":"accepted" if started else "challenge_rejected"}
		if not started:
			if not ecology.animals.has(target) or target==uid:result.reason="invalid_target"
			elif not ecology.Realtime.Command.hear(ecology,Training.PLAYER,cell,ecology.animals[uid]):result.reason="not_heard_or_owned"
			elif Training.owned(ecology.animals[target],Training.PLAYER):result.reason="friendly_target"
	else:
		result=ecology.Realtime.Command.issue(ecology,Training.PLAYER,cell,uid,kind,value,target,condition)
	if result.get("ok",false) and autosave_enabled: _commit_autosave()
	return result

func trainer_battle_notice(kind:String,value:String,result:Dictionary)->void:
	player_hud_timeout=4.0
	if not is_instance_valid(ecology_view) and not is_instance_valid(cave_view): return
	var names:Dictionary={"start":"挑战","move":"招式","evade":"快闪开！","stop":"停止攻击！","retreat":"拉开距离！","jump":"向上闪避！","guard":"挡下来！","counter":"反击！","tactic":"战术"}
	var tactics:Dictionary={"auto":"自由发挥","attack":"进攻","defend":"防守","withdraw":"拉开距离"}
	var shown:String="太晶化" if kind=="tera" else "极巨化" if kind=="dynamax" else "Z招式" if kind=="z_move" else "Mega进化" if kind=="mega" else names.get(kind,kind)
	if kind=="move" and ecology.individual.catalog.has_record("moves",value): shown+=" "+str(ecology.individual.catalog.get_record("moves",value).get("real_name",value))
	if kind=="tactic": shown+=" "+tactics.get(value,value)
	var reason:String=result.get("reason","accepted" if result.get("ok",false) else "unavailable")
	var messages:Dictionary={"input_buffered":"已排队，结算后自动执行","cooldown_wait":"已下令，等待招式冷却及体力恢复","missing_or_busy":"目标不存在或生态正在结算","not_heard_or_owned":"伙伴太远、听不到或不属于队伍","not_fighting":"伙伴尚未进入战斗","venue":"当前战斗正在结束","unknown_or_unsupported_move":"尚未掌握或当前环境不能施展该招式","insufficient_stamina":"体力不足","invalid_target":"目标不在当前敌对关系中","refused":"伙伴过度疲劳或恐惧，拒绝冒险","no_legal_vertical_motion":"身体或周围空间不允许跃起","empty_party":"队伍没有伙伴","input_timeout":"等待结算超时，请重试","battle_changed":"原战斗已结束或改变，旧指令已取消","unavailable":"当前地图、对话或存档状态不允许操作","unknown_order":"未知指令","invalid_condition":"条件不合法","not_owned":"不是己方伙伴","friendly_target":"不能挑战自己的伙伴","challenge_rejected":"目标未接受挑战、状态不足或附近无安全交战位置"}
	var notice:String=shown+(" · "+str(messages.get(reason,"指令已传达")) if result.get("ok",false) else " · "+str(messages.get(reason,"未能执行："+reason)))
	if is_instance_valid(ecology_view):
		ecology_view.interaction_notice=notice; ecology_view.notice_until=ecology.minute+10; ecology_view.update_hud()
	else: message_label.text=notice

func trainer_battle_key(event:InputEventKey)->bool:
	if not trainer_input_ready() or not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or (is_instance_valid(trainer_menu) and trainer_menu.visible): return false
	var uid:=trainer_battle_member()
	if uid=="": return false
	if event.keycode==KEY_TAB and event.shift_pressed:
		var ids:=Training.team(ecology,Training.PLAYER)
		trainer_cursor=(ids.find(uid)+1)%ids.size()
		trainer_panel_key=""; trainer_panel_clock=0.0
		if is_instance_valid(ecology_view) and ecology_view.selected in ids:
			ecology_view.selected=""; ecology_view.update_hud()
		return true
	if event.keycode==KEY_SPACE and not trainer_live_motor(uid).is_empty():
		trainer_battle_notice("evade","",trainer_battle_action("evade"))
		trainer_panel_clock=0.0
		return true
	return false

const BagView=preload("res://runtime/ecology/ecology_player_bag.gd")
var player_bag_layer:CanvasLayer
var player_bag_view:Control
var player_bag_pending:=0
func player_bag_open()->bool:
	return is_instance_valid(player_bag_view) and player_bag_view.visible
func player_bag_close()->void:
	player_bag_pending=0
	if is_instance_valid(player_bag_view):player_bag_view.close()
func player_bag_toggle()->void:
	if player_bag_open():player_bag_close();return
	if player_bag_pending!=0:player_bag_pending=0;return
	if not trainer_input_ready():
		player_feedback("当前场景不能打开背包");return
	if not ecology.trainers.has(Training.PLAYER):
		if ecology.biology_pending() or busy:
			player_bag_pending=ecology.get_instance_id();player_feedback("背包即将打开");return
		if not Training.register(ecology,Training.PLAYER,Training.STARTER_BALLS):
			player_feedback("无法初始化原生背包");return
	close_player_panels("bag")
	if not is_instance_valid(player_bag_view):
		player_bag_layer=CanvasLayer.new();player_bag_layer.layer=90;add_child(player_bag_layer)
		player_bag_view=BagView.new();player_bag_layer.add_child(player_bag_view)
		player_bag_view.closed.connect(player_bag_close)
		player_bag_view.eat_selected.connect(player_eat_request)
		player_bag_view.equip_selected.connect(func(id):queue_gear("equip",id))
		player_bag_view.build_selected.connect(begin_build)
		player_bag_view.sow_selected.connect(begin_sow)
		player_bag_view.ball_selected.connect(func(id:String):
			player_ball_choice=id;player_party_key="";player_bag_close()
			player_feedback("已选择："+ecology.individual.catalog.display_name("items",id))
		)
	player_bag_view.open_with(ecology,player_equipment)
# Debug aggression targets the actual selected visible body.
func player_rampage_toggle()->bool:
	if not trainer_input_ready() or not is_ecology_map(map_id) or not is_instance_valid(ecology_view):
		player_feedback("当前场景不能切换狂暴");return false
	var okay:bool=ecology_view.request_rampage(cell,true)
	player_feedback(ecology_view.interaction_notice)
	refresh_player_hud(0.0)
	return okay
# Intercept shortcuts before GUI focus consumes them.
func _input(event:InputEvent)->void:
	if simulation_owner.active():
		if independent_render_enabled and orbit_mouse and event is InputEventMouseMotion:
			orbit_mouse_delta(event.relative);get_viewport().set_input_as_handled();return
		# A gameplay command belongs to the next complete model publication.
		if event is InputEventMouseMotion and not simulation_inputs.is_empty() and simulation_inputs.back() is InputEventMouseMotion:
			var prior:InputEventMouseMotion=simulation_inputs.back();prior.relative+=event.relative;prior.position=event.position
		else:simulation_inputs.append(event.duplicate())
		get_viewport().set_input_as_handled();return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_MIDDLE:
		if orbit_mouse or input_enabled and orbit_available() and not primary_panel_open():
			orbit_capture(event.pressed);get_viewport().set_input_as_handled();return
	if orbit_mouse and event is InputEventMouseMotion:
		orbit_mouse_delta(event.relative);get_viewport().set_input_as_handled();return
	if orbit_mouse and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		orbit_capture(false);get_viewport().set_input_as_handled();return
	if orbit_mouse and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_ALT,KEY_TAB,KEY_Q]:
		orbit_capture(false)
		if event.keycode in [KEY_ESCAPE,KEY_ALT]:get_viewport().set_input_as_handled();return
	if input_enabled and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_F and not event.ctrl_pressed and not event.alt_pressed and trainer_input_ready() and not primary_panel_open() and is_ecology_map(map_id) and native_avatar.active() and not busy:
			orbit_capture(false);player_auto_manual();field_open();get_viewport().set_input_as_handled();return
		if event.keycode==KEY_ESCAPE and primary_panel_open():
			close_player_panels();get_viewport().set_input_as_handled();return
		if event.keycode==KEY_ESCAPE and hud_details:
			hud_details=false;refresh_player_hud(1.0);get_viewport().set_input_as_handled();return
		if event.keycode==KEY_ESCAPE and build_mode!="":cancel_build();get_viewport().set_input_as_handled();return
		if player_bag_open():
			if event.keycode in [KEY_TAB,KEY_ESCAPE]:player_bag_close();get_viewport().set_input_as_handled()
			elif event.keycode in [KEY_LEFT,KEY_RIGHT]:player_bag_view.set_pocket(player_bag_view.pocket+(-1 if event.keycode==KEY_LEFT else 1));get_viewport().set_input_as_handled()
			elif event.keycode not in [KEY_UP,KEY_DOWN,KEY_ENTER]:get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_TAB and not event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
			player_bag_toggle();get_viewport().set_input_as_handled();return
		# The existing research shortcut uses the same party-aware editor
		# entry as the HUD, including a stored companion with no visible body.
		if event.keycode==KEY_R and event.ctrl_pressed and not event.alt_pressed and trainer_input_ready() and not primary_panel_open() and not (is_instance_valid(trainer_menu) and trainer_menu.visible) and not (is_instance_valid(hud_more) and hud_more.visible):
			player_research_open();get_viewport().set_input_as_handled();return
		# Existing speed keys are global gameplay controls, not GUI focus
		# navigation. They must work after a party or HUD interaction too.
		if not event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed and trainer_input_ready() and not primary_panel_open() and not (is_instance_valid(trainer_menu) and trainer_menu.visible) and not (is_instance_valid(player_ball_menu) and player_ball_menu.visible):
			var speed_keys:Dictionary={KEY_1:1.0,KEY_KP_1:1.0,KEY_4:3.0,KEY_KP_4:3.0,KEY_2:5.0,KEY_KP_2:5.0,KEY_3:10.0,KEY_KP_3:10.0}
			if speed_keys.has(event.keycode) or event.keycode==KEY_T:
				set_ecology_speed(speed_keys.get(event.keycode,1.0 if ecology_time_multiplier!=1.0 else 10.0));get_viewport().set_input_as_handled();return
		# Party commands must not disappear into GUI focus after selecting a
		# companion. Keep dialogs, region transitions and menus authoritative.
		if event.keycode in [KEY_C,KEY_J,KEY_K,KEY_V,KEY_M] and not event.ctrl_pressed and not event.alt_pressed and trainer_input_ready() and not primary_panel_open() and not (is_instance_valid(trainer_menu) and trainer_menu.visible) and not (is_instance_valid(player_ball_menu) and player_ball_menu.visible):
			var action:String={KEY_C:"throw",KEY_J:"greet",KEY_K:"join",KEY_V:"toggle",KEY_M:"mode"}[event.keycode]
			var uid:String=ecology_view.selected if is_instance_valid(ecology_view) else ""
			if action in ["throw","greet","join"] and uid!="":player_order(action,uid,"",player_ball_choice)
			elif action=="toggle" and ecology.animals.has(uid) and Training.owned(ecology.animals[uid],Training.PLAYER):player_party_toggle(uid)
			else:trainer_notice(action,trainer_action(action,uid,player_ball_choice))
			get_viewport().set_input_as_handled();return
	if input_enabled and event is InputEventKey and event.keycode==KEY_G and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed and not dialog_open and region_pending.is_empty() and not (is_instance_valid(region_panel) and region_panel.visible) and not (is_instance_valid(trainer_menu) and trainer_menu.visible):
		player_rampage_toggle();get_viewport().set_input_as_handled();return
	if event is InputEventKey and event.keycode in [KEY_TAB,KEY_SPACE] and trainer_battle_key(event):
		get_viewport().set_input_as_handled()
func _unhandled_key_input(event:InputEvent)->void:
	if simulation_owner.active():get_viewport().set_input_as_handled();return
	if player_bag_open():get_viewport().set_input_as_handled();return
	if input_enabled and event is InputEventKey and event.pressed and not event.echo:
		if not region_pending.is_empty():
			if event.keycode==KEY_ESCAPE:cancel_region_travel("已取消地区切换，原地区保留")
			get_viewport().set_input_as_handled();return
		if event.ctrl_pressed and event.keycode==KEY_M:
			toggle_region_atlas();get_viewport().set_input_as_handled();return
		if is_instance_valid(region_panel) and region_panel.visible:
			if event.keycode==KEY_ESCAPE:region_panel.hide()
			get_viewport().set_input_as_handled();return
		if not event.ctrl_pressed and not event.alt_pressed and trainer_battle_key(event):
			get_viewport().set_input_as_handled(); return
		if event.keycode==KEY_G and not event.ctrl_pressed and not event.alt_pressed and not dialog_open:
			player_rampage_toggle();get_viewport().set_input_as_handled();return
		if event.keycode==KEY_Q and not event.ctrl_pressed and not event.alt_pressed:
			player_ball_picker();get_viewport().set_input_as_handled();return
		if event.keycode==KEY_ESCAPE and not dialog_open:
			player_auto_manual()
			if is_instance_valid(trainer_menu):trainer_menu.hide()
			if is_instance_valid(player_ball_menu):player_ball_menu.hide()
			var cancelled:bool=not trainer_input_queue.is_empty() or not player_intent.is_empty() or player_nav_goal.x>=0
			trainer_input_queue.clear();player_nav_cancel()
			if cancelled:player_feedback("已取消尚未发送的操作")
			if is_instance_valid(ecology_view):ecology_view.formal_inspect_open=false;ecology_view.inspector.hide()
			get_viewport().set_input_as_handled();return
		if event.keycode==KEY_E and not event.ctrl_pressed and not event.alt_pressed:
			player_interact();get_viewport().set_input_as_handled();return
		if event.keycode==KEY_H:
			player_hud_enabled=not player_hud_enabled
			if not player_hud_enabled and is_instance_valid(ecology_view):ecology_view.formal_inspect_open=false;ecology_view.inspector.hide()
			refresh_player_hud(1.0);trainer_panel_update();get_viewport().set_input_as_handled();return
		if event.keycode in [KEY_Z,KEY_ENTER,KEY_SPACE] and not dialog_open:
			get_viewport().set_input_as_handled();return
	super._unhandled_key_input(event)

# One native active map and dormant native snapshots in the formal journal.
const RegionSession=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const RegionAtlas=RegionSession.Atlas
const RegionTransfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const RegionMigration=preload("res://runtime/ecology/ecology_kanto_migration.gd")
var region_active:String=RegionAtlas.ANCHOR
var region_dormant:Dictionary={}
var region_epoch:int=0
var region_visited:Dictionary={RegionAtlas.ANCHOR:true}
var region_work:Dictionary={}
var region_work_cooldown:float=0.0
var region_offscreen_enabled:=true
var region_background_commits:=0
const RegionWorker=preload("res://runtime/ecology/ecology_region_worker.gd")
var region_worker:=RegionWorker.new()
var region_async_enabled:=true
var region_background_failures:=0
var region_background_retry_streak:=0
var region_background_setup_usec:=0
var region_background_total_usec:=0
var region_background_event_steps:=0
var region_clock_cache:Dictionary={}
var region_rare_horizons:Dictionary={}
var region_pending:Dictionary={}
var region_travel_worker_enabled:=true
var region_wild_pending:Dictionary={}
const REGION_MIGRATION_MAX_SYNC_STEPS:=60
var region_migration_priority:=""
var region_priority_last:=false
var region_migration_deferrals:=0
var region_migration_cooldown:=0.0
var region_remote_departures:Dictionary={}
var region_departure_source:Dictionary={}
var region_remote_transfers:=0
var region_remote_rejections:=0
var region_identity_cache:Dictionary={}
var region_identity_source:Dictionary={}
var region_layer:CanvasLayer
var region_panel:PanelContainer
var region_label_cache:Dictionary={}
func region_label()->String:
	if not region_label_cache.has(region_active):region_label_cache[region_active]=RegionAtlas.tile(region_active).name
	return str(region_label_cache[region_active])
func snapshot()->Dictionary:
	simulation_finish()
	# Explicit snapshots must share the autosave commit boundary. A fixed
	# clock may already have crossed an hour while its sliced biology is
	# pending; serializing then would silently lose its remaining work.
	if ecology!=null and ecology.biology_pending():ecology.advance_biology()
	fieldwork.consume(self)
	sync_player_needs()
	if native_avatar.active():
		var a:Dictionary=native_avatar.body(self)
		if not a.is_empty():cell=ecology.pos(a.get("underground",{}).get("cell",a.cell));direction=int(a.direction)
	var value:=super.snapshot()
	value.fieldwork=fieldwork.state.duplicate(true)
	if native_avatar.active():
		value.native_player_uid=native_avatar.uid
		# Native snapshots contain exactly one mutable actor ledger. Old fields
		# remain readable only for migration of pre-native journals.
		for k in ["player_identity","player_survival","player_skills","player_equipment","player_mind"]:value.erase(k)
	else:
		if player_identity.is_empty():player_identity=PlayerIdentity.fresh(ecology)
		value.player_identity=player_identity.duplicate(true)
		value.player_survival=player_survival.duplicate(true)
		value.player_skills=player_skills.duplicate(true)
		value.player_equipment=player_equipment.duplicate(true)
		value.player_mind=auto_player.mind.duplicate(true)
	if value.get("ecology",{}) is Dictionary and value.get("ecology",{}).get("test_profile","")=="kanto_large_v3":
		var visits:=region_visited.keys();visits.sort()
		value.regional_world={"version":3,"seed":RegionAtlas.SEED,"active":region_active,"dormant":region_dormant.duplicate(),"epoch":region_epoch,"visited":visits}
	return value
func _formal_restore_failure(reason:String)->bool:
	if "--restore-diagnostics" in OS.get_cmdline_user_args():print("FORMAL_RESTORE_REJECT ",reason)
	return false

func apply_snapshot(value:Variant)->bool:
	simulation_finish()
	if not value is Dictionary:return _formal_restore_failure("3429: if not value is Dictionary:")
	if value.has("fieldwork") and not fieldwork.valid(value.fieldwork):return _formal_restore_failure("3430: if value.has(\"fieldwork\") and not fieldwork.valid(value.fieldwork):")
	var native_id:Variant=value.get("native_player_uid","")
	if not native_id is String:return _formal_restore_failure("3432: if not native_id is String:")
	var actors:Variant=value.get("ecology",{}).get("animals",{})
	if not actors is Dictionary:return _formal_restore_failure("3434: if not actors is Dictionary:")
	var marked:Array=actors.keys().filter(func(uid):return actors[uid] is Dictionary and actors[uid].get("player_avatar",false)==true)
	if marked.size()!=(0 if native_id=="" else 1) or (native_id!="" and marked[0]!=native_id):return _formal_restore_failure("3436: if marked.size()!=(0 if native_id==\"\" else 1) or (native_id!=\"\" and marked[0]!=native_id):")
	if native_id!="":
		var a:Variant=value.get("ecology",{}).get("animals",{}).get(native_id,{})
		if not a is Dictionary or a.get("player_avatar",false)!=true or a.get("species_id")!="HUMAN" or not value.has("regional_world"):return _formal_restore_failure("3439: if not a is Dictionary or a.get(\"player_avatar\",false)!=true or a.get(\"species_id\")!=\"HUMAN\" or not value.has(\"regional_world\"):")
		# The journal may decode integral coordinates as floats; compare
		# the native tile, never the JSON representation of that tile.
		var actor_cell:Variant=a.get("underground",{}).get("cell",a.get("cell"))
		var saved_cell:Variant=value.get("cell")
		if not Ecology.Caves.coord(actor_cell) or not Ecology.Caves.coord(saved_cell) or Ecology.Caves.pos(actor_cell)!=Ecology.Caves.pos(saved_cell):return _formal_restore_failure("3444: if not Ecology.Caves.coord(actor_cell) or not Ecology.Caves.coord(saved_cell) or Ecology.Caves.pos(actor_cell)!=Ecology.Caves.pos(saved_cell):")
		var mid:int=int(value.get("map",-1))
		if a.has("underground"):
			if not is_cave_map(mid) or Ecology.Caves.map_cave(mid)!=a.underground.cave:return _formal_restore_failure("3447: if not is_cave_map(mid) or Ecology.Caves.map_cave(mid)!=a.underground.cave:")
		elif not is_ecology_map(mid):return _formal_restore_failure("3448: elif not is_ecology_map(mid):")
	if native_id=="":
		if value.has("player_identity") and not PlayerIdentity.valid(value.player_identity):return _formal_restore_failure("3450: if value.has(\"player_identity\") and not PlayerIdentity.valid(value.player_identity):")
		if value.has("player_survival") and not Survival.valid(value.player_survival):return _formal_restore_failure("3451: if value.has(\"player_survival\") and not Survival.valid(value.player_survival):")
		if value.has("player_skills") and not Human.valid(Ecology.Realtime.Program,value.player_skills):return _formal_restore_failure("3452: if value.has(\"player_skills\") and not Human.valid(Ecology.Realtime.Program,value.player_skills):")
		if value.has("player_mind") and not Autopilot.Brain.valid(value.player_mind):return _formal_restore_failure("3453: if value.has(\"player_mind\") and not Autopilot.Brain.valid(value.player_mind):")
	var inventory:Variant=value.get("ecology",{})
	if not inventory is Dictionary:return _formal_restore_failure("3455: if not inventory is Dictionary:")
	var trainers:Variant=inventory.get("trainers",{})
	if not trainers is Dictionary:return _formal_restore_failure("3457: if not trainers is Dictionary:")
	var owner:Variant=trainers.get(Training.PLAYER,{})
	var equipment:Variant=actors[native_id].get("human_equipment") if native_id!="" else value.get("player_equipment",Equipment.fresh())
	if not owner is Dictionary or not Equipment.valid(equipment,owner.get("bag",{})):return _formal_restore_failure("3460: if not owner is Dictionary or not Equipment.valid(equipment,owner.get(\"bag\",{})):")
	if not value.has("regional_world") and value.get("ecology") is Dictionary and value.ecology.get("test_profile","")=="kanto_large_v3":
		# Old anchor-only v3 journals did not store a regional envelope.
		# Restore with the actual anchor namespace BEFORE native validation,
		# otherwise a perfectly legal in-progress migration is rejected.
		var migrated:Dictionary=value.duplicate(true)
		if not migrated.ecology.get("animals") is Dictionary or not migrated.ecology.get("totals") is Dictionary:return _formal_restore_failure("3466: if not migrated.ecology.get(\"animals\") is Dictionary or not migrated.ecology.get(\"totals\") is Dictionary:")
		for a in migrated.ecology.animals.values():
			if not a is Dictionary:return _formal_restore_failure("3468: if not a is Dictionary:")
			if a.get("defense",{}).get("kind")=="player":
				a.erase("defense")
				if a.activity in ["hide","startle"]:a.activity="rest"
			if a.get("bird_avoid",{}).get("source")=="player":
				a.erase("bird_avoid")
				if a.activity=="alarm_call":a.activity="rest"
		migrated.regional_world={"version":3,"seed":RegionAtlas.SEED,"active":RegionAtlas.ANCHOR,"dormant":{},"epoch":RegionSession.snapshot_clock(migrated.ecology),"visited":[RegionAtlas.ANCHOR]}
		return apply_snapshot(migrated)
	if not value.has("regional_world"):
		var old_id:=region_active
		region_active=RegionAtlas.ANCHOR
		if not apply_local_snapshot(value):
			region_active=old_id;return _formal_restore_failure("3481: region_active=old_id;")
		region_dormant.clear();region_worker.cancel();region_work.clear();region_wild_pending.clear();region_remote_departures.clear();region_departure_source.clear();region_identity_cache.clear();region_identity_source.clear();region_clock_cache.clear();region_visited={RegionAtlas.ANCHOR:true};region_epoch=RegionSession.clock(ecology)
		region_migration_priority="";region_priority_last=false
		region_rare_horizons.clear()
		ecology.set_meta("region_id",RegionAtlas.ANCHOR);ecology.set_meta("regional_migration_enabled",true)
		player_survival=value.get("player_survival",Survival.fresh()).duplicate(true);survival_world=0;sync_player_needs()
		player_skills=value.get("player_skills",Human.fresh()).duplicate(true)
		player_identity=value.get("player_identity",PlayerIdentity.fresh(ecology)).duplicate(true)
		player_equipment=value.get("player_equipment",Equipment.fresh()).duplicate(true);cancel_craft()
		var saved_activity:String=player_survival.activity
		auto_player.reset(self,false);auto_player.mind=value.get("player_mind",Autopilot.Brain.fresh()).duplicate(true)
		player_survival.activity=saved_activity
		return true
	if value.get("schema")!=2 or not value.get("ecology") is Dictionary or not value.get("cell") is Array or value.cell.size()!=2:return _formal_restore_failure("3494: if value.get(\"schema\")!=2 or not value.get(\"ecology\") is Dictionary or not value.get(\"cell\") is Array or value.cell.size()!=2:")
	for n in [value.get("map"),value.get("direction"),value.cell[0],value.cell[1]]:
		if not (n is int or n is float) or float(n)!=floor(float(n)):return _formal_restore_failure("3496: if not (n is int or n is float) or float(n)!=floor(float(n)):")
	if not STEPS.has(int(value.direction)) or not EcologyRelease.can_open(value,ecology_spatial_enabled,ecology_size_enabled,ecology_realtime_enabled,ecology_continuous_ground_enabled,ecology_continuous_space_enabled):return _formal_restore_failure("3497: if not STEPS.has(int(value.direction)) or not EcologyRelease.can_open(value,ecology_spatial_enabled,ecology_size_enabled,ecology_realtime_enabled,ecology_continuous_ground_enabled,ecology_continuous_s")
	# Existing populations are never reduced on load. Founder limit applies only to new regions.
	var meta:Variant=value.regional_world
	var validated:Dictionary={}
	if not RegionSession.validate_envelope(meta,value.ecology,validated):return _formal_restore_failure("3501: if not RegionSession.validate_envelope(meta,value.ecology,validated):")
	var replacement:Ecology=validated.get("model")
	if replacement==null:return _formal_restore_failure("3503: if replacement==null:")
	replacement=RegionSession.upgrade_rivers(replacement,vec(value.cell) if is_ecology_map(int(value.map)) else Vector2i(-100,-100))
	if native_id=="" and requires_native_avatar():
		# Never mutate the current world or adopt an older journal just to
		# force an avatar conversion; all inputs come from the validated save.
		var cave:String=Ecology.Caves.map_cave(int(value.map)) if is_cave_map(int(value.map)) else ""
		native_id=NativeAvatar.import_legacy(replacement,vec(value.cell),int(value.direction),cave,value.get("player_identity",PlayerIdentity.fresh(replacement)),value.get("player_skills",Human.fresh()),value.get("player_survival",Survival.fresh()),value.get("player_equipment",Equipment.fresh()),value.get("player_mind",Autopilot.Brain.fresh()))
		if native_id=="":
			if autosave_enabled:
				autosave_suspended=true
				ecology_release_notice="旧档原生身体迁移未通过，原档保留，禁止回退或覆盖。"
			return _formal_restore_failure("3514: ")
	var previous=ecology;var old_id:=region_active
	var previous_avatar=native_avatar
	native_avatar=NativeAvatar.new()
	human_fight.native_ref=null
	if native_id!="":replacement.set_meta("native_player_uid",native_id)
	ecology=replacement;region_active=meta.active
	if not load_map(int(value.map),vec(value.cell),int(value.direction),true):
		ecology=previous;region_active=old_id;native_avatar=previous_avatar
		if native_avatar.active():human_fight.native_ref=weakref(native_avatar)
		return _formal_restore_failure("3524: ")
	region_dormant=meta.dormant.duplicate();region_worker.cancel();region_work.clear();region_wild_pending.clear();region_remote_departures.clear();region_departure_source.clear();region_identity_cache.clear();region_identity_source.clear();region_clock_cache.clear();region_visited={}
	region_migration_priority="";region_priority_last=false
	region_rare_horizons.clear()
	for id in validated.indexes:publish_remote_transfer_row(id,validated.indexes[id])
	for id in meta.get("visited",meta.dormant.keys()+[meta.active]):region_visited[id]=true
	region_epoch=int(meta.get("epoch",0));dialog_open=false
	player_survival=Survival.fresh() if native_id!="" else value.get("player_survival",Survival.fresh()).duplicate(true)
	survival_world=0;sync_player_needs()
	player_skills=Human.fresh() if native_id!="" else value.get("player_skills",Human.fresh()).duplicate(true)
	player_identity={} if native_id!="" else value.get("player_identity",PlayerIdentity.fresh(ecology)).duplicate(true)
	player_equipment=Equipment.fresh() if native_id!="" else value.get("player_equipment",Equipment.fresh()).duplicate(true)
	cancel_craft()
	var saved_activity:String=player_survival.activity
	auto_player.reset(self,false);auto_player.mind=Autopilot.Brain.fresh() if native_id!="" else value.get("player_mind",Autopilot.Brain.fresh()).duplicate(true)
	player_survival.activity=saved_activity
	if native_id!="":
		if not native_avatar.attach(self,native_id):return _formal_restore_failure("3541: if not native_avatar.attach(self,native_id):")
		human_fight.native_ref=weakref(native_avatar)
	else:sprite.show()
	fieldwork=Fieldwork.new()
	if value.has("fieldwork"):fieldwork.state=value.fieldwork.duplicate(true)
	return true
func request_step(d:int,animate:bool=true)->bool:
	if native_avatar.active():
		if not STEPS.has(d) or not region_pending.is_empty() or busy or dialog_open:return false
		var a:Dictionary=native_avatar.body(self)
		if not a.has("underground") and ecology.RegionalMigration.at_edge(ecology,a,cell,STEPS[d]):return begin_region_travel(d)
		return native_avatar.step_input(self,STEPS[d])
	if not busy and player_pose_tween!=null and player_pose_tween.is_valid():
		player_pose_tween.kill();sprite.position=player_pose_base;sprite.rotation=0.0
	if not region_pending.is_empty() or (is_instance_valid(region_panel) and region_panel.visible):return false
	if not busy and not dialog_open and ecology!=null and is_ecology_map(map_id) and STEPS.has(d) and not ecology.inside(cell+STEPS[d]):
		return begin_region_travel(d)
	var before_cell:=cell
	var before_map:=map_id
	var moved:=super.request_step(d,animate)
	if moved and (before_cell!=cell or before_map!=map_id):
		cancel_craft("移动中断制作，未扣除材料")
		sync_player_needs();Equipment.move_player(ecology,player_equipment,player_survival);live_save_dirty=true
		if is_instance_valid(ecology_view) and is_ecology_map(map_id):ecology_view.refresh_roof_visibility(cell)
	return moved
func region_notice(message:String)->void:
	if is_instance_valid(ecology_view):
		ecology_view.interaction_notice=message;ecology_view.notice_until=ecology.minute+10;ecology_view.update_hud()
	else:message_label.text=message
func begin_region_travel(d:int)->bool:
	if busy or dialog_open or autosave_suspended or ecology==null or not is_ecology_map(map_id) or not STEPS.has(d) or ecology.biology_pending():return false
	var delta:Vector2i=STEPS[d]
	if native_avatar.active():
		var a:Dictionary=native_avatar.body(self)
		if ecology.HumanNPC.Adventure.committed(ecology,a):
			region_notice("\u8bf7\u5148\u7ed3\u675f\u5f53\u524d\u6311\u6218");return false
		if a.hp<=0 or not ecology.Trainer.quiet(ecology,a) or not ecology.RegionalMigration.at_edge(ecology,a,cell,delta):return false
		if a.has("rt_position"):return orbit_center_for_grid("travel",d)
		native_avatar.push_ui(self)
	else:
		if ecology.inside(cell+delta):return false
	var departure_medium:="marine"
	if not ecology.walkable(cell):
		if not native_avatar.active() or not ecology.Entities.surface_swimming(ecology,native_avatar.body(self),cell):return false
		departure_medium="swimming"
	var target:=RegionAtlas.neighbor(region_active,delta)
	if target=="":region_notice("已到坐标安全范围边缘");return false
	if region_wild_pending.get("async",false):
		region_worker.cancel();region_wild_pending.clear()
	var along:=float(cell.y)/maxf(1.0,ecology.map_height-1) if delta.x!=0 else float(cell.x)/maxf(1.0,ecology.map_width-1)
	var goal:=RegionSession.clock(ecology)
	if region_travel_worker_enabled and region_async_enabled and region_worker.available():
		if region_worker.active():region_worker.cancel()
		region_work.clear()
		region_pending={"phase":"worker_wait","target":target,"d":d,"goal":goal,"along":along,"from":region_active,"prior":str(region_dormant.get(target,"")),"medium":departure_medium}
		busy=true;region_notice("正在读取或生成相邻地区，Esc可取消")
		return true
	var next:Ecology
	region_worker.cancel();region_work.clear() # uncommitted work can be replayed from persisted checkpoint
	if region_dormant.has(target):
		next=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),region_known_ids())
	else:
		next=RegionSession.create_at_epoch(target,RegionSession.clock(ecology))
	if next==null:region_notice("地区生成或恢复校验失败，原地区未变");return false
	var entry:Vector2i=ecology.RegionalMigration.arrival(next,native_avatar.body(self),delta,along,departure_medium) if native_avatar.active() else RegionAtlas.boundary_entry(next,delta,along)
	if entry.x<0:region_notice("对岸没有安全入口，请沿边界寻找其他通道");return false
	if RegionSession.clock(next)>goal:region_notice("地区时钟不一致，拒绝切换");return false
	region_pending={"model":next,"target":target,"d":d,"entry":entry,"goal":goal,"along":along,"medium":departure_medium}
	busy=true
	if RegionSession.clock(next)==goal and not next.biology_pending():return finish_region_travel()
	region_notice("正在补算该地区离开后的真实生态时间，Esc可取消")
	return true
func begin_portal_travel(r:Dictionary,target:String)->bool:
	if busy or dialog_open or autosave_suspended or not region_pending.is_empty() or not native_avatar.active() or ecology.biology_pending() or not region_dormant.has(target) or target==region_active or not Buildings.near(ecology,r,cell) or not Buildings.portal_ready(ecology,r,Training.PLAYER):return false
	var a:Dictionary=native_avatar.body(self)
	if not Training.quiet(ecology,a) or a.has("rt_position") or a.energy<4.0 or not Training.team(ecology,Training.PLAYER).all(func(id):return Training.contained(ecology.animals[id])):return false
	native_avatar.push_ui(self)
	var goal:=RegionSession.clock(ecology)
	region_worker.cancel();region_work.clear();region_wild_pending.clear()
	region_pending={"target":target,"d":direction,"goal":goal,"from":region_active,"prior":str(region_dormant[target]),"portal_source":r.id}
	if region_travel_worker_enabled and region_async_enabled and region_worker.available():
		region_pending.phase="worker_wait"
	else:
		var next:=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),region_known_ids())
		if next==null or RegionSession.clock(next)>goal:region_pending.clear();return false
		region_pending.model=next;region_pending.phase="catchup"
	busy=true;region_notice("正在核对目标地区传送台及真实供电")
	return true
func remote_radio(r:Dictionary,target:String)->bool:
	if not Buildings.near(ecology,r,cell) or Buildings.TYPES[Buildings.type_of(r)].get("service","")!="radio" or not Buildings.power_active(ecology,r) or not region_dormant.has(target):return false
	var remote:=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),region_known_ids())
	if remote==null:return false
	for row in remote.resources.values():
		if Buildings.TYPES.get(Buildings.type_of(row),{}).get("service","")!="radio" or not Buildings.power_active(remote,row):continue
		var report:=Buildings.radio_report(remote,row)
		if report.is_empty():continue
		var readings:PackedStringArray=[]
		for x in report.slice(0,4):readings.append("%s %.1f°C · 光照 %.0f%% · 电能 %d"%[str(x.cell),x.temperature,x.light*100.0,x.charge])
		player_feedback("地区 "+target+" · 最近检查点 "+str(remote.minute)+"分钟 · "+ " / ".join(readings));return true
	player_feedback("最近检查点没有通电通信台");return false
func pump_region_travel()->void:
	if region_pending.get("phase","")=="worker_wait":
		if region_worker.active():
			var discarded:=region_worker.poll()
			if discarded.is_empty():return
		var job:Dictionary={"kind":"travel_prepare","id":region_pending.target,"prior":region_pending.get("prepared_prior",region_pending.prior),"goal":region_pending.goal,"known":region_known_ids()}
		if not region_worker.start(job):cancel_region_travel("后台地区任务启动失败，原地区保留");return
		region_pending.phase="worker_running";return
	if region_pending.get("phase","")=="worker_running":
		var result:=region_worker.poll()
		if result.is_empty():return
		if not result.get("ok",false) or result.get("kind")!="travel_prepare" or result.get("id")!=region_pending.target or int(result.get("goal",-1))!=int(region_pending.goal) or region_active!=region_pending.from or str(region_dormant.get(region_pending.target,""))!=region_pending.prior:
			cancel_region_travel("后台地区校验失败，原地区保留");return
		var completed_clock:int=int(result.get("clock",-1))
		if completed_clock<int(region_pending.goal):
			if completed_clock<=int(region_pending.get("prepared_clock",-1)) or not result.get("snapshot") is String or result.snapshot.is_empty():
				cancel_region_travel("Region catch-up made no progress");return
			region_pending.prepared_clock=completed_clock;region_pending.prepared_prior=result.snapshot;region_pending.phase="worker_wait";return
		var prepared:=RegionSession.restore_native(region_pending.target,RegionSession.decode(result.get("snapshot","")),region_known_ids())
		if prepared==null or RegionSession.clock(prepared)!=int(result.get("clock",-1)) or RegionSession.clock(prepared)>int(region_pending.goal):
			cancel_region_travel("地区恢复失败，原地区保留");return
		region_pending.model=prepared;region_pending.phase="catchup"
	var next:Ecology=region_pending.model
	var remaining:int=int(region_pending.goal)-RegionSession.clock(next)
	if remaining<0:cancel_region_travel("地区时钟越界，切换已取消");return
	RegionSession.advance_remote_toward(next,int(region_pending.goal),6000,2)
	if RegionSession.clock(next)==int(region_pending.goal) and not next.biology_pending():
		finish_region_travel()
	elif is_instance_valid(ecology_view):
		ecology_view.interaction_notice="补算地区生态 · 剩余 %d 固定帧 · Esc取消"%maxi(0,int(region_pending.goal)-RegionSession.clock(next))
		ecology_view.notice_until=ecology.minute+10;ecology_view.update_hud()
func cancel_region_travel(message:String)->void:
	if region_pending.get("phase","") in ["worker_wait","worker_running"]:region_worker.cancel()
	player_nav_cancel()
	region_pending.clear();busy=false;live_clock_wall_usec=0;region_notice(message)
func finish_region_travel()->bool:
	fieldwork.consume(self)
	var next:Ecology=region_pending.model;var target:String=region_pending.target;var d:int=region_pending.d
	var portal:Dictionary={};var entry:=Vector2i(-1,-1)
	if region_pending.has("portal_source"):
		var avatar:Dictionary=native_avatar.body(self)
		var ids:Array=next.resources.keys();ids.sort()
		for id in ids:
			var dest:Dictionary=next.resources[id]
			if not Buildings.portal_ready(next,dest,Training.PLAYER):continue
			entry=Buildings.portal_entry(next,dest,avatar)
			if entry.x>=0:portal={"source":region_pending.portal_source,"destination":id};break
	else:
		entry=ecology.RegionalMigration.arrival(next,native_avatar.body(self),STEPS[d],float(region_pending.along),str(region_pending.get("medium","marine"))) if native_avatar.active() else RegionAtlas.boundary_entry(next,STEPS[d],float(region_pending.along))
	if entry.x<0:cancel_region_travel("地区补算后出口被占用，原地区保留");return false
	if next.biology_pending() or RegionSession.clock(next)!=int(region_pending.goal):return false
	# An explored map must receive the same conserved migration as a resumed
	# active journal. Protect the real player arrival before changing topology.
	if region_dormant.has(target):next=RegionSession.upgrade_rivers(next,entry)
	var incident:Dictionary=player_regional_incident.duplicate(true) if player_regional_incident.get("region","")==target else {}
	var original:Ecology=ecology;var prior:Ecology=ecology;var prior_id:=region_active
	if prior.trainers.has(prior.Trainer.PLAYER):
		var tx:=RegionTransfer.prepare(prior,next,prior_id,target,"trainer",native_avatar.uid if native_avatar.active() else "",entry,cell,region_known_ids(),false,portal)
		if not tx.ok:cancel_region_travel("跨区队伍保护: "+str(tx.reason));return false
		prior=tx.source;next=tx.destination
	var saved:=RegionSession.encode(prior.snapshot())
	RegionSession.resume_local(next)
	next.rt_fraction=original.rt_fraction
	ecology=next;region_active=target
	if native_avatar.active():
		next.set_meta("native_player_uid",native_avatar.uid);next.set_meta("direct_control_uid",native_avatar.uid)
	if not load_map(Ecology.region_id(entry),entry,d):
		ecology=original;region_active=prior_id;cancel_region_travel("实际地图进入失败，原地区保留");return false
	if native_avatar.active():native_avatar.attach(self,native_avatar.uid)
	var legendary_uid:String=next.LegacyWorld.install_legendary(next,entry)
	if legendary_uid!="":live_save_dirty=true
	if not portal.is_empty() and is_instance_valid(ecology_view):ecology_view.play_facility_fx(portal.destination,"teleport")
	region_dormant[prior_id]=saved;region_dormant.erase(target);region_visited[target]=true;region_clock_cache[prior_id]=RegionSession.clock(prior);region_clock_cache.erase(target)
	region_rare_horizons.erase(prior_id);region_rare_horizons.erase(target)
	region_pending.clear();busy=false;live_clock_wall_usec=0
	trainer_cursor=-1;trainer_panel_key=""
	region_notice("关都 "+region_active+" · "+region_label()+" · Ctrl+M 查看大地图")
	if not incident.is_empty():incident_destination(ecology.pos(incident.cell))
	_commit_autosave()
	return true
var region_atlas_overview:=true
func _fit_region_atlas()->void:
	if not is_instance_valid(region_panel) or not region_panel.visible:return
	region_panel.reset_size()
	var available:=get_viewport_rect().size-Vector2(32,32)
	var factor:=minf(1.0,minf(available.x/maxf(1.0,region_panel.size.x),available.y/maxf(1.0,region_panel.size.y)))
	region_panel.scale=Vector2.ONE*factor

func toggle_region_atlas()->void:
	if is_instance_valid(region_panel) and region_panel.visible:
		region_panel.hide();return
	close_player_panels("atlas")
	if not is_instance_valid(region_layer):
		region_layer=CanvasLayer.new();region_layer.layer=80;add_child(region_layer)
	if is_instance_valid(region_panel):region_panel.free()
	region_panel=PanelContainer.new();region_panel.position=Vector2(16,16);region_layer.add_child(region_panel)
	var backing:=StyleBoxFlat.new();backing.bg_color=Color("#182823");backing.set_corner_radius_all(8);backing.set_content_margin_all(12)
	region_panel.add_theme_stylebox_override("panel",backing)
	var content:=VBoxContainer.new();region_panel.add_child(content)
	var title:=Label.new();title.text="关都地理规划 · 区域地图" if region_atlas_overview else "自然世界 · 附近区域";title.add_theme_font_size_override("font_size",22);content.add_child(title)
	var subtitle:=Label.new();subtitle.text="★ 当前  ● 已探索  ◇ 已生成  ○ 未生成\n规划地名不等于已建成城镇；既有地形与存档不改动" if region_atlas_overview else "★ 当前   ● 已探索   ◇ 已生成   ○ 未生成\n步行至地图边界探索新区，Ctrl+M / Esc 关闭";content.add_child(subtitle)
	var modes:=HBoxContainer.new();content.add_child(modes)
	var switch:=Button.new();switch.text="附近生态地图" if region_atlas_overview else "关都总规划";modes.add_child(switch)
	switch.pressed.connect(func():region_atlas_overview=not region_atlas_overview;region_panel.hide();toggle_region_atlas())
	var world_button:=Button.new();world_button.text="世界大区预留";modes.add_child(world_button)
	world_button.pressed.connect(func():show_world_reservations(content))
	if region_atlas_overview:
		var reserved:=Label.new();reserved.text="西：城都　南：七岛、橘子群岛　北：高地　东：扩展\n悬停区域查看公共设施（旧档以实际建筑为准）";content.add_child(reserved)
	var grid:=GridContainer.new();grid.columns=9 if region_atlas_overview else 7;content.add_child(grid)
	grid.add_theme_constant_override("h_separation",3);grid.add_theme_constant_override("v_separation",3)
	var info:=Label.new();info.custom_minimum_size=Vector2(610,62);info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	info.max_lines_visible=4;info.add_theme_font_size_override("font_size",12);info.add_theme_color_override("font_color",Color("#d0e8da"))
	info.text="悬停查看区域地貌、特产线索、交通与公共设施。◆ 地标   ▣ 公共设施"
	var initial_info:=info.text
	var colors:Dictionary={"forest":"#326544","grassland":"#799d4b","wetland":"#397f9d","highland":"#847c73","lowland":"#71834b","coast":"#256d9c","rainforest":"#185b32","savanna":"#ab9546","desert":"#c1a06b","taiga":"#365e60","tundra":"#879b9e","snow":"#b9d4e7","ocean":"#244e88","volcanic":"#974c36"}
	var center:=RegionAtlas.point(region_active)
	var hero:Dictionary=player_native_actor()
	var adventure_sites:Dictionary=ecology.HumanNPC.Adventure.destinations(hero) if not hero.is_empty() else {}
	if not hero.is_empty():
		var progress:=Label.new();progress.text=ecology.HumanNPC.Adventure.label(hero)+"  |  ◇ 待挑战  ✓ 已获得  × 联盟未解锁";content.add_child(progress)
	var bounds:Rect2i=RegionAtlas.Layout.BOUNDS if region_atlas_overview else Rect2i(center-Vector2i(3,3),Vector2i(7,7))
	for y in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):
			var id:=RegionAtlas.key(Vector2i(x,y));var tile:=RegionAtlas.tile(id,RegionAtlas.SEED,true,region_atlas_overview,true)
			if tile.is_empty():
				grid.add_child(Label.new());continue
			var plan:Dictionary=RegionAtlas.planned_location(id)
			var panel:=PanelContainer.new();var style:=StyleBoxFlat.new()
			style.bg_color=Color(colors.get(plan.get("planned_biome",tile.biome) if region_atlas_overview else tile.biome,"#52635b"));style.set_corner_radius_all(3);style.set_content_margin_all(3)
			if region_atlas_overview and plan.get("kind","")=="settlement":style.bg_color=Color("#785b37")
			if region_atlas_overview:panel.custom_minimum_size=Vector2(70,43)
			if adventure_sites.has(id) and id!=region_active:
				var destination:Dictionary=adventure_sites[id]
				style.border_color=Color("#6ec986") if destination.earned else Color("#777777") if destination.locked else Color("#e4b85b");style.set_border_width_all(2)
			if id==region_active:style.border_color=Color("#ffda76");style.set_border_width_all(2)
			panel.add_theme_stylebox_override("panel",style);grid.add_child(panel)
			var label:=Label.new();label.text=("%s %s\n%s"%["★" if id==region_active else "●" if region_visited.has(id) else "◇" if region_dormant.has(id) else "○",id,plan.get("label",tile.name) if region_atlas_overview else tile.name]);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.add_theme_font_size_override("font_size",12 if region_atlas_overview else 13);panel.add_child(label)
			if not plan.is_empty():
				panel.mouse_filter=Control.MOUSE_FILTER_STOP;label.mouse_filter=Control.MOUSE_FILTER_IGNORE
				var route_names:Array=RegionAtlas.Layout.corridors(Vector2i(x,y))
				var facilities:Array=preload("res://runtime/ecology/ecology_kanto_services.gd").local(id)
				var built_here:bool=id==region_active and ecology.totals.has("kanto_urban_v1")
				if built_here:facilities=ecology.totals.kanto_urban_v1
				var facility_names:Array=[]
				for row in facilities:
					if row.use=="住宅":continue
					var mark:String=row.get("landmark","")
					var name_:String=RegionAtlas.Layout.LANDMARKS[mark].label if mark!="" else row.use
					if not name_ in facility_names:facility_names.append(name_)
				var services_text:=("\n当前已建：" if built_here else "\n新版设施规划：")+("无公共设施" if facility_names.is_empty() else "、".join(facility_names))
				if adventure_sites.has(id):
					var destination:Dictionary=adventure_sites[id]
					var status:String="✓" if destination.earned else "×" if destination.locked else "◇"
					label.text+=" "+status
					services_text+="\n"+("已获得荣誉" if destination.earned else "需八枚徽章" if destination.locked else "该地区待真实挑战")
				var marks:Array=RegionAtlas.Layout.markers(Vector2i(x,y))
				var eco=preload("res://runtime/ecology/ecology_kanto_biomes.gd")
				var biome:String=ecology.get_meta("regional_climate",{}).get("biome",tile.biome) if id==region_active else tile.biome
				var detail:String="\n生态地貌："+eco.BIOME_NAMES.get(biome,tile.name)+" · 资源线索："+eco.HINTS.get(biome,"自然资源")
				if id==region_active:
					var facts:Dictionary=eco.summary(ecology)
					detail+="\n实际野生种类：%d  树果种类：%d  矿物类型：%d"%[facts.species.size(),facts.berries.size(),facts.ores.size()]
					var names:Array=facts.species.keys();names.sort_custom(func(a,b):return facts.species[a]>facts.species[b])
					if not names.is_empty():detail+="\n常见："+", ".join(names.slice(0,4).map(func(n):return ecology.Profiles.name_of(n)))
					if not facts.ores.is_empty():detail+=" · 矿物："+"/".join(facts.ores.keys().map(func(n):return preload("res://runtime/ecology/ecology_mineral_catalog.gd").ROWS[n].name))
				else:detail+="\n未实地核验的资源不显示库存"
				var route_text:="、".join(route_names.map(func(n):return str(n)+"号路"))
				panel.tooltip_text=plan.label+" · "+str(plan.get("status",""))+detail+"\n路线："+route_text+"\n地标："+str(marks.map(func(k):return RegionAtlas.Layout.LANDMARKS[k].label))+services_text
				if region_atlas_overview:
					var icons:=""
					if not marks.is_empty():icons+=" ◆"
					if not facilities.is_empty():icons+=" ▣"
					var exits:=preload("res://runtime/ecology/ecology_kanto_transport.gd").exits(id)
					for peer in exits:
						var delta:=RegionAtlas.point(peer)-Vector2i(x,y)
						icons+={Vector2i.UP:"↑",Vector2i.RIGHT:"→",Vector2i.DOWN:"↓",Vector2i.LEFT:"←"}.get(delta,"")
					label.text+=icons
				panel.mouse_entered.connect(func():info.text=panel.tooltip_text;_fit_region_atlas.call_deferred())
				panel.mouse_exited.connect(func():info.text=initial_info;_fit_region_atlas.call_deferred())
	content.add_child(info)
	var close:=Button.new();close.text="关闭";close.pressed.connect(func():region_panel.hide());content.add_child(close)
	_fit_region_atlas.call_deferred()

func show_world_reservations(content:VBoxContainer)->void:
	for child in content.get_children():
		child.hide();child.queue_free()
	var title:=Label.new();title.text="世界大区 · 地理预留";title.add_theme_font_size_override("font_size",22);content.add_child(title)
	var note:=Label.new();note.text="规划坐标不是已建成地图；远洋连接尚未开放。";content.add_child(note)
	var grid:=GridContainer.new();grid.columns=3;content.add_child(grid)
	var layout=RegionAtlas.Layout
	for id in layout.WORLD_REGIONS:
		var spec:Dictionary=layout.WORLD_REGIONS[id];var r:Rect2i=layout.region_rect(id)
		var box:=PanelContainer.new();var skin:=StyleBoxFlat.new()
		skin.bg_color=Color("#365b45") if id=="kanto" else Color("#30444e")
		skin.set_corner_radius_all(4);skin.set_content_margin_all(6)
		box.add_theme_stylebox_override("panel",skin);box.custom_minimum_size.x=156;grid.add_child(box)
		var label:=Label.new();label.text="%s · %s\n%d,%d  %d×%d"%[spec.label,"规划" if id=="kanto" else "预留",r.position.x,r.position.y,r.size.x,r.size.y]
		label.add_theme_font_size_override("font_size",13);box.add_child(label)
		box.tooltip_text=spec.group+"\n"+str(spec.get("districts",spec.get("aliases",[])))
	var back:=Button.new();back.text="返回区域地图";content.add_child(back)
	back.pressed.connect(func():region_panel.hide();toggle_region_atlas())
	var close:=Button.new();close.text="关闭";content.add_child(close);close.pressed.connect(func():region_panel.hide())

# One remote model maximum. Actual native simulation, not guessed changes
# to age/population/inventory. Work is committed only at a complete tick.
func pump_region_background(delta:float)->void:
	if ecology==null or not ecology.initialized or ecology.biology_pending() or not region_pending.is_empty() or busy:return
	var now:=RegionSession.clock(ecology)
	if region_worker.active():
		var result:=region_worker.poll()
		if result.is_empty():return
		var job:=region_work.duplicate();region_work.clear()
		if not job.get("async",false):return # invalidated by travel/restore
		if not result.get("ok",false):
			# A transient worker or IPC failure must not permanently turn
			# the next expensive map restore into a main-thread operation.
			region_background_failures+=1;region_background_retry_streak+=1
			region_work_cooldown=minf(8.0,pow(2.0,mini(3,region_background_retry_streak-1)))
			return
		var id:String=job.id
		if job.get("kind","")=="surface_preview":
			if result.get("id")==id and id!=region_active and job.get("preview_origin")==region_active and int(job.epoch)==region_epoch and region_dormant.get(id,"")==job.prior and result.get("surface",{}) is Dictionary and not result.get("surface",{}).is_empty() and region_surface_wanted.has(id):
				region_surface_cache[id]={"source":job.prior,"payload":result.surface};region_background_retry_streak=0
			return
		if result.get("id")!=id or int(result.get("clock",-1))!=int(job.goal) or int(job.goal)>now or id==region_active or int(job.epoch)!=region_epoch or region_dormant.get(id,"")!=job.prior or not result.get("snapshot") is String:
			region_background_failures+=1;return
		region_dormant[id]=result.snapshot
		if job.get("preview_origin","")==region_active and region_surface_wanted.has(id) and result.get("surface",{}) is Dictionary and not result.get("surface",{}).is_empty():region_surface_cache[id]={"source":result.snapshot,"payload":result.surface}
		region_clock_cache[id]=int(result.clock)
		# These derived directories were generated from the same validated
		# snapshot in the isolated worker. Avoid parsing the full map again
		# on the main thread. Migration still restores and verifies owners.
		if result.get("identities") is Dictionary:
			region_identity_cache[id]=result.identities
			region_identity_source[id]=result.snapshot
		if result.get("departure") is Dictionary:
			region_departure_source[id]=result.snapshot
			region_remote_departures.erase(id)
			if not result.departure.is_empty():region_remote_departures[id]=result.departure
		region_background_setup_usec+=int(result.get("setup_us",0));region_background_total_usec+=int(result.get("total_us",0))
		region_background_event_steps+=int(result.get("event_steps",0))
		region_background_retry_streak=0
		region_background_commits+=1;live_save_dirty=true
		return
	if region_work.is_empty():
		region_work_cooldown-=delta
		if region_work_cooldown>0.0:return
		region_work_cooldown=0.10
		if region_migration_priority=="":
			var preview_job:=region_surface_request(now)
			if not preview_job.is_empty() and region_worker.start(preview_job):region_work=preview_job;return
		if now<region_epoch+480:return
		var id:=RegionSession.next_remote_due(region_active,region_dormant,region_epoch,now,region_clock_cache,region_rare_horizons)
		var priority:=region_migration_priority
		var prioritized:bool=(not region_priority_last or id=="") and priority!="" and priority!=region_active and RegionAtlas.valid_id(priority) and (not region_dormant.has(priority) or int(region_clock_cache.get(priority,region_epoch))<now)
		if prioritized:id=priority
		if id=="":return
		var horizon:int=now if prioritized else int(region_rare_horizons.get(id,now))
		if region_async_enabled and region_worker.available():
			var base:int=int(region_clock_cache.get(id,region_epoch))
			var job:Dictionary={"id":id,"prior":str(region_dormant.get(id,"")),"epoch":region_epoch,"base":base,"goal":RegionSession.remote_goal(base,horizon),"tier":RegionSession.remote_tier(region_active,id),"async":true,"known":region_known_ids(),"habitat_owner":true}
			if not region_dormant.has(id):
				job.kind="discover";job.base=now;job.goal=now
			if region_worker.start(job):
				region_work=job;region_priority_last=prioritized
				if prioritized:region_migration_priority=""
				return
			region_background_failures+=1;region_background_retry_streak+=1
			region_work_cooldown=minf(8.0,pow(2.0,mini(3,region_background_retry_streak-1)))
			return
		var next:Ecology
		if region_dormant.has(id):next=RegionSession.restore_native(id,RegionSession.decode(region_dormant[id]),region_known_ids())
		else:next=RegionSession.create_at_epoch(id,now)
		if next==null:return
		region_priority_last=prioritized
		if prioritized:region_migration_priority=""
		region_work={"id":id,"model":next,"goal":RegionSession.remote_goal(RegionSession.clock(next),horizon),"tier":RegionSession.remote_tier(region_active,id)}
	var next:Ecology=region_work.model
	if not RegionSession.advance_remote_toward(next,int(region_work.goal),2500,int(region_work.tier)):return
	region_dormant[region_work.id]=RegionSession.encode(next.snapshot())
	region_clock_cache[region_work.id]=RegionSession.clock(next)
	region_background_commits+=1;region_work.clear()
	live_save_dirty=true

func _exit_tree()->void:
	simulation_finish();simulation_owner.shutdown()
	if orbit_mouse:orbit_capture(false)
	if region_terrain_thread!=null:region_terrain_thread.wait_to_finish();region_terrain_thread=null
	region_worker.shutdown()
	super._exit_tree()
func _notification(what:int)->void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST:simulation_finish()
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and orbit_mouse:orbit_capture(false)
	super._notification(what)

func region_known_from(active:Dictionary,dormant:Dictionary)->Dictionary:
	return RegionSession.known_ids(active,dormant)
func region_known_ids()->Dictionary:
	var known:Dictionary={}
	for uid in ecology.animals:known[uid]=true
	for uid in ecology.habitat_records:known[uid]=true
	for uid in ecology.population_retired:known[uid]=true
	for id in ecology.trainers:known[id]=true
	for id in region_identity_cache.keys():
		if not region_dormant.has(id):region_identity_cache.erase(id);region_identity_source.erase(id)
	for id in region_dormant:
		if region_identity_source.get(id,"")!=region_dormant[id]:
			var saved:Variant=RegionSession.decode(region_dormant[id])
			if not saved is Dictionary:continue
			var ids:Dictionary={}
			for uid in saved.animals:ids[uid]=true
			for uid in saved.get("population_retired",{}):ids[uid]=true
			for trainer in saved.get("trainers",{}):ids[trainer]=true
			region_identity_cache[id]=ids;region_identity_source[id]=region_dormant[id]
		known.merge(region_identity_cache[id],false)
	return known
func find_region_departure(w:Ecology)->String:
	for uid in w.animals:
		if w.animals[uid].has("region_journey") and RegionMigration.ready(w,w.animals[uid]):return uid
	return ""
func refresh_remote_departures()->void:
	for id in region_departure_source.keys():
		if not region_dormant.has(id):region_departure_source.erase(id);region_remote_departures.erase(id)
	for id in region_dormant:
		if region_departure_source.get(id,"")==region_dormant[id]:continue
		region_departure_source[id]=region_dormant[id];region_remote_departures.erase(id)
		var saved:Variant=RegionSession.decode(region_dormant[id])
		if not saved is Dictionary:continue
		var hint:=RegionSession.departure(saved)
		if not hint.is_empty():
			region_remote_departures[id]=hint
			region_clock_cache[id]=RegionSession.snapshot_clock(saved)
func wild_lease_allowed()->bool:
	return wild_scoped_enabled and wild_scoped_lease_enabled and not simulation_owner.active() and not primary_panel_open() and not dialog_open and not human_fight.active() and trainer_ball_flight==null and ecology.get_signal_connection_list("ecology_receipt").is_empty() and not (is_instance_valid(movement) and movement.is_running()) and not (is_instance_valid(player_pose_tween) and player_pose_tween.is_running())
func start_wild_lease(task:Callable)->bool:
	independent_publication_ready=independent_render_enabled and orbit_continuous and is_instance_valid(native_orbit_depth) and native_orbit_depth.active and not native_orbit_depth.underground
	if independent_publication_ready:render_publication.capture_camera(ecology,native_avatar.uid,cell)
	simulation_pause_readers()
	if simulation_owner.start_transaction(task):return true
	for n in simulation_reader_modes:
		if is_instance_valid(n):n.set_process(true)
	simulation_reader_modes.clear()
	return false
func start_dormant_wild_lease(from:String,target:String,uid:String,prior:Variant)->bool:
	if not wild_lease_allowed():return false
	var goal:=RegionSession.clock(ecology)
	var known:=region_known_ids()
	if not start_wild_lease(RegionTransfer.prepare_leased_dormant.bind(ecology,from,target,uid,known,prior,goal,region_active)):return false
	region_wild_pending={"uid":uid,"from":from,"id":target,"goal":goal,"lease_started":true}
	busy=true
	return true
func pump_region_migration(delta:float)->void:
	if ecology==null or busy or dialog_open or ecology.biology_pending() or not region_pending.is_empty() or not region_wild_pending.is_empty():return
	region_migration_cooldown-=delta
	if region_migration_cooldown>0:return
	region_migration_cooldown=0.3
	var uid:=find_region_departure(ecology)
	if uid=="":
		refresh_remote_departures()
		if region_remote_departures.is_empty():return
		var ids:=region_remote_departures.keys();ids.sort()
		for source_id in ids:
			var row:Dictionary=region_remote_departures[source_id]
			if start_remote_transition(source_id,row.target,row.uid):return
		return
	var target:String=ecology.animals[uid].region_journey.to
	# Never make a visible world wait while a distant map repays a
	# large historical debt. Give it ordinary background work instead.
	# A ready physical journey stays with its original owner until both
	# clocks really meet; the native expiry rule remains in force.
	if region_worker.active() or not region_work.is_empty():return
	if not region_dormant.has(target) or RegionSession.clock(ecology)-int(region_clock_cache.get(target,region_epoch))>REGION_MIGRATION_MAX_SYNC_STEPS:
		region_migration_priority=target;region_migration_deferrals+=1
		return
	if region_dormant.has(target) and start_dormant_wild_lease(region_active,target,uid,region_dormant[target]):return
	var next:Ecology
	if region_worker.active():region_worker.cancel()
	region_work.clear()
	if region_dormant.has(target):next=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),region_known_ids())
	else:next=RegionSession.create_at_epoch(target,RegionSession.clock(ecology))
	if next==null or RegionSession.clock(next)>RegionSession.clock(ecology):return
	region_wild_pending={"uid":uid,"id":target,"from":region_active,"source":ecology,"model":next,"goal":RegionSession.clock(ecology)}
	busy=true
	pump_wild_transition()
# A dormant departure is a real native journey stored in its snapshot.
# Both models must reach the same clock before ownership may change.
func start_remote_transition(source_id:String,target:String,uid:String)->bool:
	if not region_dormant.has(source_id) or RegionAtlas.neighbor(source_id,RegionMigration.delta(source_id,target))!=target:return false
	if target==region_active:
		if region_worker.active() or not region_work.is_empty():return false
		var saved:Variant=region_dormant[source_id]
		var row:Dictionary=region_remote_departures.get(source_id,{})
		var departure_clock:int=int(region_clock_cache.get(source_id,-1))
		var species:Variant=row.get("species",null)
		# Consume derived fields only for the exact immutable receipt.
		if species==null or departure_clock<0 or region_departure_source.get(source_id)!=saved or row.get("uid")!=uid or row.get("target")!=target:
			saved=RegionSession.decode(saved)
			if not saved is Dictionary or not saved.get("animals",{}).has(uid):return false
			species=saved.animals[uid].species_id
			departure_clock=RegionSession.snapshot_clock(saved)
		# The actual live destination has no available family slot. This
		# is a rejected admission, not a cross-clock transfer. Cancel just
		# the source's pending journey in its own authoritative snapshot.
		if not ecology.PopulationLimit.room(ecology,species) and region_async_enabled and region_worker.available():
			var rejection:Dictionary={"kind":"remote_reject","async":true,"uid":uid,"from":source_id,"id":target,"source_prior":region_dormant[source_id],"prior":"","epoch":region_epoch,"base":departure_clock,"species":species,"known":region_known_ids()}
			if region_worker.start(rejection):
				region_wild_pending=rejection;return true
			return false
		if RegionSession.clock(ecology)-departure_clock>REGION_MIGRATION_MAX_SYNC_STEPS:
			region_migration_priority=source_id;region_migration_deferrals+=1
			return false
		if start_dormant_wild_lease(source_id,target,uid,saved):return true
	if region_async_enabled and region_worker.available() and target!=region_active:
		# LongEvent-style isolated job: no map restoration or full native
		# transaction validation on the main thread. Keep local play alive.
		if region_worker.active():return false
		var source_clock:int=int(region_clock_cache.get(source_id,-1))
		var dest_clock:int=int(region_clock_cache.get(target,region_epoch))
		if source_clock<0:
			var saved:Variant=RegionSession.decode(region_dormant[source_id])
			if not saved is Dictionary:return false
			source_clock=RegionSession.snapshot_clock(saved);region_clock_cache[source_id]=source_clock
		if region_dormant.has(target) and not region_clock_cache.has(target):
			var saved:Variant=RegionSession.decode(region_dormant[target])
			if not saved is Dictionary:return false
			dest_clock=RegionSession.snapshot_clock(saved);region_clock_cache[target]=dest_clock
		var goal:=maxi(source_clock,dest_clock)
		if goal>RegionSession.clock(ecology):return false
		var lagging:=RegionSession.transfer_lagging(source_id,target,source_clock,dest_clock,region_dormant.has(target))
		if lagging!="":
			region_migration_priority=lagging;region_migration_deferrals+=1
			return false
		var job:Dictionary={"kind":"remote_transfer","async":true,"uid":uid,"from":source_id,"id":target,"source_prior":region_dormant[source_id],"prior":str(region_dormant.get(target,"")),"epoch":region_epoch,"dest_epoch":goal if not region_dormant.has(target) else region_epoch,"goal":goal,"known":region_known_ids()}
		if region_worker.start(job):
			region_wild_pending=job
			return true
		return false
	var known:=region_known_ids()
	var source:=RegionSession.restore_native(source_id,RegionSession.decode(region_dormant[source_id]),known)
	if source==null or not source.animals.has(uid) or not RegionMigration.ready(source,source.animals[uid]):
		region_remote_departures.erase(source_id);return false
	var destination:Ecology
	if target==region_active:destination=ecology
	elif region_dormant.has(target):destination=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),known)
	else:destination=RegionSession.create_at_epoch(target,RegionSession.clock(source))
	if destination==null:return false
	var goal:=maxi(RegionSession.clock(source),RegionSession.clock(destination))
	if goal>RegionSession.clock(ecology):return false
	if region_worker.active():region_worker.cancel()
	region_work.clear()
	region_wild_pending={"uid":uid,"from":source_id,"id":target,"source":source,"model":destination,"goal":goal}
	busy=true
	pump_wild_transition()
	return true
# A validated wildlife-only transfer changes ownership, not the map.
# Preserve terrain, GPU buffers, camera and neighbors on the same surface.
# Any uncertain or interactive state uses the original full scene path.
var wild_scoped_enabled:=true
var wild_scoped_worker_enabled:=false # Experimental: cold worker stalls the ecological clock.
var wild_scoped_worker_commits:=0
var wild_scoped_lease_enabled:=true
var wild_scoped_lease_commits:=0
var wild_scoped_commits:=0
var wild_scene_rebind_enabled:=true
var wild_scene_rebinds:=0
var wild_scene_reloads:=0
func rebind_wild_surface(original:Ecology,next:Ecology,avatar_id:String)->bool:
	if not wild_scene_rebind_enabled or not is_instance_valid(ecology_view) or not is_ecology_map(map_id) or ecology_view.world!=original:return false
	if primary_panel_open() or dialog_open or human_fight.active() or trainer_ball_flight!=null or not player_intent.is_empty() or player_nav_goal.x>=0 or not trainer_input_queue.is_empty() or not orbit_grid_intent.is_empty():return false
	if not gear_pending.is_empty() or not craft_job.is_empty() or not build_pending.is_empty() or build_mode!="" or not human_pending.is_empty() or not survival_food_pending.is_empty() or not ecology_view.research_pending.is_empty():return false
	if original.map_width!=next.map_width or original.map_height!=next.map_height or RegionSession.clock(original)!=RegionSession.clock(next):return false
	if original.resources!=next.resources or original.soil!=next.soil or original.caves!=next.caves or original.water_cells!=next.water_cells:return false
	for k in ["surface_height_revision","surface_height_edits","natural_landforms_v2","regional_water_v2"]:
		if original.totals.get(k)!=next.totals.get(k):return false
	if avatar_id!="":
		var a:Dictionary=next.animals.get(avatar_id,{})
		if not a.get("player_avatar",false) or not native_avatar.at_view(self,a,map_id,cell) or native_avatar.moving or not native_avatar.queued.is_empty():return false
	# No scene replacement. Same geometry, new validated data owner.
	ecology_view.world=next
	ecology_view.local_resources.clear();ecology_view.local_resource_minute=-1
	ecology_view.resource_scope_stamp.clear()
	orbit_publish(true)
	next.player_obstacle=cell;next.player_previous=Vector2i(-1,-1);next.cave_player={}
	if avatar_id!="":native_avatar.attach(self,avatar_id)
	if region_surface_origin==region_active and region_surface_world==original.get_instance_id():region_surface_world=next.get_instance_id()
	ecology_view.sync_actors(false)
	ecology_view.refresh_roof_visibility(cell)
	ecology_view.update_hud()
	live_view_dirty=true
	climate_visual_minute=-1
	wild_scene_rebinds+=1
	return true

func pump_wild_transition()->void:
	if simulation_owner.active() or region_wild_pending.is_empty():return
	if region_wild_pending.get("async",false):
		pump_remote_transfer();return
	var source:Ecology=region_wild_pending.source;var next:Ecology=region_wild_pending.model
	var goal:int=region_wild_pending.goal
	if RegionSession.clock(source)>goal or RegionSession.clock(next)>goal:
		# Never leave the scene permanently busy on an invalid transaction
		# goal; neither dormant snapshot has been published.
		region_wild_pending.clear();busy=false;live_clock_wall_usec=0;region_migration_cooldown=2.0
		push_warning("Wild transfer clock exceeded target; original owners retained")
		return
	if not region_wild_pending.has("lease_receipt"):
		if source==ecology:
			if not RegionSession.advance_toward(source,goal,4000):return
		elif not RegionSession.advance_remote_toward(source,goal,4000,2):return
		if next==ecology:
			if not RegionSession.advance_toward(next,goal,4000):return
		elif not RegionSession.advance_remote_toward(next,goal,4000,2):return
	var uid:String=region_wild_pending.uid;var target:String=region_wild_pending.id;var from:String=region_wild_pending.from
	var tx:Dictionary={}
	var packed_rows:Dictionary={}
	if region_wild_pending.has("lease_receipt"):
		var reply:Dictionary=region_wild_pending.lease_receipt
		tx=reply.tx;packed_rows=reply.rows
		if tx.get("ok",false) and tx.get("in_place",false):wild_scoped_lease_commits+=1
	elif region_wild_pending.has("scoped_stage"):
		var result:=region_worker.poll()
		if result.is_empty():return
		var staged:Dictionary=region_wild_pending.scoped_stage
		if not result.get("ok",false) or result.get("kind","")!="scoped_validate" or result.get("uid","")!=uid or result.get("from","")!=from or result.get("id","")!=target or int(result.get("goal",-1))!=goal:
			# Transport failure is not an ecological rejection. Keep the
			# original journey, owner and snapshots for a later retry.
			region_wild_pending.clear();busy=false;region_migration_cooldown=2.0;return
		if result.validated:
			packed_rows=result.rows
			var valid_rows:=true
			for id in [from,target]:
				if id==region_active:continue
				var row:Dictionary=packed_rows.get(id,{})
				if int(row.get("clock",-1))!=goal or not row.get("snapshot") is String or not row.get("identities") is Dictionary or not row.get("departure") is Dictionary:valid_rows=false
			if valid_rows:tx=RegionTransfer.commit_scoped(source,next,from,target,uid,staged)
			if not tx.get("ok",false):
				region_wild_pending.clear();busy=false;region_migration_cooldown=2.0;return
			wild_scoped_worker_commits+=1
		else:
			tx=RegionTransfer.prepare(source,next,from,target,"wild",uid,Vector2i.ZERO,cell,region_known_ids())
	else:
		var known:=region_known_ids()
		var batch:=false
		for a in source.animals.values():
			if a.uid!=uid and a.get("region_journey",{}).get("to","")==target and RegionMigration.ready(source,a):
				batch=true;break
		if wild_scoped_enabled:
			if wild_lease_allowed() and source.get_signal_connection_list("ecology_receipt").is_empty() and next.get_signal_connection_list("ecology_receipt").is_empty():
				if start_wild_lease(RegionTransfer.prepare_leased.bind(source,next,from,target,uid,known,batch,region_active)):
					region_wild_pending.lease_started=true;return
			if not batch and wild_scoped_worker_enabled and region_async_enabled and region_worker.available() and not region_worker.active():
				var staged:=RegionTransfer.stage_scoped(source,next,from,target,uid,known)
				if staged.ok:
					var job:Dictionary={"kind":"scoped_validate","from":from,"id":target,"uid":uid,"goal":goal,"active":region_active}
					job.merge(staged)
					if region_worker.start(job):
						region_wild_pending.scoped_stage=staged;return
			else:tx=RegionTransfer.prepare_scoped(source,next,from,target,uid,known,batch)
		if not tx.get("ok",false):tx=RegionTransfer.prepare(source,next,from,target,"wild",uid,Vector2i.ZERO,cell,known,batch)
		if batch and not tx.ok:tx=RegionTransfer.prepare(source,next,from,target,"wild",uid,Vector2i.ZERO,cell,known)
	var original:Ecology=ecology;var committed:=false
	if tx.ok:
		var active_next:Ecology=tx.source if from==region_active else tx.destination if target==region_active else null
		var admitted:=true
		if tx.get("in_place",false):
			wild_scoped_commits+=1
			# The current view, avatar, input queue, renderer and cohort owner
			# all still reference the same live model. Only actor membership
			# needs refreshing on the next presentation tick.
			if active_next!=null and is_instance_valid(ecology_view):
				ecology_view.visibility_elapsed=0.12;live_view_dirty=true
		elif active_next!=null:
			RegionSession.resume_local(active_next)
			var avatar_id:String=native_avatar.uid if native_avatar.active() else ""
			ecology=active_next;ecology.rt_fraction=original.rt_fraction
			if avatar_id!="":
				ecology.set_meta("native_player_uid",avatar_id);ecology.set_meta("direct_control_uid",avatar_id)
			admitted=rebind_wild_surface(original,active_next,avatar_id)
			if not admitted:
				wild_scene_reloads+=1
				admitted=load_map(map_id,cell,direction,true)
				if not admitted:ecology=original
				elif avatar_id!="":native_avatar.attach(self,avatar_id)
		if admitted:
			if from!=region_active:
				if packed_rows.has(from):publish_remote_transfer_row(from,packed_rows[from])
				else:publish_local_transfer_snapshot(from,tx.source_snapshot if tx.has("source_snapshot") else tx.source.snapshot(),goal)
			if target!=region_active:
				if packed_rows.has(target):publish_remote_transfer_row(target,packed_rows[target])
				else:publish_local_transfer_snapshot(target,tx.destination_snapshot if tx.has("destination_snapshot") else tx.destination.snapshot(),goal)
			committed=true;live_save_dirty=true
			if from!=region_active:region_remote_transfers+=tx.uids.size()
	if not committed:
		region_remote_rejections+=1
		# Roll back both tentative models. Clear only the original journey,
		# retaining the original individual and every other resource.
		var retained:Ecology=ecology if from==region_active else RegionSession.restore_native(from,RegionSession.decode(region_dormant[from]),region_known_ids())
		if retained!=null and retained.animals.has(uid):
			retained.animals[uid].erase("region_journey");retained.animals[uid].last_region_move=retained.minute
			if from!=region_active:region_dormant[from]=RegionSession.encode(retained.snapshot())
			live_save_dirty=true
	region_remote_departures.erase(from)
	region_wild_pending.clear();busy=false
	if committed:_commit_autosave()

func publish_local_transfer_snapshot(id:String,state:Dictionary,clock:int)->void:
	# Publish the exact validated snapshot and prime the identity directory
	# from that same immutable payload, avoiding a second JSON decode.
	var payload:=RegionSession.encode(state)
	var identities:Dictionary={}
	for rows in [state.animals,state.get("population_retired",{}),state.get("trainers",{})]:
		for uid in rows:identities[uid]=true
	region_dormant[id]=payload;region_clock_cache[id]=clock
	region_identity_cache[id]=identities;region_identity_source[id]=payload

func publish_remote_transfer_row(id:String,row:Dictionary)->void:
	region_dormant[id]=row.snapshot
	region_clock_cache[id]=int(row.clock)
	region_identity_cache[id]=row.identities;region_identity_source[id]=row.snapshot
	region_remote_departures.erase(id);region_departure_source[id]=row.snapshot
	if not row.departure.is_empty():region_remote_departures[id]=row.departure

func pump_remote_transfer()->void:
	var result:=region_worker.poll()
	if result.is_empty():return
	var job:=region_wild_pending;region_wild_pending={}
	var from:String=job.from;var target:String=job.id
	if not result.get("ok",false):
		region_background_failures+=1
		region_migration_cooldown=2.0
		push_warning("Remote migration job failed: "+str(result.get("error","unknown"))+" "+str(result.get("diagnostic","")).left(4096))
		return
	if job.get("kind","")=="remote_reject":
		if result.get("kind")!="remote_reject" or result.get("from")!=from or result.get("id")!=target or result.get("uid")!=job.uid or target!=region_active or from==region_active or int(job.epoch)!=region_epoch or region_dormant.get(from,"")!=job.source_prior:return
		var retained:Dictionary=result.get("source",{})
		if not retained.get("snapshot") is String or not retained.get("identities") is Dictionary or not retained.get("departure") is Dictionary or int(retained.get("clock",-1))!=int(job.base) or not retained.identities.has(job.uid):return
		publish_remote_transfer_row(from,retained)
		if result.get("rejected",false):region_remote_rejections+=1;live_save_dirty=true
		return
	# Optimistic publication is atomic and refuses stale owners. No live
	# map, resource or individual can be replaced by an obsolete receipt.
	if result.get("kind")!="remote_transfer" or result.get("from")!=from or result.get("id")!=target or result.get("uid")!=job.uid or from==region_active or target==region_active or int(job.epoch)!=region_epoch or region_dormant.get(from,"")!=job.source_prior or region_dormant.get(target,"")!=job.prior:return
	var source:Dictionary=result.get("source",{})
	if not source.get("snapshot") is String or not source.get("identities") is Dictionary or not source.get("departure") is Dictionary:return
	if result.get("accepted",false):
		var destination:Dictionary=result.get("destination",{})
		if not destination.get("snapshot") is String or not destination.get("identities") is Dictionary or not destination.get("departure") is Dictionary or int(source.get("clock",-1))!=int(job.goal) or int(destination.get("clock",-1))!=int(job.goal) or int(job.goal)>RegionSession.clock(ecology) or source.identities.has(job.uid) or not destination.identities.has(job.uid):return
		var wave:Variant=result.get("uids",[job.uid])
		if not wave is Array or wave.is_empty() or wave.size()>16 or job.uid not in wave:return
		var seen:Dictionary={}
		for migrant in wave:
			if not migrant is String or seen.has(migrant) or source.identities.has(migrant) or not destination.identities.has(migrant):return
			seen[migrant]=true
		publish_remote_transfer_row(from,source);publish_remote_transfer_row(target,destination)
		region_remote_transfers+=wave.size()
	else:
		if int(source.get("clock",-1))!=int(region_clock_cache.get(from,-2)) or not source.identities.has(job.uid):return
		publish_remote_transfer_row(from,source)
		if result.get("reason","")!="departure_not_ready":region_remote_rejections+=1
	live_save_dirty=true
