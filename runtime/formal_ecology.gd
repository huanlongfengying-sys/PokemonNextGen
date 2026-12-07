extends "res://runtime/overworld.gd"
## The shipped playable scope is the autonomous ecological world only.
## The legacy overworld remains a development reference, not a reachable map.
func _init()->void:
	ecology_time_multiplier=10.0
	# New official world; no fallback to the legacy small map.
	autosave_path=SAVE_PATH

func _ready()->void:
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
	var p:=ecology_spawn(ecology)
	if p.x<0 or not load_map(Ecology.region_id(p),p,2): push_error("Ecology entry unavailable"); return
	if autosave_suspended:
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
	return r

func load_map(id:int,target:Vector2i,facing:int=0,allow_door_arrival:bool=false)->bool:
	player_bag_close()
	if not is_ecology_map(id) and not is_cave_map(id): return false
	player_nav_cancel();player_custody_visuals.clear()
	if trainer_ball_flight!=null:
		trainer_ball_flight.cancel(); trainer_ball_flight=null
	var ok:=super.load_map(id,target,facing,allow_door_arrival)
	if ok:
		camera.position_smoothing_enabled=true;camera.position_smoothing_speed=12.0;camera.reset_smoothing();camera.zoom=Vector2.ONE*player_zoom
		world_ui.hide();player_custody_tick();refresh_player_hud(1.0)
	return ok

func enter_forest(id:int,target:Vector2i,facing:int)->bool:
	if not super.enter_forest(id,target,facing): return false
	if is_instance_valid(gate_marker): gate_marker.free(); gate_marker=null
	return true

func ecology_portal()->bool: return false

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
func player_feedback(message:String)->void:
	player_hud_timeout=4.0
	if is_instance_valid(ecology_view):
		ecology_view.interaction_notice=message;ecology_view.notice_until=ecology.minute+20
	else:region_notice(message)
func player_contact_at(at:Vector2i,a:Dictionary,limit:int)->bool:
	if not ecology.inside(at) or not ecology.visible_body(a) or ecology.region_id(at)!=ecology.region_id(ecology.pos(a.cell)) or ecology.distance(at,ecology.pos(a.cell))>limit:return false
	if not ecology.Defense.detectable(ecology,at,a):return false
	return ecology.Habitat.sight_clear(ecology,Vector3(at.x*32.0,at.y*32.0,16),ecology.Motor.point3(ecology,a)+Vector3(0,0,8))
func player_intent_ready(q:Dictionary,at:Vector2i)->bool:
	if q.kind.begins_with("resource_"):return ecology.resource_at(q.point)==q.uid and ecology.distance(at,q.point)<=1
	if not ecology.animals.has(q.uid):return false
	var a:Dictionary=ecology.animals[q.uid]
	if q.kind=="toggle" and Training.contained(a):return true
	var limit:int={"inspect":3,"greet":3,"join":5,"throw":5,"toggle":6,"start":7,"approach":1}.get(q.kind,3)
	if not player_contact_at(at,a,limit):return false
	if q.kind=="start":
		return ecology.animals.has(q.member) and ecology.Realtime.Command.hear(ecology,Training.PLAYER,at,ecology.animals[q.member])
	return true
func player_intent_route(q:Dictionary)->bool:
	var at:Vector2i=q.point if q.kind.begins_with("resource_") else ecology.pos(ecology.animals[q.uid].cell)
	var radius:int={"inspect":3,"greet":3,"join":5,"throw":5,"toggle":6,"start":7,"approach":1,"resource_inspect":1,"resource_approach":1}.get(q.kind,3)
	var choices:Array[Vector2i]=[]
	var record:=get_map_data(map_id)
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var p:=at+Vector2i(x,y)
			if p==at or absi(x)+absi(y)>radius or not in_bounds(p,current) or not standable(record,p):continue
			if p!=cell and (occupied(record,p) or not ecology.SpatialMotion.player_clear(ecology,p,p)):continue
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
	if not available or Time.get_ticks_msec()>int(q.deadline):
		player_nav_cancel();player_feedback("目标已离开或等待超时");return
	if busy or dialog_open or autosave_suspended or ecology.biology_pending():return
	if player_intent_ready(q,cell):
		player_nav_cancel()
		if q.kind in ["approach","resource_approach"]:return
		if q.kind=="resource_inspect":
			ecology_view.formal_inspect_open=true;ecology_view.inspect_at(q.point);return
		if q.kind=="inspect":
			ecology_view.selected=q.uid;ecology_view.formal_inspect_open=true;ecology_view.update_hud();return
		if q.kind=="start":
			trainer_battle_notice("start","",trainer_battle_action("start","",q.uid,"always",q.member));return
		var result:=trainer_action(q.kind,q.uid,q.value if q.value!="" else player_ball_choice)
		if result.get("ok",false) and q.kind=="greet":player_gesture(q.uid,"greet")
		trainer_notice(q.kind,result);return
	player_intent_clock-=delta
	if player_intent_clock>0.0:return
	player_intent_clock=0.35
	if player_nav_goal.x>=0 and player_intent_ready(q,player_nav_goal) and not player_nav_path.is_empty():return
	if not player_intent_route(q):
		player_nav_cancel();player_feedback("没有可安全接近目标的路线");return
	player_feedback("正在接近目标…")
func player_party_select(uid:String)->void:
	var ids:=Training.team(ecology,Training.PLAYER)
	if uid not in ids:return
	trainer_cursor=ids.find(uid)
	if is_instance_valid(ecology_view):
		ecology_view.selected=uid;ecology_view.update_hud()
	trainer_panel_key="";trainer_panel_clock=0.0;player_party_key=""
func player_party_toggle(uid:String)->void:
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
		parts.append([uid,a.species_id,Training.contained(a),a.get("level",1)])
	var stamp:=str([parts,selected,player_ball_choice,count])
	if stamp!=player_party_key:
		player_party_key=stamp
		for child in player_party_row.get_children():player_party_row.remove_child(child);child.queue_free()
		for i in range(Training.Party.PARTY_LIMIT):
			var slot:=VBoxContainer.new();slot.add_theme_constant_override("separation",0);player_party_row.add_child(slot)
			var pick:=Button.new();pick.custom_minimum_size=Vector2(42,36);pick.focus_mode=Control.FOCUS_NONE;pick.expand_icon=true
			slot.add_child(pick)
			for state in ["normal","hover","pressed","disabled","focus"]:
				var skin:StyleBoxTexture=PlayerUI.skin(false,Color("d2f5ff") if state=="hover" else Color("a7d6ef") if state=="pressed" else Color.WHITE)
				for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:skin.set_content_margin(side,4)
				pick.add_theme_stylebox_override(state,skin)
			if i>=ids.size():
				pick.icon=PlayerUI.texture("ball_icon");pick.modulate.a=0.40;pick.disabled=true
				var empty:=Label.new();empty.text="—";empty.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;empty.modulate.a=0.45;slot.add_child(empty);continue
			var uid:String=ids[i];var a:Dictionary=ecology.animals[uid]
			pick.set_meta("party_uid",uid)
			pick.icon=PlayerUI.party_icon(a.species_id)
			if pick.icon==null:pick.icon=PlayerUI.texture("ball_icon")
			pick.tooltip_text="%s Lv.%d | HP %d/%d"%[ecology.Profiles.name_of(a.species_id),a.level,a.hp,ecology.Vitals.maximum(a)]
			pick.modulate=Color("b9e6ff") if uid==selected else Color.WHITE
			pick.pressed.connect(func():player_party_select(uid))
			var toggle:=Button.new();toggle.text="放出" if Training.contained(a) else "收回";toggle.focus_mode=Control.FOCUS_NONE;toggle.custom_minimum_size=Vector2(42,23)
			toggle.add_theme_font_size_override("font_size",12);slot.add_child(toggle)
			toggle.pressed.connect(func():player_party_toggle(uid))
		var ball:=Button.new();ball.icon=PlayerUI.item_icon(player_ball_choice);ball.text="×%d\nQ"%count;ball.focus_mode=Control.FOCUS_NONE;ball.tooltip_text=player_ball_choice
		ball.pressed.connect(func():player_ball_picker());player_party_row.add_child(ball)
		player_party_panel.reset_size()
	for slot in player_party_row.get_children():
		if slot is VBoxContainer and slot.get_child_count()>0:
			var pick:Button=slot.get_child(0)
			var uid:String=pick.get_meta("party_uid","")
			if ecology.animals.has(uid):
				var a:Dictionary=ecology.animals[uid]
				pick.tooltip_text="%s Lv.%d | HP %d/%d"%[ecology.Profiles.name_of(a.species_id),a.level,a.hp,ecology.Vitals.maximum(a)]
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

func make_player_hud()->void:
	player_ui_theme=PlayerUI.theme()
	player_hud=CanvasLayer.new();player_hud.name="PlayerHUD";player_hud.layer=19;add_child(player_hud)
	player_hud_panel=PanelContainer.new();player_hud_panel.theme=player_ui_theme;player_hud_panel.position=Vector2(10,10);player_hud_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	player_hud.add_child(player_hud_panel)
	player_hud_clock=Label.new();player_hud_clock.mouse_filter=Control.MOUSE_FILTER_IGNORE;player_hud_clock.add_theme_font_size_override("font_size",16);player_hud_clock.add_theme_color_override("font_color",Color("26374b"));player_hud_panel.custom_minimum_size.y=36;player_hud_panel.add_child(player_hud_clock)
	player_hud_notice_panel=PanelContainer.new();player_hud_notice_panel.theme=player_ui_theme;player_hud_notice_panel.position=Vector2(10,54);player_hud_notice_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	player_hud.add_child(player_hud_notice_panel)
	player_hud_notice=Label.new();player_hud_notice.mouse_filter=Control.MOUSE_FILTER_IGNORE;player_hud_notice.add_theme_font_size_override("font_size",15);player_hud_notice.add_theme_color_override("font_color",Color("26374b"));player_hud_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	player_hud_notice.custom_minimum_size.x=248;player_hud_notice_panel.add_child(player_hud_notice);player_hud_notice_panel.hide()
	player_party_panel=PanelContainer.new();player_party_panel.theme=player_ui_theme;player_hud.add_child(player_party_panel)
	var party_skin:=PlayerUI.skin()
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:party_skin.set_content_margin(side,6)
	player_party_panel.add_theme_stylebox_override("panel",party_skin)
	player_party_row=HBoxContainer.new();player_party_row.add_theme_constant_override("separation",4);player_party_panel.add_child(player_party_row)
	player_speed_button=OptionButton.new();player_speed_button.theme=player_ui_theme;player_speed_button.focus_mode=Control.FOCUS_NONE;player_speed_button.position=Vector2(10,54);player_hud.add_child(player_speed_button)
	for n in [1,3,5,10]:player_speed_button.add_item("×%d"%n,n)
	player_speed_button.item_selected.connect(func(i:int):set_ecology_speed(float(player_speed_button.get_item_id(i))))
	player_hud_notice_panel.position=Vector2(10,94)
	player_tools=PanelContainer.new();player_tools.theme=player_ui_theme;player_hud.add_child(player_tools)
	var tools_row:=HBoxContainer.new();player_tools.add_child(tools_row)
	player_research_button=Button.new();player_research_button.text="研发";player_research_button.icon=PlayerUI.item_icon("BLANKTM");player_research_button.focus_mode=Control.FOCUS_NONE;tools_row.add_child(player_research_button);player_research_button.pressed.connect(func():player_research_open())
	var bag_button:=Button.new();bag_button.text="背包";bag_button.icon=PlayerUI.texture("ball_icon");bag_button.focus_mode=Control.FOCUS_NONE;tools_row.add_child(bag_button);bag_button.pressed.connect(player_bag_toggle)
	player_energy_button=Button.new();player_energy_button.text="能量";player_energy_button.icon=PlayerUI.texture("star");player_energy_button.focus_mode=Control.FOCUS_NONE;tools_row.add_child(player_energy_button);player_energy_button.pressed.connect(func():player_energy_open())
	for b in [player_research_button,bag_button,player_energy_button]:b.custom_minimum_size=Vector2(84,36);b.add_theme_constant_override("icon_max_width",24)
func player_energy_open()->void:
	if ecology==null or not is_instance_valid(ecology_view):return
	var uid:String=ecology_view.selected if ecology.animals.has(ecology_view.selected) else trainer_battle_member()
	if not ecology.animals.has(uid):player_feedback("请先选择宝可梦");return
	if not is_instance_valid(player_energy_view):player_energy_view=EnergyView.new();add_child(player_energy_view)
	player_energy_view.open_for(ecology,ecology.animals[uid])
func player_research_open(uid:String="")->void:
	if not trainer_input_ready() or not is_instance_valid(ecology_view) or busy or ecology.biology_pending():
		player_feedback("当前正在结算，请稍后研发");return
	if uid=="":uid=ecology_view.selected if ecology.animals.has(ecology_view.selected) else trainer_battle_member()
	if not ecology.animals.has(uid):player_feedback("请先点击附近宝可梦");return
	var a:Dictionary=ecology.animals[uid]
	if ecology.duel_of(uid)!="":player_feedback("战斗结束后才能研发");return
	if ecology.distance(cell,ecology.pos(a.cell))>4 or not ecology.visible_body(a):
		player_feedback("请靠近并放出宝可梦");return
	ecology_view.selected=uid;player_nav_cancel();ecology_view.request_research_editor(cell)
	var ed=ecology_view.skill_editor
	if not is_instance_valid(ed) or not ed.visible:player_feedback("该宝可梦现在无法研发");return
	if not ed.equip_requested.is_connected(player_research_equip):ed.equip_requested.connect(player_research_equip)
func player_research_equip()->void:
	if not trainer_input_ready() or busy or ecology.biology_pending() or not is_instance_valid(ecology_view):return
	var ed=ecology_view.skill_editor
	if not is_instance_valid(ed) or ed.world!=ecology:return
	var a:Dictionary=ed.actor
	if not ecology.animals.has(a.get("uid","")) or not is_same(ecology.animals[a.uid],a) or ecology.distance(cell,ecology.pos(a.cell))>4 or not ecology.visible_body(a):return
	if ecology.Realtime.Program.equip(ecology,a,true):
		player_feedback("已装备研究招式");trainer_panel_key="";_commit_autosave()
func refresh_player_hud(delta:float)->void:
	if not is_instance_valid(player_hud) or ecology==null:return
	player_hud_elapsed+=delta;player_hud_timeout=maxf(0.0,player_hud_timeout-delta)
	if player_hud_elapsed<0.12:return
	player_hud_elapsed=0.0
	player_hud.visible=player_hud_enabled
	player_hud_clock.text="第%d日 %02d:%02d   实际 ×%.1f"%[ecology.minute/1440+1,ecology.minute%1440/60,ecology.minute%60,live_actual_speed]
	var waiting:int=trainer_input_queue.size()+(0 if player_intent.is_empty() else 1)
	if waiting>0:player_hud_clock.text+="  · 待办 %d"%waiting
	player_speed_button.tooltip_text="目标 ×%d / 实际 ×%.2f / 待模拟 %.2f 秒"%[int(ecology_time_multiplier),live_actual_speed,maxf(0.0,ecology.rt_fraction)]
	if ecology.work_limits_enabled():
		var n:Vector2i=ecology.work_motion_counts()
		player_speed_button.tooltip_text+="\n移动 %d/%d · 空间 %d/%d · 战斗 %d/%d · 复杂载体 %d/%d\n危急移动优先，已开始的动作继续结算。"%[n.x,ecology.WORK_MOTION_LIMIT,n.y,ecology.WORK_SPACE_LIMIT,ecology.work_combat_count(),ecology.WORK_COMBAT_LIMIT,ecology.work_carrier_count(),ecology.WORK_CARRIER_LIMIT]

	player_speed_button.select(player_speed_button.get_item_index(int(ecology_time_multiplier)))
	player_tools.position=Vector2(maxf(8,get_viewport().get_visible_rect().size.x-player_tools.size.x-10),10)
	player_research_button.disabled=not is_instance_valid(ecology_view)
	player_energy_button.disabled=not is_instance_valid(ecology_view)
	player_party_panel.visible=is_ecology_map(map_id)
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
func player_nav_cancel()->void:
	player_intent.clear();player_nav_path.clear();player_nav_goal=Vector2i(-1,-1);player_nav_failures=0;player_nav_retry=0.0
func player_nav_mask()->Dictionary:
	var blocked:Dictionary={}
	if not is_ecology_map(map_id):return blocked
	for a in ecology.animals.values():
		if not ecology.visible_body(a) or a.attached!="" or ecology.Motor.point3(ecology,a).z>24:continue
		var c:Vector2i=ecology.pos(a.cell)
		if c!=cell:blocked[ecology.key(c)]=true
	return blocked
func player_nav_route(goal:Vector2i)->Array[Vector2i]:
	if goal==cell:return []
	if is_ecology_map(map_id):
		var blocked:=player_nav_mask()
		var route:Array[Vector2i]=ecology.route(cell,goal,false,blocked)
		if route.any(func(p):return not in_bounds(p,current)):return []
		return route
	if is_cave_map(map_id):
		var grid:=AStarGrid2D.new();grid.region=Rect2i(0,0,int(current.width),int(current.height));grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER;grid.update()
		var cave:Dictionary=ecology.caves[Caves.MOUNTAIN_ID]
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
	if not in_bounds(request,current):return Vector2i(-1,-1)
	var record:=get_map_data(map_id)
	for radius in range(3):
		var candidates:Array[Vector2i]=[]
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:continue
				var p:=request+Vector2i(x,y)
				if not in_bounds(p,current) or not standable(record,p):continue
				if p!=cell and (occupied(record,p) or is_ecology_map(map_id) and not ecology.SpatialMotion.player_clear(ecology,p,p)):continue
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
	var local:=actor_layer.get_global_transform_with_canvas().affine_inverse()*screen
	var request:=Vector2i(floori(local.x/TILE),floori(local.y/TILE))
	player_nav_cancel()
	player_nav_goal=player_nav_choose(request)
	player_nav_world=ecology.get_instance_id();player_nav_map=map_id
	if is_instance_valid(player_click_fx):player_click_fx.queue_free()
	player_click_fx=PlayerUI.pulse(actor_layer,Vector2(request)*TILE+Vector2(TILE*0.5,TILE*0.7),player_nav_goal.x>=0)
	if player_nav_goal.x<0:region_notice("目标不可达，请选择附近可行走位置")
	return true
func player_nav_step(delta:float)->void:
	if player_nav_goal.x<0:return
	if ecology==null or ecology.get_instance_id()!=player_nav_world or map_id!=player_nav_map:
		player_nav_cancel();return
	if not input_enabled or busy or dialog_open or autosave_suspended or not region_pending.is_empty():return
	if cell==player_nav_goal:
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
func _physics_process(delta:float)->void:
	if player_bag_open():return
	# Right-click is the default. Manual movement is retained as an optional
	# override and cancels the current destination, rather than fighting it.
	if Input.is_action_pressed("ui_down") or Input.is_action_pressed("ui_left") or Input.is_action_pressed("ui_right") or Input.is_action_pressed("ui_up") or [KEY_W,KEY_A,KEY_S,KEY_D].any(func(k):return Input.is_physical_key_pressed(k)):
		player_nav_cancel();super._physics_process(delta)
	else:
		player_intent_tick(delta);player_nav_step(delta)
func player_interact()->void:
	player_nav_cancel()
	if busy:return
	if dialog_open:interact();return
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
		var at:=Vector2(point.x+16.0,point.y+18.0-point.z)
		var body_snapshot:Dictionary={}
		var node:Node2D=ecology_view.actors.get(uid)
		if is_instance_valid(node) and not contained:
			var s:Sprite2D=node.get_node("Sprite")
			if s.texture!=null:
				at=actor_layer.to_local(node.to_global(ecology_view.animator.body.anchor(s,a,"hit")))
				body_snapshot={"texture":s.texture,"hframes":s.hframes,"vframes":s.vframes,"frame":s.frame,"offset":s.offset,"position":actor_layer.to_local(s.global_position),"scale":s.scale,"rotation":s.rotation}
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
const TRAINER_FEEDBACK_EVENTS=["trainer_order_executed","trainer_order_expired","trainer_order_refused","trainer_order_cancelled","trainer_recall_failed"]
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
	var action:String=latest.data.get("kind","")
	var names={"evade":"闪避","stop":"停止攻击","guard":"防御","jump":"跃起","retreat":"撤离","counter":"反击"}
	var title:String=trainer_move_name(latest.data.get("move","")) if action=="move" else names.get(action,"收回" if latest.kind=="trainer_recall_failed" else "指令")
	var outcome:String="已开始执行" if latest.kind=="trainer_order_executed" else "等待超时：没有合法执行机会" if latest.kind=="trainer_order_expired" else "已取消：原战斗结束或伙伴退出" if latest.kind=="trainer_order_cancelled" else "未能执行：状态或距离不符"
	player_feedback(ecology.Profiles.name_of(ecology.animals[latest.uid].species_id)+" · "+title+" · "+outcome)
# Scene-local intent buffer, never a second inventory or combat owner.
func trainer_buffer(channel:String,kind:String,uid:String,value:String="",target:String="",condition:Variant="always")->Dictionary:
	var row:Dictionary={"channel":channel,"kind":kind,"uid":uid,"value":value,"target":target,"condition":condition,"world":ecology.get_instance_id(),"map":map_id,"expires":Time.get_ticks_msec()+20000,"session":ecology.duel_of(uid) if channel=="battle" and kind!="start" and ecology.animals.has(uid) else ""}
	# Repeated keypresses cannot double-toggle or consume two balls while waiting.
	for i in range(trainer_input_queue.size()):
		var prior:Dictionary=trainer_input_queue[i]
		if prior.uid==uid and prior.channel==channel and (prior.kind==kind or channel=="battle" and prior.kind!="start" and kind!="start"):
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
		else:trainer_notice(q.kind,r)
		return
	if busy or dialog_open or autosave_suspended or ecology.biology_pending() or not region_pending.is_empty():return
	trainer_input_queue.remove_at(index)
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
		trainer_cursor=(trainer_cursor+1)%ids.size();ecology_view.selected=""
		return {"ok":true,"uid":ids[trainer_cursor]}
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
			if trainer_ball_flight.start(w,token,ecology_view.actor_layer):
				player_gesture(uid,"throw");result={"ok":true,"pending":true}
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

func trainer_move_name(move:String)->String:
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
	for uid in view.actors:
		if not ecology.animals.has(uid): continue
		var a:Dictionary=ecology.animals[uid]
		var node:Node2D=view.actors[uid]
		if not is_instance_valid(node) or not node.is_visible_in_tree() or not a.alive or a.hp<=0 or Training.contained(a): continue
		var height:float=float(node.get_meta("physical_height",0.0))
		var transform:=node.get_global_transform_with_canvas()
		var center:=transform*Vector2(0,-height-8)
		var radius:=maxf(16.0,ecology.Realtime.BodySkill.Body.collision_volume(a).length()*0.65)*maxf(transform.x.length(),transform.y.length())
		var distance:=screen.distance_to(center)
		if distance<=radius and distance<best: nearest=uid; best=distance
	if nearest!="" and select_actor:
		var ids:=Training.team(ecology,Training.PLAYER)
		if nearest in ids: trainer_cursor=ids.find(nearest)
		if is_instance_valid(cave_view):
			trainer_cave_context=cave_view.cave_id; trainer_cave_selected=nearest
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

var trainer_menu:PopupMenu
var trainer_menu_rows:Array=[]
var trainer_menu_member:=""
var trainer_menu_target:=""
func trainer_menu_item(label:String,kind:String,value:String="")->void:
	var i:=trainer_menu_rows.size()
	trainer_menu_rows.append({"kind":kind,"value":value})
	trainer_menu.add_item(label,i)
func player_resource_menu(screen:Vector2)->bool:
	if not trainer_input_ready() or not is_ecology_map(map_id):return false
	var local:=actor_layer.get_global_transform_with_canvas().affine_inverse()*screen
	var p:=Vector2i(floori(local.x/TILE),floori(local.y/TILE))
	var id:String=ecology.resource_at(p)
	if id=="" or not ecology.resources.has(id):return false
	if not is_instance_valid(trainer_menu):
		trainer_menu=PopupMenu.new();trainer_menu.theme=player_ui_theme;add_child(trainer_menu);trainer_menu.id_pressed.connect(trainer_context_selected)
	trainer_menu.clear();trainer_menu_rows.clear();trainer_menu_target=id;player_resource_cell=p
	trainer_menu_item("接近资源","resource","resource_approach");trainer_menu_item("观察资源","resource","resource_inspect")
	trainer_menu.reset_size();trainer_menu.popup(Rect2i(Vector2i(screen)+get_window().position if not get_window().gui_embed_subwindows else Vector2i(screen),Vector2i.ZERO));return true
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
		trainer_menu_item("研发招式","research")
		trainer_menu_item("关闭狂暴（G）" if ecology.rampage_ids.has(picked) else "开启狂暴（G）","rampage")
		if Training.owned(a,Training.PLAYER):
			trainer_menu_item("收回伙伴","world","toggle");trainer_menu_item("切换跟随方式","world","mode")
		elif a.get("custody","")=="wild" and a.hp>0:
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
				for move in player_skill_ids(member):
					var recipe:Dictionary=ecology.Realtime.Command.recipe_for(ecology,member,move)
					if not ecology.Realtime.Program.knows(ecology,member,recipe) or not ecology.Realtime.Program.venue_permits(session,str(recipe.get("base",""))):continue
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
	trainer_menu.reset_size()
	trainer_menu.popup(Rect2i(Vector2i(screen)+get_window().position if not get_window().gui_embed_subwindows else Vector2i(screen),Vector2i.ZERO))
	return true
func trainer_context_selected(index:int)->void:
	if not trainer_input_ready() or index<0 or index>=trainer_menu_rows.size(): return
	var item:Dictionary=trainer_menu_rows[index]
	if item.kind=="resource":
		player_nav_cancel()
		player_intent={"kind":item.value,"uid":trainer_menu_target,"point":player_resource_cell,"map":map_id,"world":ecology.get_instance_id(),"deadline":Time.get_ticks_msec()+25000}
		player_intent_clock=0.0;player_intent_tick(0.0);return
	if item.kind=="research":player_research_open(trainer_menu_target);return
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
	trainer_battle_notice(item.kind,item.value,trainer_battle_action(item.kind,item.value,trainer_menu_target if item.kind in ["start","move"] else "",trainer_condition if item.kind=="move" else "always",trainer_menu_member))
	trainer_panel_key=""; trainer_panel_clock=0.0
func _unhandled_input(event:InputEvent)->void:
	if player_bag_open():return
	if not event is InputEventMouseButton or not event.pressed:return
	if event.button_index==MOUSE_BUTTON_LEFT and trainer_input_ready():
		var uid:=trainer_pick(event.position)
		if uid!="":
			if event.double_click and is_ecology_map(map_id):player_order("inspect",uid)
			get_viewport().set_input_as_handled()
	elif event.button_index==MOUSE_BUTTON_RIGHT:
		if event.shift_pressed:
			if trainer_context(event.position):get_viewport().set_input_as_handled()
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
	if not player_hud_enabled or member=="" or (not is_instance_valid(cave_view) and (not is_instance_valid(ecology_view) or not ecology_view.hud_canvas.visible)):
		if is_instance_valid(trainer_panel): trainer_panel.hide()
		return
	var a:Dictionary=ecology.animals[member]
	var sid:String=ecology.duel_of(member)
	var motor:Dictionary={}
	if sid!="" and ecology.duels[sid].phase=="realtime": motor=ecology.duels[sid].rt.motors[member]
	var active:=not motor.is_empty()
	if not active:
		if is_instance_valid(trainer_panel):trainer_panel.hide()
		return
	var moves:Array=player_skill_ids(a)
	if not is_instance_valid(trainer_panel):
		trainer_panel_layer=CanvasLayer.new()
		trainer_panel_layer.layer=20
		add_child(trainer_panel_layer)
		trainer_panel=PanelContainer.new()
		trainer_panel.theme=player_ui_theme
		var frame:=PlayerUI.skin()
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
	var key:=member+"|"+sid+"|"+str(active)+"|"+str(Training.contained(a))+"|"+str(moves)+"|"+selected+"|"+str(motor.get("trainer_tactic","auto"))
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
		if not remote:profile_frame_stage("wild_transition",phase_start);return
	if not region_pending.is_empty():
		pump_region_travel();profile_frame_stage("region_travel",phase_start);return
	pump_trainer_input()
	super._process(delta)
	pump_trainer_input()
	tick_trainer_ball(delta)
	player_custody_tick();refresh_player_hud(delta)
	phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
	if ecology_clock_enabled and not autosave_suspended:
		pump_region_migration(delta)
		profile_frame_stage("migration",phase_start)
		phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
		if region_offscreen_enabled and region_wild_pending.is_empty():pump_region_background(delta)
		profile_frame_stage("remote",phase_start)
	phase_start=Time.get_ticks_usec() if frame_profile_enabled else 0
	trainer_panel_clock-=delta
	if trainer_panel_clock<=0.0:
		trainer_panel_clock=0.15
		trainer_receipt_feedback();trainer_panel_update()
	profile_frame_stage("trainer_panel",phase_start)

func trainer_battle_member()->String:
	if ecology==null: return ""
	var ids:=Training.team(ecology,Training.PLAYER)
	if ids.is_empty(): return ""
	if is_instance_valid(ecology_view) and ecology_view.selected in ids: return ecology_view.selected
	return ids[clampi(trainer_cursor,0,ids.size()-1)]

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
	var shown:String=names.get(kind,kind)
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
	if is_instance_valid(trainer_menu):trainer_menu.hide()
	if is_instance_valid(player_ball_menu):player_ball_menu.hide()
	if not is_instance_valid(player_bag_view):
		player_bag_layer=CanvasLayer.new();player_bag_layer.layer=90;add_child(player_bag_layer)
		player_bag_view=BagView.new();player_bag_layer.add_child(player_bag_view)
		player_bag_view.closed.connect(player_bag_close)
		player_bag_view.ball_selected.connect(func(id:String):
			player_ball_choice=id;player_party_key="";player_bag_close()
			player_feedback("已选择："+ecology.individual.catalog.display_name("items",id))
		)
	player_bag_view.open_with(ecology)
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
	if input_enabled and event is InputEventKey and event.pressed and not event.echo:
		if player_bag_open():
			if event.keycode in [KEY_TAB,KEY_ESCAPE]:player_bag_close();get_viewport().set_input_as_handled()
			elif event.keycode in [KEY_LEFT,KEY_RIGHT]:player_bag_view.set_pocket(player_bag_view.pocket+(-1 if event.keycode==KEY_LEFT else 1));get_viewport().set_input_as_handled()
			elif event.keycode not in [KEY_UP,KEY_DOWN,KEY_ENTER]:get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_TAB and not event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
			player_bag_toggle();get_viewport().set_input_as_handled();return
	if input_enabled and event is InputEventKey and event.keycode==KEY_G and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed and not dialog_open and region_pending.is_empty() and not (is_instance_valid(region_panel) and region_panel.visible) and not (is_instance_valid(trainer_menu) and trainer_menu.visible):
		player_rampage_toggle();get_viewport().set_input_as_handled();return
	if event is InputEventKey and event.keycode in [KEY_TAB,KEY_SPACE] and trainer_battle_key(event):
		get_viewport().set_input_as_handled()
func _unhandled_key_input(event:InputEvent)->void:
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
		var action:String={KEY_C:"throw",KEY_J:"greet",KEY_K:"join",KEY_V:"toggle",KEY_M:"mode"}.get(event.keycode,"")
		if action!="" and not event.ctrl_pressed and not event.alt_pressed:
			var uid:String=ecology_view.selected if is_instance_valid(ecology_view) else ""
			if action in ["throw","greet","join"] and uid!="":player_order(action,uid,"",player_ball_choice)
			else:trainer_notice(action,trainer_action(action,uid,player_ball_choice))
			get_viewport().set_input_as_handled()
			return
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
	var value:=super.snapshot()
	if value.get("ecology",{}) is Dictionary and value.get("ecology",{}).get("test_profile","")=="kanto_large_v3":
		var visits:=region_visited.keys();visits.sort()
		value.regional_world={"version":3,"seed":RegionAtlas.SEED,"active":region_active,"dormant":region_dormant.duplicate(),"epoch":region_epoch,"visited":visits}
	return value
func apply_snapshot(value:Variant)->bool:
	if not value is Dictionary:return false
	if not value.has("regional_world") and value.get("ecology") is Dictionary and value.ecology.get("test_profile","")=="kanto_large_v3":
		# Old anchor-only v3 journals did not store a regional envelope.
		# Restore with the actual anchor namespace BEFORE native validation,
		# otherwise a perfectly legal in-progress migration is rejected.
		var migrated:Dictionary=value.duplicate(true)
		if not migrated.ecology.get("animals") is Dictionary or not migrated.ecology.get("totals") is Dictionary:return false
		for a in migrated.ecology.animals.values():
			if not a is Dictionary:return false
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
			region_active=old_id;return false
		region_dormant.clear();region_worker.cancel();region_work.clear();region_wild_pending.clear();region_remote_departures.clear();region_departure_source.clear();region_identity_cache.clear();region_identity_source.clear();region_clock_cache.clear();region_visited={RegionAtlas.ANCHOR:true};region_epoch=RegionSession.clock(ecology)
		region_migration_priority="";region_priority_last=false
		ecology.set_meta("region_id",RegionAtlas.ANCHOR);ecology.set_meta("regional_migration_enabled",true)
		return true
	if value.get("schema")!=2 or not value.get("ecology") is Dictionary or not value.get("cell") is Array or value.cell.size()!=2:return false
	for n in [value.get("map"),value.get("direction"),value.cell[0],value.cell[1]]:
		if not (n is int or n is float) or float(n)!=floor(float(n)):return false
	if not STEPS.has(int(value.direction)) or not EcologyRelease.can_open(value,ecology_spatial_enabled,ecology_size_enabled,ecology_realtime_enabled,ecology_continuous_ground_enabled,ecology_continuous_space_enabled):return false
	if not value.ecology.get("totals",{}).get("population_density_full",false) and int(value.ecology.get("totals",{}).get("population_pair_version",0))<Ecology.PopulationLimit.PAIR_VERSION:
		var migration:=RegionSession.pair_population(value)
		if not migration.ok:print("PAIR_MIGRATION_REFUSED ",migration);return false
		value=migration.state
	var meta:Variant=value.regional_world
	var validated:Dictionary={}
	if not RegionSession.validate_envelope(meta,value.ecology,validated):return false
	var replacement:Ecology=validated.get("model")
	if replacement==null:return false
	var previous=ecology;var old_id:=region_active
	ecology=replacement;region_active=meta.active
	if not load_map(int(value.map),vec(value.cell),int(value.direction),true):
		ecology=previous;region_active=old_id;return false
	region_dormant=meta.dormant.duplicate();region_worker.cancel();region_work.clear();region_wild_pending.clear();region_remote_departures.clear();region_departure_source.clear();region_identity_cache.clear();region_identity_source.clear();region_clock_cache.clear();region_visited={}
	region_migration_priority="";region_priority_last=false
	for id in validated.indexes:publish_remote_transfer_row(id,validated.indexes[id])
	for id in meta.get("visited",meta.dormant.keys()+[meta.active]):region_visited[id]=true
	region_epoch=int(meta.get("epoch",0));dialog_open=false
	return true
func request_step(d:int,animate:bool=true)->bool:
	if not busy and player_pose_tween!=null and player_pose_tween.is_valid():
		player_pose_tween.kill();sprite.position=player_pose_base;sprite.rotation=0.0
	if not region_pending.is_empty() or (is_instance_valid(region_panel) and region_panel.visible):return false
	if not busy and not dialog_open and ecology!=null and is_ecology_map(map_id) and STEPS.has(d) and not ecology.inside(cell+STEPS[d]):
		return begin_region_travel(d)
	return super.request_step(d,animate)
func region_notice(message:String)->void:
	if is_instance_valid(ecology_view):
		ecology_view.interaction_notice=message;ecology_view.notice_until=ecology.minute+10;ecology_view.update_hud()
	else:message_label.text=message
func begin_region_travel(d:int)->bool:
	if busy or dialog_open or autosave_suspended or ecology==null or not is_ecology_map(map_id) or not STEPS.has(d) or ecology.biology_pending():return false
	var delta:Vector2i=STEPS[d]
	if ecology.inside(cell+delta) or not ecology.walkable(cell):return false
	var target:=RegionAtlas.neighbor(region_active,delta)
	if target=="":region_notice("已到坐标安全范围边缘");return false
	if region_wild_pending.get("async",false):
		region_worker.cancel();region_wild_pending.clear()
	var along:=float(cell.y)/maxf(1.0,ecology.map_height-1) if delta.x!=0 else float(cell.x)/maxf(1.0,ecology.map_width-1)
	var goal:=RegionSession.clock(ecology)
	if region_travel_worker_enabled and region_async_enabled and region_worker.available():
		region_worker.cancel();region_work.clear()
		region_pending={"phase":"worker_wait","target":target,"d":d,"goal":goal,"along":along,"from":region_active,"prior":str(region_dormant.get(target,""))}
		busy=true;region_notice("正在读取或生成相邻地区，Esc可取消")
		return true
	var next:Ecology
	region_worker.cancel();region_work.clear() # uncommitted work can be replayed from persisted checkpoint
	if region_dormant.has(target):
		next=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),region_known_ids())
	else:
		next=RegionSession.create_at_epoch(target,RegionSession.clock(ecology))
	if next==null:region_notice("地区生成或恢复校验失败，原地区未变");return false
	var entry:=RegionAtlas.boundary_entry(next,delta,along)
	if entry.x<0:region_notice("对岸没有安全入口，请沿边界寻找其他通道");return false
	if RegionSession.clock(next)>goal:region_notice("地区时钟不一致，拒绝切换");return false
	region_pending={"model":next,"target":target,"d":d,"entry":entry,"goal":goal,"along":along}
	busy=true
	if RegionSession.clock(next)==goal and not next.biology_pending():return finish_region_travel()
	region_notice("正在补算该地区离开后的真实生态时间，Esc可取消")
	return true
func pump_region_travel()->void:
	if region_pending.get("phase","")=="worker_wait":
		if region_worker.active():
			var discarded:=region_worker.poll()
			if discarded.is_empty():return
		var job:Dictionary={"kind":"travel_prepare","id":region_pending.target,"prior":region_pending.prior,"goal":region_pending.goal,"known":region_known_ids()}
		if not region_worker.start(job):cancel_region_travel("后台地区任务启动失败，原地区保留");return
		region_pending.phase="worker_running";return
	if region_pending.get("phase","")=="worker_running":
		var result:=region_worker.poll()
		if result.is_empty():return
		if not result.get("ok",false) or result.get("kind")!="travel_prepare" or result.get("id")!=region_pending.target or int(result.get("goal",-1))!=int(region_pending.goal) or region_active!=region_pending.from or str(region_dormant.get(region_pending.target,""))!=region_pending.prior:
			cancel_region_travel("后台地区校验失败，原地区保留");return
		var prepared:=RegionSession.restore_native(region_pending.target,RegionSession.decode(result.get("snapshot","")),region_known_ids())
		if prepared==null or RegionSession.clock(prepared)!=int(result.get("clock",-1)) or RegionSession.clock(prepared)>int(region_pending.goal):
			cancel_region_travel("地区恢复失败，原地区保留");return
		region_pending.model=prepared;region_pending.phase="catchup"
	var next:Ecology=region_pending.model
	var remaining:int=int(region_pending.goal)-RegionSession.clock(next)
	if remaining<0:cancel_region_travel("地区时钟越界，切换已取消");return
	if next.biology_pending() and remaining==0:
		next.advance_biology(6000)
	elif remaining>0:
		next.advance_realtime(maxf(0.000000001,float(remaining)*next.Motor.DT-next.rt_fraction),6000,remaining)
	if RegionSession.clock(next)==int(region_pending.goal) and not next.biology_pending():
		finish_region_travel()
	elif is_instance_valid(ecology_view):
		ecology_view.interaction_notice="补算地区生态 · 剩余 %d 固定帧 · Esc取消"%maxi(0,int(region_pending.goal)-RegionSession.clock(next))
		ecology_view.notice_until=ecology.minute+10;ecology_view.update_hud()
func cancel_region_travel(message:String)->void:
	if region_pending.get("phase","") in ["worker_wait","worker_running"]:region_worker.cancel()
	region_pending.clear();busy=false;live_clock_wall_usec=0;region_notice(message)
func finish_region_travel()->bool:
	var next:Ecology=region_pending.model;var target:String=region_pending.target;var d:int=region_pending.d
	var entry:=RegionAtlas.boundary_entry(next,STEPS[d],float(region_pending.along))
	if entry.x<0:cancel_region_travel("地区补算后出口被占用，原地区保留");return false
	if next.biology_pending() or RegionSession.clock(next)!=int(region_pending.goal):return false
	var original:Ecology=ecology;var prior:Ecology=ecology;var prior_id:=region_active
	if prior.trainers.has(prior.Trainer.PLAYER):
		var tx:=RegionTransfer.prepare(prior,next,prior_id,target,"trainer","",entry,cell,region_known_ids())
		if not tx.ok:cancel_region_travel("跨区队伍保护: "+str(tx.reason));return false
		prior=tx.source;next=tx.destination
	var saved:=RegionSession.encode(prior.snapshot())
	next.rt_fraction=original.rt_fraction
	ecology=next;region_active=target
	if not load_map(Ecology.region_id(entry),entry,d):
		ecology=original;region_active=prior_id;cancel_region_travel("实际地图进入失败，原地区保留");return false
	region_dormant[prior_id]=saved;region_dormant.erase(target);region_visited[target]=true;region_clock_cache[prior_id]=RegionSession.clock(prior);region_clock_cache.erase(target)
	region_pending.clear();busy=false;live_clock_wall_usec=0
	trainer_cursor=-1;trainer_panel_key=""
	region_notice("关都 "+region_active+" · "+region_label()+" · Ctrl+M 查看大地图")
	_commit_autosave()
	return true
func toggle_region_atlas()->void:
	if is_instance_valid(region_panel) and region_panel.visible:
		region_panel.hide();return
	if not is_instance_valid(region_layer):
		region_layer=CanvasLayer.new();region_layer.layer=80;add_child(region_layer)
	if is_instance_valid(region_panel):region_panel.free()
	region_panel=PanelContainer.new();region_panel.position=Vector2(16,16);region_layer.add_child(region_panel)
	var backing:=StyleBoxFlat.new();backing.bg_color=Color("#182823");backing.set_corner_radius_all(8);backing.set_content_margin_all(12)
	region_panel.add_theme_stylebox_override("panel",backing)
	var content:=VBoxContainer.new();region_panel.add_child(content)
	var title:=Label.new();title.text="关都自然世界 · 区域地图";title.add_theme_font_size_override("font_size",22);content.add_child(title)
	var subtitle:=Label.new();subtitle.text="★ 当前   ● 已探索   ◇ 已生成   ○ 未生成\n步行至地图边界探索新区，Ctrl+M / Esc 关闭";content.add_child(subtitle)
	var grid:=GridContainer.new();grid.columns=7;content.add_child(grid)
	var colors:Dictionary={"forest":"#326544","grassland":"#799d4b","wetland":"#397f9d","highland":"#847c73","lowland":"#71834b","coast":"#256d9c"}
	var center:=RegionAtlas.point(region_active)
	for y in range(center.y-3,center.y+4):
		for x in range(center.x-3,center.x+4):
			var id:=RegionAtlas.key(Vector2i(x,y));var tile:=RegionAtlas.tile(id)
			if tile.is_empty():
				grid.add_child(Label.new());continue
			var panel:=PanelContainer.new();var style:=StyleBoxFlat.new();style.bg_color=Color(colors[tile.biome]);style.set_corner_radius_all(3);style.set_content_margin_all(4)
			if id==region_active:style.border_color=Color("#ffda76");style.set_border_width_all(2)
			panel.add_theme_stylebox_override("panel",style);grid.add_child(panel)
			var label:=Label.new();label.text=("%s %s\n%s"%["★" if id==region_active else "●" if region_visited.has(id) else "◇" if region_dormant.has(id) else "○",id,tile.name]);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.add_theme_font_size_override("font_size",13);panel.add_child(label)
	var close:=Button.new();close.text="关闭";close.pressed.connect(func():region_panel.hide());content.add_child(close)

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
		if result.get("id")!=id or int(result.get("clock",-1))!=int(job.goal) or int(job.goal)>now or id==region_active or int(job.epoch)!=region_epoch or region_dormant.get(id,"")!=job.prior or not result.get("snapshot") is String:
			region_background_failures+=1;return
		region_dormant[id]=result.snapshot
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
		if region_work_cooldown>0.0 or now<region_epoch+480:return
		region_work_cooldown=0.35
		var id:=RegionSession.next_remote(region_active,region_dormant,region_epoch,now,region_clock_cache)
		var priority:=region_migration_priority
		var prioritized:bool=(not region_priority_last or id=="") and priority!="" and priority!=region_active and RegionAtlas.valid_id(priority) and (not region_dormant.has(priority) or int(region_clock_cache.get(priority,region_epoch))<now)
		if prioritized:id=priority
		if id=="":return
		if region_async_enabled and region_worker.available():
			var base:int=int(region_clock_cache.get(id,region_epoch))
			var job:Dictionary={"id":id,"prior":str(region_dormant.get(id,"")),"epoch":region_epoch,"base":base,"goal":RegionSession.remote_goal(base,now),"tier":RegionSession.remote_tier(region_active,id),"async":true,"known":region_known_ids()}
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
		region_work={"id":id,"model":next,"goal":RegionSession.remote_goal(RegionSession.clock(next),now),"tier":RegionSession.remote_tier(region_active,id)}
	var next:Ecology=region_work.model
	if not RegionSession.advance_remote_toward(next,int(region_work.goal),2500,int(region_work.tier)):return
	region_dormant[region_work.id]=RegionSession.encode(next.snapshot())
	region_clock_cache[region_work.id]=RegionSession.clock(next)
	region_background_commits+=1;region_work.clear()
	live_save_dirty=true

func _exit_tree()->void:
	region_worker.shutdown()
	super._exit_tree()

func region_known_from(active:Dictionary,dormant:Dictionary)->Dictionary:
	return RegionSession.known_ids(active,dormant)
func region_known_ids()->Dictionary:
	var known:Dictionary={}
	for uid in ecology.animals:known[uid]=true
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
		for a in saved.animals.values():
			var j:Dictionary=a.get("region_journey",{})
			if j.is_empty() or a.cell!=j.goal or a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or j.until<saved.minute:continue
			region_remote_departures[id]={"uid":a.uid,"target":j.to}
			break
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
	var next:Ecology
	region_worker.cancel();region_work.clear()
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
		var saved:Variant=RegionSession.decode(region_dormant[source_id])
		if not saved is Dictionary or not saved.get("animals",{}).has(uid):return false
		var a:Dictionary=saved.animals[uid]
		# The actual live destination has no available family slot. This
		# is a rejected admission, not a cross-clock transfer. Cancel just
		# the source's pending journey in its own authoritative snapshot.
		if not ecology.PopulationLimit.room(ecology,a.species_id) and region_async_enabled and region_worker.available():
			var rejection:Dictionary={"kind":"remote_reject","async":true,"uid":uid,"from":source_id,"id":target,"source_prior":region_dormant[source_id],"prior":"","epoch":region_epoch,"base":RegionSession.snapshot_clock(saved),"species":a.species_id,"known":region_known_ids()}
			if region_worker.start(rejection):
				region_wild_pending=rejection;return true
			return false
		if RegionSession.clock(ecology)-RegionSession.snapshot_clock(saved)>REGION_MIGRATION_MAX_SYNC_STEPS:
			region_migration_priority=source_id;region_migration_deferrals+=1
			return false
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
	region_worker.cancel();region_work.clear()
	region_wild_pending={"uid":uid,"from":source_id,"id":target,"source":source,"model":destination,"goal":goal}
	busy=true
	pump_wild_transition()
	return true
func pump_wild_transition()->void:
	if region_wild_pending.is_empty():return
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
	if not RegionSession.advance_toward(source,goal,4000):return
	if not RegionSession.advance_toward(next,goal,4000):return
	var uid:String=region_wild_pending.uid;var target:String=region_wild_pending.id;var from:String=region_wild_pending.from
	var tx:=RegionTransfer.prepare(source,next,from,target,"wild",uid,Vector2i.ZERO,cell,region_known_ids())
	var original:Ecology=ecology;var committed:=false
	if tx.ok:
		var active_next:Ecology=tx.source if from==region_active else tx.destination if target==region_active else null
		var admitted:=true
		if active_next!=null:
			ecology=active_next;ecology.rt_fraction=original.rt_fraction
			admitted=load_map(map_id,cell,direction,true)
			if not admitted:ecology=original
		if admitted:
			if from!=region_active:
				region_dormant[from]=RegionSession.encode(tx.source.snapshot());region_clock_cache[from]=goal
			if target!=region_active:
				region_dormant[target]=RegionSession.encode(tx.destination.snapshot());region_clock_cache[target]=goal
			committed=true;live_save_dirty=true
			if from!=region_active:region_remote_transfers+=1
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
	region_wild_pending.clear();busy=false;live_clock_wall_usec=0
	if committed:_commit_autosave()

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
		publish_remote_transfer_row(from,source);publish_remote_transfer_row(target,destination)
		region_remote_transfers+=1
	else:
		if int(source.get("clock",-1))!=int(region_clock_cache.get(from,-2)) or not source.identities.has(job.uid):return
		publish_remote_transfer_row(from,source);region_remote_rejections+=1
	live_save_dirty=true
