extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	var p:=Vector2i(-1,-1);var q:=Vector2i(-1,-1)
	for y in range(game.cell.y-8,game.cell.y+9):
		for x in range(game.cell.x-8,game.cell.x+9):
			var z:=Vector2i(x,y)
			if w.distance(game.cell,z)<5 or w.distance(game.cell,z)>9 or not w.walkable(z) or not w.SpatialMotion.player_clear(w,z,z):continue
			if not game.ecology_view.camera_pixel_rect(0).has_point(game.feet(z)):continue
			if w.animals.values().any(func(a):return w.visible_body(a) and w.Motor.point(a).distance_to(Vector2(z)*32.0)<200):continue
			for d in w.DIRS:
				var end:Vector2i=z+d*4
				if not w.inside(end) or not w.walkable(end) or not w.SpatialMotion.player_clear(w,end,end):continue
				if not w.Habitat.sight_clear(w,Vector3(z.x*32,z.y*32,8),Vector3(end.x*32,end.y*32,8)):continue
				if not [1,2,3].all(func(i):return w.walkable(z+d*i)):continue
				p=z;q=end;break
			if p.x>=0:break
		if p.x>=0:break
	check(p.x>=0,"legal visible target >4 cells from player, foe outside engage range")
	if p.x<0:result();return
	var a:=actor(w,p,20,"TACKLE");var b:=actor(w,q,20,"TACKLE")
	check(not a.is_empty() and not b.is_empty(),"native same species actors")
	if a.is_empty() or b.is_empty():result();return
	game.ecology_view.sync_actors(false);game.camera.force_update_scroll();await process_frame
	var node:Node2D=game.ecology_view.actors.get(a.uid)
	check(is_instance_valid(node),"actual rendered selected actor")
	if not is_instance_valid(node):result();return
	var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_LEFT;click.pressed=true;click.position=node.get_global_transform_with_canvas()*Vector2(0,-8)
	game._unhandled_input(click)
	check(game.ecology_view.selected==a.uid,"left click selected exact visible actor")
	var key:=InputEventKey.new();key.keycode=KEY_G;key.pressed=true
	game.player_speed_button.focus_mode=Control.FOCUS_ALL
	game.player_speed_button.grab_focus()
	check(game.player_speed_button.has_focus(),"actual GUI focus")
	Input.parse_input_event(key)
	await process_frame
	check(w.rampage_ids.has(a.uid),"G toggles despite GUI focus and old four-cell limit")
	game.refresh_player_hud(0.2)
	check(game.player_hud_notice_panel.visible and game.player_hud_notice.text.contains("G"),"actual compact HUD reports switch")
	var initial:Vector2=w.Motor.point(a);var began:=false;var paid:=false;var moved:=false;var hit:=false
	for i in range(1800):
		w.advance_realtime(w.Motor.DT)
		if w.Motor.point(a).distance_to(initial)>4:moved=true
		if w.recent_events("rampage_bout_started").any(func(e):return e.uid==a.uid and e.data.target==b.uid):began=true
		if w.recent_events("rt_move_released").any(func(e):return e.uid==a.uid and w.Realtime.Stamina.valid_cost(e.data,e.data.move)):paid=true
		if w.recent_events("hit").any(func(e):return e.data.attacker==a.uid and e.uid==b.uid):hit=true
		if hit:break
	check(moved and began,"actual pursuit and same species hostile bout")
	check(paid and hit,"real paid attack and damage receipt")
	game._input(key)
	check(not w.rampage_ids.has(a.uid) and w.duel_of(a.uid)=="","G disables rampage and own bout")
	result()
