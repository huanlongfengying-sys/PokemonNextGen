extends SceneTree
func _initialize():call_deferred("run")
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var f=g.fieldwork
	var e:=InputEventKey.new();e.pressed=true;e.keycode=KEY_F
	g.get_viewport().push_input(e,true);await process_frame
	var first:Dictionary=f.rows[0];var tree:Dictionary=g.ecology.resources[first.id]
	g.trainer_menu.hide();g.trainer_menu.id_pressed.emit(0)
	var goal:Vector2i=g.player_nav_goal
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	var t:=Time.get_ticks_msec()
	while g.cell!=goal and Time.get_ticks_msec()-t<13000:await process_frame
	g.simulation_finish();g.ecology_clock_enabled=false
	print("WALK ",g.cell," goal ",goal," tree ",tree.cell," nearby ",f.nearby(g.ecology,g.cell,first)," notice ",g.ecology_view.interaction_notice)
	g.get_viewport().push_input(e,true);await process_frame
	var i:=-1
	for j in range(g.trainer_menu_rows.size()):
		var a:Dictionary=g.trainer_menu_rows[j]
		if a.kind=="field" and f.rows[int(a.value)].id==first.id:i=j
	print("INDEX ",i," menu ",g.trainer_menu.visible)
	var before:int=tree.stock
	if i>=0:
		g.trainer_menu.hide();g.trainer_menu.id_pressed.emit(i)
	var ok:bool=g.cell==goal and tree.has("nest") and tree.stock==before-4 and f.state.practice[1]==1
	print("WALK_RESULT ",ok," ",g.ecology_view.interaction_notice)
	root.remove_child(g);g.free();quit(0 if ok else 1)
