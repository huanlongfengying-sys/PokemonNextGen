extends "res://tools/qa_partner_handover_gpu_dec12.gd"
func select_row(g,kind:String,uid:String)->bool:
	for i in range(g.trainer_menu_rows.size()):
		var row:Dictionary=g.trainer_menu_rows[i]
		if row.kind!=kind or not str(row.value).is_valid_int():continue
		var r:Dictionary=g.fieldwork.rows[int(row.value)]
		if r.id!=uid or r.kind not in ["shiny","talented"]:continue
		var menu:PopupMenu=g.trainer_menu
		var index:int=menu.get_item_index(i)
		if index<0:return false
		var local:=Vector2(float(menu.size.x)*0.5,(float(index)+0.5)*float(menu.size.y)/float(menu.item_count))
		var hovered:=-1
		menu.index_pressed.connect(func(i):print("F_INDEX ",i),CONNECT_ONE_SHOT)
		var motion:=InputEventMouseMotion.new()
		motion.position=local;motion.global_position=local
		menu.push_input(motion,true)
		hovered=menu.get_focused_item()
		print("F_CLICK ",index," hover=",hovered," at=",local," menu=",menu.position," size=",menu.size)
		mouse(menu,local,MOUSE_BUTTON_LEFT)
		await process_frame
		if menu.visible:
			mouse(root,Vector2(menu.position)+local,MOUSE_BUTTON_LEFT);await process_frame
		return not menu.visible
	return false
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame
	var w=g.ecology
	if not w.trainers.has(T.PLAYER):T.register(w,T.PLAYER,10)
	var uid:="";var generated:=false
	key(root,KEY_F);await process_frame
	print("NATURAL_F ",JSON.stringify(g.fieldwork.rows))
	for r in g.fieldwork.rows:
		if r.kind in ["shiny","talented"] and w.animals.has(r.id):uid=r.id;break
	if uid=="":
		# Test driver routes toward a naturally generated candidate, but all
		# discovery/interaction uses the actual public viewport and F menu.
		var candidates:Array=w.animals.values().filter(func(a):return a.alive and a.custody=="wild" and (a.shiny or Partner.visible_clue(a)!=""))
		candidates.sort_custom(func(a,b):return w.distance(g.cell,w.pos(a.cell))<w.distance(g.cell,w.pos(b.cell)))
		if g.trainer_menu.visible:g.trainer_menu.hide();await process_frame
		var deadline:=Time.get_ticks_msec()+100000
		for candidate in candidates:
			var dest:Vector2i=w.pos(candidate.cell)
			if not g.player_nav_in_bounds(dest):
				print("OUT_OF_BOUNDS ",dest," ",g.current.id);continue
			while Time.get_ticks_msec()<deadline and w.distance(g.cell,dest)>4:
				var route:Array[Vector2i]=[]
				for d in w.DIRS:
					var r:Array[Vector2i]=g.player_nav_route(dest+d*3)
					if not r.is_empty() and (route.is_empty() or r.size()<route.size()):route=r
				if route.is_empty():
					print("ROUTE_EMPTY ",g.cell," -> ",dest," map=",g.current.id);break
				var next:=route[mini(3,route.size()-1)]
				var screen:=Vector2.ZERO;var found:=false
				var waypoints:Array=[next]
				for j in range(mini(6,route.size())-1,-1,-1):
					if route[j] not in waypoints:waypoints.append(route[j])
				for d in w.DIRS:waypoints.append(next+d)
				for wp in waypoints:
					if not g.player_nav_in_bounds(wp) or not w.walkable(wp) or w.resource_at(wp)!="":continue
					if g.player_nav_route(wp).is_empty():continue
					for offset in [Vector2(16,16),Vector2(8,24),Vector2(24,24),Vector2(8,8),Vector2(24,8)]:
						var local:Vector2=g.OrbitProjection.project_cell(w,wp,offset)
						var screen_point:Vector2=g.actor_layer.get_global_transform_with_canvas()*local
						if not root.get_visible_rect().has_point(screen_point) or g.orbit_pick(local)!=wp:continue
						if is_instance_valid(g.native_orbit_depth) and g.native_orbit_depth.active:
							var h:Dictionary=g.native_orbit_depth.pick(screen_point)
							if h.has("resource") or h.has("actor"):continue
						next=wp;screen=screen_point;found=true;break
					if found:break
				if not found:print("NO_CLICKABLE_WAYPOINT ",g.cell," ",waypoints);break
				var before:Vector2i=g.cell
				while g.simulation_owner.active():await process_frame
				mouse(root,screen,MOUSE_BUTTON_RIGHT);await process_frame
				if g.trainer_menu.visible:
					print("NAV_MENU_INTERCEPT ",next," rows=",g.trainer_menu_rows)
					g.trainer_menu.hide();await process_frame
				print("NAV_INPUT ",next," goal=",g.player_nav_goal," busy=",g.busy," map=",g.map_id," full=",g.player_nav_full_region())
				var stop:=Time.get_ticks_msec()+8000
				while Time.get_ticks_msec()<stop and g.player_nav_goal.x>=0:await process_frame
				print("NATURAL_WALK ",before," -> ",g.cell," goal=",next)
				if before==g.cell:
					var v:=Vector2(route[0]-g.cell)
					var k:=KEY_RIGHT if v.x>0 else KEY_LEFT if v.x<0 else KEY_DOWN if v.y>0 else KEY_UP
					var ev:=InputEventKey.new();ev.physical_keycode=k;ev.pressed=true;Input.parse_input_event(ev)
					await create_timer(1.0).timeout
					ev=InputEventKey.new();ev.physical_keycode=k;ev.pressed=false;Input.parse_input_event(ev)
					await create_timer(0.8).timeout
					print("NAV_KEY_FALLBACK ",before," -> ",g.cell," notice=",g.ecology_view.interaction_notice)
					if before==g.cell:break
			key(root,KEY_F);await process_frame
			for r in g.fieldwork.rows:
				if r.kind in ["shiny","talented"] and w.animals.has(r.id):uid=r.id;break
			if uid!="":break
			if g.trainer_menu.visible:g.trainer_menu.hide();await process_frame
		if uid=="":
			print("NATURAL_NO_F_RARE ",g.cell," candidates=",candidates.map(func(a):return [a.uid,a.cell,Partner.visible_clue(a)]))
			await shot("partner_natural_live_no_rare_dec13");g.queue_free();await process_frame;quit(1);return
	for i in range(3):
		if not g.trainer_menu.visible:key(root,KEY_F);await process_frame
		if not await select_row(g,"field",uid):break
		var until:=Time.get_ticks_msec()+10000
		while Time.get_ticks_msec()<until and g.player_nav_goal.x>=0:await process_frame
		if w.distance(g.cell,w.pos(w.animals[uid].cell))<=5:break
	print("NATURAL_APPROACH ",g.cell," rare=",w.animals[uid].cell," reason=",T.capture_reason(w,T.PLAYER,g.cell,w.animals[uid]))
	if g.trainer_menu.visible:g.trainer_menu.hide();await process_frame
	var a:Dictionary=w.animals[uid];var prior:=JSON.stringify([a.uid,a.iv,a.birth_aptitude,a.ability,a.shiny])
	print("DISCOVER_CANDIDATE ",uid," ",a.species_id," generated=",generated)
	g.ecology_view.sync_actors();await process_frame
	key(root,KEY_F);await process_frame
	ck(is_instance_valid(g.trainer_menu) and g.trainer_menu.visible,"actual F menu opens")
	if not g.trainer_menu.visible:quit(1);return
	await shot("partner_natural_live_f_dec13")
	ck(await select_row(g,"field",uid),"actual input selects rare observation")
	await process_frame
	print("OBSERVATION_NOTICE ",g.ecology_view.interaction_notice)
	ck(g.ecology_view.interaction_notice.contains("经验+"),"safe observation settles actual fieldwork credit")
	await shot("partner_natural_live_observe_dec13")
	# Pursuit remains available immediately without farming observations.
	var selected:=false
	for attempt in range(10):
		key(root,KEY_F);await process_frame
		if attempt==0:ck(g.fieldwork.rows.any(func(r):return r.id==uid and r.get("observed",false)),"credited rare remains trackable")
		selected=await select_row(g,"field_stray_ball",uid)
		if not selected:break
		var before_count:int=w.recent_events("trainer_ball_thrown").size()
		var until:=Time.get_ticks_msec()+7000
		while Time.get_ticks_msec()<until:
			await process_frame
			if g.trainer_ball_flight==null and g.player_intent.is_empty() and w.recent_events("trainer_ball_thrown").size()>before_count:break
		if a.custody=="trainer":break
		if w.recent_events("trainer_ball_thrown").size()==before_count:break
	ck(selected,"actual F menu capture selection")
	print("CAPTURE_RESULT ",JSON.stringify({"notice":g.ecology_view.interaction_notice,"intent":g.player_intent,"throw_receipts":w.recent_events("trainer_ball_thrown"),"state":a.custody}))
	ck(a.custody=="trainer" and a.trainer_id==T.PLAYER,"native capture succeeds")
	if a.custody=="trainer":
		ck(JSON.stringify([a.uid,a.iv,a.birth_aptitude,a.ability,a.shiny])==prior,"same individual and genes")
		g.player_party_refresh();await process_frame
		for slot in g.player_party_row.get_children():
			if slot is VBoxContainer and slot.get_child(0).get_meta("party_uid","")==uid:
				mouse(root,slot.get_child(0).get_global_rect().get_center(),MOUSE_BUTTON_RIGHT);await process_frame;break
		ck(g.ecology_view.formal_inspect_open and g.ecology_view.selected==uid,"captured partner opens native inspector")
		await shot("partner_natural_live_owned_dec13")
	print("DISCOVER_GPU ",JSON.stringify({"checks":count,"failures":fails,"generated":generated}))
	g.queue_free();await process_frame;quit(0 if fails.is_empty() else 1)
