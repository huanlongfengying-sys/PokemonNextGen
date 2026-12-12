extends SceneTree
func _initialize():call_deferred("run")
func paired(g)->bool:
	var view=g.ecology_view;var d=g.native_orbit_depth;var w=g.ecology
	var totals:Dictionary={"full":{"sync":0,"proxies":0,"draws":0,"casters":0},"scope":{"sync":0,"proxies":0,"draws":0,"casters":0}}
	var retained_shadow:=0;var invalid:=0;var rejected:=0;var samples:=0
	var compare:Array=[]
	# Alternate which pass runs first to avoid systematic warmup bias.
	for i in range(8):
		g.orbit_set_pose(float(i)*TAU/8.0,0.74)
		var old:Dictionary=w.snapshot()
		var images:Dictionary={}
		for mode in (["full","scope"] if i%2==0 else ["scope","full"]):
			if mode=="full":
				for id in view.plants:
					var s:Sprite2D=view.plants[id];var n:Node2D=s.get_parent()
					n.show()
					if w.resources[id].kind=="structure":view.project_building_plane(w.resources[id],s,n)
			else:view.update_resource_scope(true)
			d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			await process_frame;await RenderingServer.frame_post_draw
			var t:=Time.get_ticks_usec()
			d.sync(g.region_surface_nodes,g.trainer_ball_flight)
			totals[mode].sync+=Time.get_ticks_usec()-t
			await process_frame;await RenderingServer.frame_post_draw
			totals[mode].proxies+=d.proxies.size()
			totals[mode].casters+=d.solar.casters.size()
			totals[mode].draws+=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			images[mode]=d.buffer.get_texture().get_image()
			if mode=="scope":
				var area:Rect2=view.camera_pixel_rect()
				for id in view.plants:
					var s:Sprite2D=view.plants[id];var n:Node2D=s.get_parent()
					if not n.visible:
						rejected+=1
						if d.proxies.has(s.get_instance_id()) or d.solar.casters.has(s.get_instance_id()):invalid+=1
					elif s.visible and not area.intersects(view.VisualScope.sprite_rect(s,view)) and (d.solar.casters.has(s.get_instance_id()) or d.proxies.get(s.get_instance_id(),{}).get("batched",false)):
						retained_shadow+=1
		var a:Image=images.full;var b:Image=images.scope;var changed:=0;var pixels:=0
		for y in range(0,a.get_height(),3):
			for x in range(0,a.get_width(),3):
				var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y);pixels+=1
				if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:changed+=1
		compare.append(float(changed)/maxi(1,pixels))
		if i==0:
			a.save_png("res://qa_reports/fps_viewport_pair_full_dec11.png")
			b.save_png("res://qa_reports/fps_viewport_pair_scope_dec11.png")
		samples+=1
		if old!=w.snapshot():invalid+=1
		view.update_resource_scope(true)
	for mode in totals:
		totals[mode].sync=float(totals[mode].sync)/maxi(1,samples)/1000.0
		for k in ["proxies","casters","draws"]:totals[mode][k]=float(totals[mode][k])/maxi(1,samples)
	print("VIEWPORT_PAIRED ",JSON.stringify({"metrics":totals,"invalid":invalid,"excluded":rejected,"shadow_only_retained":retained_shadow,"image_delta_fraction":compare,"samples":samples}))
	return invalid==0 and rejected>0 and retained_shadow>0 and totals.scope.proxies<totals.full.proxies
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	g.orbit_capture(false)
	var w=g.ecology
	w.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	g.orbit_set_pose(0.0,0.74)
	for i in range(4):await process_frame
	g.set_process(false)
	var view=g.ecology_view;var depth=g.native_orbit_depth
	if not is_instance_valid(depth) or not depth.active:quit(2);return
	var before:Dictionary=w.snapshot()
	var total:=0;var pose_us:=0;var sync_us:=0;var draws:=0;var proxy_sum:=0;var caster_sum:=0
	var missed:=0;var hidden:=0;var visible_count:=0
	for i in range(32):
		await process_frame
		var start:=Time.get_ticks_usec()
		g.orbit_set_pose(float(i)*TAU/32.0,0.74)
		view.embedded_visual_tick(0.0)
		pose_us+=Time.get_ticks_usec()-start
		start=Time.get_ticks_usec()
		depth.sync(g.region_surface_nodes,g.trainer_ball_flight)
		sync_us+=Time.get_ticks_usec()-start
		var area:Rect2=view.camera_pixel_rect()
		for id in view.plants:
			var s:Sprite2D=view.plants[id]
			var body:Rect2=view.global_transform.affine_inverse()*s.global_transform*s.get_rect()
			if not s.get_parent().visible:
				hidden+=1
				if s.visible and area.intersects(body):missed+=1
			else:visible_count+=1
		proxy_sum+=depth.proxies.size()
		caster_sum+=depth.solar.casters.size()
		draws+=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		total+=1
		if i in [0,8,16,24] and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var label:="scoped" if view.has_method("update_resource_scope") else "baseline"
			root.get_texture().get_image().save_png("res://qa_reports/fps_viewport_%s_%d_dec11.png"%[label,i])
	var same:bool=before==w.snapshot()
	print("VIEWPORT_RESULT ",JSON.stringify({"frames":total,"pose_ms":pose_us/32000.0,"sync_ms":sync_us/32000.0,"draws":draws/32.0,"proxies":proxy_sum/32.0,"casters":caster_sum/32.0,"hidden":hidden/32.0,"visible":visible_count/32.0,"direct_visible_missed":missed,"snapshot_same":same}))
	var matched:=await paired(g) if view.has_method("update_resource_scope") else true
	quit(0 if same and missed==0 and matched else 1)
