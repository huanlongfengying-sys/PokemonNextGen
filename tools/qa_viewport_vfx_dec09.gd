extends SceneTree
const Formal=preload("res://runtime/formal_ecology.tscn")
const Scope=preload("res://runtime/ecology/ecology_visual_scope.gd")
const VFX=preload("res://runtime/ecology/ecology_battle_vfx.gd")
const B=preload("res://runtime/ecology/ecology_buildings.gd")
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	print("SCOPE_QA ","PASS " if ok else "FAIL ",label)
	if not ok:failures+=1
func run()->void:
	var g=Formal.instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;root.add_child(g)
	await process_frame
	if not is_instance_valid(g.ecology_view):check(false,"formal initialized");quit(1);return
	var w=g.ecology
	g.set_process(false);g.set_physics_process(false)
	g.camera.position_smoothing_enabled=false;g.camera.zoom=Vector2.ONE;g.camera.force_update_scroll()
	var v=g.ecology_view
	var site:Vector2i=g.cell
	v.sync_actors(false);v.embedded_visual_tick(0.2)
	check(v.render_region.has_point(site),"actual production camera initialized in legal region")
	var center:Vector2=g.camera.get_screen_center_position()
	var area:Rect2=v.camera_pixel_rect()
	var remote:=center+Vector2(1800,0)
	check(v.effect_visible(center) and not v.effect_visible(remote),"exact camera excludes remote point")
	check(not v.effect_visible(Vector2(area.end.x+20,center.y)) and v.effect_visible(Vector2(area.end.x+20,center.y),32.0),"only actual intersecting effect footprint survives edge")
	var a0:=Node2D.new();v.actor_layer.add_child(a0);a0.global_position=center
	var a1:=Node2D.new();v.actor_layer.add_child(a1);a1.global_position=remote
	var recipe:Dictionary={"mix":{"FIRE":100},"carrier":"ball"}
	VFX.sync(a0,v.animator,recipe,"ball","field",Vector2.ZERO,36,Vector2.RIGHT,1)
	VFX.sync(a1,v.animator,recipe,"ball","field",Vector2.ZERO,36,Vector2.RIGHT,1)
	check(a0.has_node("BattleVFX") and a0.get_node("BattleVFX").active and not a1.has_node("BattleVFX"),"actual near effect created; distant effect never allocated")
	var node=a0.get_node_or_null("BattleVFX")
	if node!=null:
		a0.global_position=remote;node.global_position=remote
		await process_frame;await process_frame
		check(not node.active and node.streams.all(func(p):return not p.emitting),"existing effect stops after leaving viewport")
	var lit_id:=""
	var cells:Rect2i=v.camera_cells()
	for y in range(cells.position.y+1,cells.end.y-1):
		for x in range(cells.position.x+1,cells.end.x-1):
			var q:=Vector2i(x,y)
			if not B.safe_cell(w,q,"ECO_BUILD_FIRE"):continue
			var stand:=q+Vector2i.LEFT
			if not w.walkable(stand):continue
			var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
			if bag==null:break
			if not bag.add("ECO_BUILD_FIRE",1):break
			w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
			if B.place(w,g.player_survival,"ECO_BUILD_FIRE",q,stand):
				lit_id=B.id_at(q);w.resources[lit_id].building.fuel_until=w.minute+120;break
		if lit_id!="":break
	check(lit_id!="","real campfire fixture installed")
	if lit_id!="":
		v.local_resource_minute=-1;v.sync_actors(false);v.update_local_effects()
		if v.plants.has(lit_id):
			var plant:Node2D=v.plants[lit_id].get_parent()
			var light:PointLight2D=plant.get_node_or_null("CampfireLight")
			var flame:AnimatedSprite2D=plant.get_node_or_null("CampfireFlame")
			check(light!=null and light.enabled and flame!=null and flame.is_playing(),"visible campfire emits actual light and animation")
			var original:Vector2=plant.position;plant.position+=Vector2(2400,0);v.update_local_effects()
			check(light!=null and not light.enabled and flame!=null and not flame.is_playing(),"offscreen campfire light and animation stop")
			plant.position=original;v.update_local_effects()
			check(light!=null and light.enabled and flame!=null and flame.is_playing(),"campfire presentation resumes in view")
		else:check(false,"campfire in rendered section")
	g.refresh_climate_visual()
	var rain=g.climate_rain;rain.configure(w,g.camera,"storm",0.25,v.render_region)
	await create_timer(0.5).timeout
	var before:Dictionary=w.snapshot()
	var old_view:Rect2=rain.view_rect()
	g.camera.global_position+=Vector2(120,0);g.camera.force_update_scroll()
	await process_frame;await process_frame
	var new_view:Rect2=rain.view_rect()
	check(rain.drops.all(func(d):return new_view.has_point(d.at)) and rain.impacts.all(func(h):return new_view.has_point(h.at)),"rain landing and impact records culled to current view")
	var after:Dictionary=w.snapshot()
	if after!=before:
		for k in before:
			if before[k]!=after.get(k):print("SNAPSHOT_DIFF ",k)
	check(after==before,"visual culling changes no authoritative ecology data")
	check(g.autosave_store==null and not g.autosave_enabled,"no official journal opened")
	print("SCOPE_QA_RESULT failures=",failures," actor_count=",v.actors.size()," animation_calls=",v.animation_calls_last," rain=",rain.last_drops," impacts=",rain.last_ground+rain.last_water)
	quit(0 if failures==0 else 1)
