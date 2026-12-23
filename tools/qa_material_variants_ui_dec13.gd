extends "res://tools/qa_building_components_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=true
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_BUILD_WALL","ECO_BUILD_WALL_STEEL","ECO_BUILD_WALL_GLASS","ECO_BUILD_ROOF_STEEL","ECO_BUILD_ROOF_GLASS","ECO_BUILD_TABLE_STEEL","ECO_BUILD_TABLE","ECO_BUILD_FLOOR_BRICK","ECO_BUILD_FLOOR_STONE"]:bag.add(id,2)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	g.open_craft("build");await process_frame
	var menu=g.craft_view
	check(is_instance_valid(menu) and menu.visible and menu.material_filter.visible,"actual material selector in construction dialog")
	if is_instance_valid(menu) and menu.visible:
		menu.category.select(0);menu.material_filter.select(5);menu.material_filter.item_selected.emit(5)
		var choices:Array=[]
		for i in range(menu.recipes.item_count):choices.append(str(menu.recipes.get_item_metadata(i)))
		check(choices.has("build_wall_steel") and choices.has("build_table_steel") and not choices.has("build_wall"),"steel selector shows all structural and furniture choices")
		check(choices.all(func(id):return B.TYPES[E.RECIPES[id].out].get("material","")=="steel"),"every steel result matches actual material")
		menu.select_recipe("build_wall_steel")
		check(menu.icon.texture!=null and menu.selected=="build_wall_steel" and not menu.place_button.disabled,"correct inventory thumbnail and actual placement option")
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://qa_reports/material_selector_dec13.png")
		menu.hide()
	var p:=site(g)
	check(p.x>=0,"clear formal region")
	if p.x<0:result();return
	var built:Dictionary={}
	for row in [["WALL",p,p+Vector2i.DOWN],["WALL_STEEL",p+Vector2i.RIGHT,p+Vector2i(1,1)],["WALL_GLASS",p+Vector2i(2,0),p+Vector2i(2,1)],["TABLE_STEEL",p+Vector2i(3,0),p+Vector2i(3,1)],["TABLE",p+Vector2i(3,2),p+Vector2i(3,1)],["FLOOR_BRICK",p+Vector2i(1,2),p+Vector2i(1,1)],["FLOOR_STONE",p+Vector2i(2,2),p+Vector2i(2,1)],["ROOF_STEEL",p+Vector2i(0,1),p+Vector2i(0,1)],["ROOF_GLASS",p+Vector2i(2,1),p+Vector2i(2,1)]]:
		var r:=install(g,row[0],row[1],row[2])
		check(not r.is_empty(),"formal material placement "+str(row[0]))
		if not r.is_empty():built[row[0]]=r
	if built.size()!=9:result();return
	check(stand(g,p+Vector2i(1,1)),"visible construction area")
	g.orbit_capture(true);g.orbit_set_pose(0.29,0.74)
	g.ecology_view.local_resource_minute=-1;g.ecology_view.sync_actors(false)
	await process_frame;await process_frame
	for k in built:
		var r:Dictionary=built[k]
		var s:Sprite2D=g.ecology_view.plants.get(r.id)
		check(is_instance_valid(s) and s.texture==B.texture(B.art(r,w.minute)),"real world texture "+k)
		if not is_instance_valid(s):continue
		var volume:Node2D=s.get_parent().get_node_or_null("BuildingVolume")
		if not is_instance_valid(volume):continue
		if k=="WALL_GLASS":check(volume.modulate.a<0.99,"glass wall volume translucent")
		if k=="ROOF_GLASS":check(volume.modulate.a<0.99,"glass roof volume translucent")
		if k=="TABLE_STEEL":check(volume.get_meta("face_rows",[]).any(func(n):return n.texture==B.texture("steel_wall")),"steel furniture 2.5D uses metal structural texture")
	await capture_day(g,"material_variants_gpu_dec13")
	result()
