extends "res://tools/qa_building_components_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for item in ["ECO_BUILD_PC","ECO_BUILD_GENERATOR","ECO_BUILD_WALL_STEEL","ECO_BUILD_FLOOR_STONE","ECO_BUILD_WALL_GLASS"]:bag.add(item,2)
	bag.add("ECO_CHARCOAL",20);w.trainers[T.PLAYER].bag=bag.snapshot()
	var p:=site(g)
	check(p.x>=0,"formal clear site")
	if p.x<0:result();return
	var gen:=install(g,"GENERATOR",p,p+Vector2i.DOWN)
	var pc:=install(g,"PC",p+Vector2i.RIGHT,p+Vector2i(1,1))
	check(not gen.is_empty() and not pc.is_empty(),"formal build PC and power source")
	if pc.is_empty() or gen.is_empty():result();return
	check(stand(g,p+Vector2i.DOWN) and g.building_action(gen,"fuel"),"formal fuel")
	w.minute+=60;B.power_hourly(w)
	check(B.power_active(w,pc),"actual PC power")
	var uid:String=""
	for d in w.DIRS:
		var q:Vector2i=p+Vector2i(1,1)+d
		if not w.walkable(q):continue
		uid=w.spawn("PIKACHU",q,"FEMALE",false,[],true)
		if uid!="":break
	check(uid!="","native actor fixture")
	if uid=="":result();return
	T.bind(w,w.animals[uid],T.PLAYER,"POKEBALL",true,false)
	check(stand(g,p+Vector2i(1,1)) and g.building_action(pc,"pc"),"open formal PC dialog")
	await process_frame
	var view=g.pc_view
	check(is_instance_valid(view) and view.visible and view.list.item_count>=1 and not view.button.disabled,"actual visible PC list and enabled button")
	view.selected=uid;view.update_button();view.button.pressed.emit();await process_frame
	check(T.stored(w.animals[uid]),"deposit by real button")
	view.box_mode=true;view.refresh(true);view.selected=uid;view.update_button();view.button.pressed.emit();await process_frame
	check(not T.stored(w.animals[uid]),"withdraw by real button")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/material_pc_ui_dec13.png")
	view.hide()
	for row in [["WALL_STEEL",p+Vector2i(2,0),p+Vector2i(2,1)],["FLOOR_STONE",p+Vector2i(3,1),p+Vector2i(3,2)],["WALL_GLASS",p+Vector2i(3,0),p+Vector2i(3,1)]]:
		check(not install(g,row[0],row[1],row[2]).is_empty(),"formal material placement "+row[0])
	await capture_day(g,"material_buildings_dec13")
	result()
