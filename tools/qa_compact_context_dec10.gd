extends "res://tools/qa_components24_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;g.orbit_capture(false)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_CORD","ECO_WOOD","ECO_RAW_METAL"]:bag.add(id,40)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	check(craft(g,"CHEST"),"paid chest")
	var p:=site(g);var chest:=install(g,"CHEST",p,p+Vector2i.DOWN)
	check(not chest.is_empty(),"actual chest placement")
	if chest.is_empty():result();return
	w.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual()
	g.camera.reset_smoothing();g.camera.force_update_scroll()
	await process_frame;await process_frame
	var screen:Vector2=g.actor_layer.get_global_transform_with_canvas()*Vector2(p*32+Vector2i(16,16))
	# The shared orbit renderer now picks actual projected triangles. Derive
	# an on-screen opaque point of the real chest, rather than its old grid center.
	var depth=g.native_orbit_depth
	if is_instance_valid(depth) and depth.active:
		var found:=false
		for row in depth.proxies.values():
			if not row.has("vertices") or not is_instance_valid(row.source):continue
			var parent:Node=row.source
			while parent!=null and not parent.has_meta("depth_target"):parent=parent.get_parent()
			if parent==null or parent.get_meta("depth_target").get("resource","")!=chest.id:continue
			var vertices:PackedVector3Array=row.vertices
			for i in range(0,vertices.size(),3):
				var a:Vector3=depth.pick_vertex(vertices[i],row.projected)
				var b:Vector3=depth.pick_vertex(vertices[i+1],row.projected)
				var c:Vector3=depth.pick_vertex(vertices[i+2],row.projected)
				var q:Vector3=(a+b+c)/3.0
				var candidate:Vector2=depth.transform_to_screen*Vector2(q.x,q.y)
				if depth.pick(candidate).get("resource","")==chest.id:screen=candidate;found=true;break
			if found:break
		print("projected chest point found=",found," screen=",screen)
	elif g.ecology_view.plants.has(chest.id):
		var sprite:Sprite2D=g.ecology_view.plants[chest.id]
		screen=sprite.get_global_transform_with_canvas()*sprite.get_rect().get_center()
	var opened:bool=g.player_resource_menu(screen)
	check(opened and g.trainer_menu_target==chest.id,"actual resource context")
	if opened:
		var leaves:Array=[]
		var maintenance:PopupMenu
		for child in g.trainer_menu.get_children():
			if child is PopupMenu and child.has_meta("compact_group"):
				for i in range(child.item_count):
					var id:int=child.get_item_id(i)
					leaves.append(id)
					if g.trainer_menu_rows[id].value=="resource_build_pack":maintenance=child
		check(is_instance_valid(maintenance) and leaves.size()>0 and g.trainer_menu.item_count<g.trainer_menu_rows.size(),"real submenu groups maintenance")
		await capture("ui_compact_final_context")
		g.trainer_menu.hide()
	check(g.building_action(chest,"storage"),"native storage opens")
	await capture("ui_compact_final_storage")
	check(is_instance_valid(g.storage_view) and g.storage_view.visible and g.storage_view.size.x<=380,"storage bounded side dock")
	g.close_player_panels()
	check(is_instance_valid(g.storage_view) and not g.storage_view.visible,"storage closes")
	result()
