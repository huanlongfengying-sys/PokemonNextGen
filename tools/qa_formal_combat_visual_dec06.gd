extends "res://tools/qa_formal_wild_end.gd"
func damage_nodes(view)->Array:
	return view.actor_layer.get_children().filter(func(n):return n is Label and n.has_meta("damage_amount"))
func capture_frame(name:String)->void:
	if DisplayServer.get_name()=="headless":return
	await process_frame;await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.motion-unification/player-polish-dec06"))
	root.get_texture().get_image().save_png("res://.motion-unification/player-polish-dec06/"+name+".png")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-7,game.cell.y+8):
		for x in range(game.cell.x-7,game.cell.x+8):
			var q:=Vector2i(x,y);var r:=q+Vector2i.RIGHT
			if w.distance(q,game.cell)<3 or not w.inside(q) or not w.inside(r):continue
			if [q,r,q+Vector2i.DOWN].all(func(c):return w.walkable(c) and w.SpatialMotion.player_clear(w,c,c) and w.region_id(c)==w.region_id(q)):p=q;break
		if p.x>=0:break
	check(p.x>=0,"legal camera terrain")
	if p.x<0:result();return
	check(game.load_map(w.region_id(p),p+Vector2i.DOWN*2,2),"formal scene visible")
	w=game.ecology
	var a:=actor(w,p,25,"THUNDERSHOCK");var b:=actor(w,p+Vector2i.RIGHT,25,"TACKLE")
	check(not a.is_empty() and not b.is_empty(),"real actors")
	if a.is_empty() or b.is_empty():result();return
	check(w.hit(a,b,1,false,{"hostile":true}) and w.Realtime.Group.start_hostile(w,[a.uid,b.uid]),"native hostile encounter")
	var sid:String=w.duel_of(a.uid)
	if sid=="":result();return
	var view=game.ecology_view
	view.hud_canvas.visible=false
	view.sync_actors(false);view.sync_realtime_actors();view.animate_actors(0.0)
	check(view.actors.has(a.uid) and view.actors.has(b.uid),"both actors rendered")
	if not view.actors.has(a.uid) or not view.actors.has(b.uid):result();return
	var node:Node2D=view.actors[b.uid]
	check(node.get_node("HealthTrack").visible and node.get_node("StaminaTrack").visible,"separate simultaneous HP and stamina bars")
	var expected:float=float(b.hp)/float(w.Vitals.maximum(b))
	var points:PackedVector2Array=node.get_node("HealthFill").points
	check(absf(points[0].distance_to(points[1])/24.0-expected)<0.002,"HP bar ratio from real native maximum")
	check(node.has_node("NativeHP") and node.get_node("NativeHP").texture!=null and absf(node.get_node("NativeHP").region_rect.size.x/96.0-expected)<0.002,"native HP atlas exact ratio")
	check(node.has_node("NativeSP") and node.get_node("NativeSP").texture!=null,"native recolored stamina texture")
	await create_timer(1.0).timeout
	var receipt:Dictionary={}
	for i in range(900):
		w.advance_realtime(w.Motor.DT)
		view.sync_realtime_actors();view.animate_actors(0.0)
		for e in w.events:
			if e.kind=="hit" and e.data.get("session")==sid and e.data.get("move")=="THUNDERSHOCK":receipt=e;break
		if not receipt.is_empty():break
	check(not receipt.is_empty(),"actual paid electric damage")
	if receipt.is_empty():result();return
	check(node.get_node("NativeHPTrail").visible and node.get_node("NativeHPTrail").region_rect.size.x>node.get_node("NativeHP").region_rect.size.x,"real damage creates visible delayed HP trail")
	var labels:=damage_nodes(view).filter(func(n):return n.get_meta("damage_element","")=="ELECTRIC" and n.get_meta("damage_amount",-1)==receipt.data.amount)
	check(labels.size()==1,"one colored number for real damage amount")
	if labels.is_empty():result();return
	var label:Label=labels[0];var initial_pos:=label.global_position;var initial_scale:=label.scale;var initial_alpha:=label.modulate.a
	check(label.text==str(receipt.data.amount) and label.get_theme_color("font_color")==Color("ffe45f"),"correct number and electric color")
	view.sync_damage_receipts()
	check(damage_nodes(view).filter(func(n):return n.get_meta("damage_element","")=="ELECTRIC" and n.get_meta("damage_amount",-1)==receipt.data.amount).size()==1,"same receipt cannot create duplicate number")
	await capture_frame("damage-start")
	await create_timer(0.48).timeout
	check(is_instance_valid(label) and label.global_position.y<initial_pos.y-5 and label.scale.x>initial_scale.x and label.modulate.a<initial_alpha,"float up, grow and fade in actual engine")
	await capture_frame("damage-mid")
	await create_timer(0.55).timeout
	check(not is_instance_valid(label),"finished label released")
	check(not node.get_node("NativeHPTrail").visible,"HP trail converges to real health and disappears")
	check(b.hp==receipt.data.hp_after,"visuals never write vitality")
	print("VISUAL_METRICS amount ",receipt.data.amount," HP ",receipt.data.hp_before," -> ",receipt.data.hp_after)
	game.queue_free();await process_frame;result()
