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
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/data/world.json"))
	if not parsed is Dictionary: push_error("Missing native player asset contract"); return
	world={"player_asset":parsed.player_asset}
	_make_player(); _make_ui()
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
	if not is_ecology_map(id) and not is_cave_map(id): return false
	return super.load_map(id,target,facing,allow_door_arrival)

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
var trainer_cursor:=-1
func trainer_action(action:String,uid:String="",ball:String="POKEBALL")->Dictionary:
	if busy or dialog_open or autosave_suspended or not is_ecology_map(map_id) or ecology==null or not is_instance_valid(ecology_view): return {"ok":false,"reason":"unavailable"}
	if not "trainers" in ecology: return {"ok":false,"reason":"training_not_connected"}
	if ecology.biology_pending(): return {"ok":false,"reason":"world_transaction_pending"}
	var w=ecology
	var id:=Training.PLAYER
	var registered:=false
	if not w.trainers.has(id):
		if not Training.register(w,id,Training.STARTER_BALLS): return {"ok":false,"reason":"bag_initialization_failed"}
		registered=true
	var result:Dictionary={"ok":false}
	if action=="party":
		var ids:=Training.team(w,id)
		if not ids.is_empty():
			trainer_cursor=(trainer_cursor+1)%ids.size()
			ecology_view.selected=""
			result={"ok":true,"uid":ids[trainer_cursor]}
		else: result={"ok":false,"reason":"empty_party"}
	elif action=="throw":
		result=Training.throw_ball(w,id,cell,uid,ball)
	elif action=="greet":
		result={"ok":Training.greet(w,id,cell,uid)}
	elif action=="join":
		result={"ok":Training.join(w,id,cell,uid,ball)}
	else:
		var ids:=Training.team(w,id)
		if uid not in ids and not ids.is_empty(): uid=ids[clampi(trainer_cursor,0,ids.size()-1)]
		if w.animals.has(uid) and uid in ids:
			var a:Dictionary=w.animals[uid]
			if action=="toggle":
				result={"ok":Training.release_actor(w,id,cell,uid) if Training.contained(a) else Training.recall(w,id,cell,uid),"uid":uid}
			elif action=="mode":
				var index:=Training.MODES.find(a.trainer_mode)
				result={"ok":Training.set_mode(w,id,uid,Training.MODES[(index+1)%Training.MODES.size()]),"uid":uid}
	if result.get("ok",false) or registered:
		ecology_view.sync_actors()
		if autosave_enabled: _commit_autosave()
	return result

func trainer_notice(action:String,result:Dictionary)->void:
	if not is_instance_valid(ecology_view) or ecology==null or not "trainers" in ecology: return
	var w=ecology
	var id:=Training.PLAYER
	var ids:=Training.team(w,id)
	var selected:String=str(result.get("uid",""))
	if selected!="" and w.animals.has(selected):
		var a:Dictionary=w.animals[selected]
		var label:String=str(w.individual.species(a).get("real_name",a.species_id))
		# Use species IDs if the imported native encoding is damaged.
		if label.contains("�"): label=a.species_id
		var r:=Training.relation(a,id)
		ecology_view.interaction_notice="%s | %s | %s | 信任 %d 亲密 %d"%[label, "球内" if Training.contained(a) else "场上",{"follow":"跟随","free":"自由","stay":"等待"}.get(a.trainer_mode,a.trainer_mode),int(r.trust),int(r.affinity)]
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
	button.custom_minimum_size=Vector2(88,29)
	button.pressed.connect(func():
		var selected:String=trainer_target()
		var target:=selected if kind=="start" else trainer_move_target(selected) if kind=="move" else ""
		trainer_battle_notice(kind,value,trainer_battle_action(kind,value,target,trainer_condition if kind=="move" else "always"))
		trainer_panel_clock=0.0
	)
	parent.add_child(button)
	return button

func trainer_move_name(move:String)->String:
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
func trainer_pick(screen:Vector2)->String:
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
	if nearest!="":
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
	return input_enabled and not busy and not dialog_open and not autosave_suspended and region_pending.is_empty() and not (is_instance_valid(region_panel) and region_panel.visible) and ecology!=null and (is_ecology_map(map_id) or is_cave_map(map_id))

var trainer_menu:PopupMenu
var trainer_menu_rows:Array=[]
var trainer_menu_member:=""
var trainer_menu_target:=""
func trainer_menu_item(label:String,kind:String,value:String="")->void:
	var i:=trainer_menu_rows.size()
	trainer_menu_rows.append({"kind":kind,"value":value})
	trainer_menu.add_item(label,i)
func trainer_context(screen:Vector2)->bool:
	if not trainer_input_ready(): return false
	trainer_pick(screen)
	var uid:=trainer_battle_member()
	if uid=="": return false
	var motor:=trainer_live_motor(uid)
	var target:=trainer_target()
	if not is_instance_valid(trainer_menu):
		trainer_menu=PopupMenu.new()
		add_child(trainer_menu)
		trainer_menu.id_pressed.connect(trainer_context_selected)
	trainer_menu.clear(); trainer_menu_rows.clear()
	trainer_menu_member=uid; trainer_menu_target=target
	if motor.is_empty():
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
	if not trainer_input_ready() or index<0 or index>=trainer_menu_rows.size() or trainer_battle_member()!=trainer_menu_member: return
	var item:Dictionary=trainer_menu_rows[index]
	if item.kind=="condition":
		trainer_condition=item.value; trainer_panel_key=""; trainer_panel_clock=0.0; return
	trainer_battle_notice(item.kind,item.value,trainer_battle_action(item.kind,item.value,trainer_menu_target if item.kind=="start" else ""))
	trainer_panel_key=""; trainer_panel_clock=0.0
func _unhandled_input(event:InputEvent)->void:
	if not trainer_input_ready() or not event is InputEventMouseButton or not event.pressed: return
	if event.button_index==MOUSE_BUTTON_LEFT:
		if trainer_pick(event.position)!="": get_viewport().set_input_as_handled()
	elif event.button_index==MOUSE_BUTTON_RIGHT:
		if trainer_context(event.position): get_viewport().set_input_as_handled()
func trainer_panel_update()->void:
	var member:=trainer_battle_member() if ecology!=null and (is_ecology_map(map_id) or is_cave_map(map_id)) else ""
	if member=="" or (not is_instance_valid(cave_view) and (not is_instance_valid(ecology_view) or not ecology_view.hud_canvas.visible)):
		if is_instance_valid(trainer_panel): trainer_panel.hide()
		return
	var a:Dictionary=ecology.animals[member]
	var sid:String=ecology.duel_of(member)
	var motor:Dictionary={}
	if sid!="" and ecology.duels[sid].phase=="realtime": motor=ecology.duels[sid].rt.motors[member]
	var active:=not motor.is_empty()
	var moves:Array=a.moves.map(func(slot):return str(slot.id))
	if not is_instance_valid(trainer_panel):
		trainer_panel_layer=CanvasLayer.new()
		trainer_panel_layer.layer=20
		add_child(trainer_panel_layer)
		trainer_panel=PanelContainer.new()
		trainer_panel_layer.add_child(trainer_panel)
		var box:=VBoxContainer.new()
		trainer_panel.add_child(box)
		trainer_panel_status=Label.new()
		trainer_panel_status.add_theme_font_size_override("font_size",16)
		box.add_child(trainer_panel_status)
		trainer_panel_buttons=VBoxContainer.new()
		box.add_child(trainer_panel_buttons)
		trainer_panel_key=""
	var pending:Dictionary=motor.get("trainer_order",{})
	var tactic:Dictionary={"auto":"自由发挥","attack":"进攻","defend":"防守","withdraw":"保持距离"}
	var states:Dictionary={"ready":"准备","windup":"蓄力","dash":"释放","recovery":"恢复","evade":"闪避"}
	var selected:String=trainer_target()
	var label:String=ecology.Profiles.name_of(a.species_id)
	trainer_panel_status.text="%s  HP %d  SP %d%%  |  %s"%[label,a.hp,int(a.energy), "球内" if Training.contained(a) else states.get(motor.get("phase"),"备战")]
	if active:
		trainer_panel_status.text+="\n战术："+tactic.get(motor.get("trainer_tactic","auto"),"自由发挥")
		if not pending.is_empty(): trainer_panel_status.text+="  |  指令："+(trainer_move_name(pending.move) if pending.kind=="move" else {"evade":"闪开","stop":"停下","retreat":"撤离","jump":"跃起","guard":"防御","counter":"反击"}.get(pending.kind,pending.kind))
	else:
		trainer_panel_status.text+="\nTab切换伙伴 · 点击野生目标后挑战"
	var key:=member+"|"+str(active)+"|"+str(Training.contained(a))+"|"+str(moves)+"|"+selected+"|"+str(motor.get("trainer_tactic","auto"))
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
				button.disabled=not ecology.Realtime.Program.knows(ecology,a,ecology.Realtime.Program.native_recipe(ecology,move))
			var reaction:=HBoxContainer.new(); trainer_panel_buttons.add_child(reaction)
			for pair in [["闪开！ 空格","evade"],["防御！","guard"],["停下！","stop"]]:
				trainer_ui_button(reaction,pair[0],pair[1])
			var strategies:=OptionButton.new(); strategies.focus_mode=Control.FOCUS_NONE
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
			hint.text="右键：更多指挥 · Tab：切换伙伴"
			hint.add_theme_font_size_override("font_size",12)
			trainer_panel_buttons.add_child(hint)
	trainer_panel.reset_size()
	trainer_panel.show()
	trainer_panel.position=Vector2(12,maxf(12,get_viewport().get_visible_rect().size.y-trainer_panel.size.y-12))

func _process(delta:float)->void:
	if not region_wild_pending.is_empty():
		pump_wild_transition();return
	if not region_pending.is_empty():
		pump_region_travel();return
	super._process(delta)
	if ecology_clock_enabled and not autosave_suspended:
		pump_region_migration(delta)
		if region_offscreen_enabled and region_wild_pending.is_empty():pump_region_background(delta)
	trainer_panel_clock-=delta
	if trainer_panel_clock<=0.0:
		trainer_panel_clock=0.15
		trainer_panel_update()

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

func trainer_battle_action(kind:String,value:String="",target:String="",condition:Variant="always")->Dictionary:
	if busy or dialog_open or autosave_suspended or (not is_ecology_map(map_id) and not is_cave_map(map_id)) or ecology==null: return {"ok":false,"reason":"unavailable"}
	var uid:=trainer_battle_member()
	if uid=="": return {"ok":false,"reason":"empty_party"}
	var result:Dictionary
	if kind=="start":
		result={"ok":ecology.Realtime.Command.start(ecology,Training.PLAYER,cell,uid,target),"uid":uid}
	else:
		result=ecology.Realtime.Command.issue(ecology,Training.PLAYER,cell,uid,kind,value,target,condition)
	if result.get("ok",false) and autosave_enabled: _commit_autosave()
	return result

func trainer_battle_notice(kind:String,value:String,result:Dictionary)->void:
	if not is_instance_valid(ecology_view) and not is_instance_valid(cave_view): return
	var names:Dictionary={"start":"挑战","move":"招式","evade":"快闪开！","stop":"停止攻击！","retreat":"拉开距离！","jump":"向上闪避！","guard":"挡下来！","counter":"反击！","tactic":"战术"}
	var tactics:Dictionary={"auto":"自由发挥","attack":"进攻","defend":"防守","withdraw":"拉开距离"}
	var shown:String=names.get(kind,kind)
	if kind=="move" and ecology.individual.catalog.has_record("moves",value): shown+=" "+str(ecology.individual.catalog.get_record("moves",value).get("real_name",value))
	if kind=="tactic": shown+=" "+tactics.get(value,value)
	var notice:String=shown+(" · 指令已传达" if result.get("ok",false) else " · 未能执行 ("+str(result.get("reason","unavailable"))+")")
	if is_instance_valid(ecology_view):
		ecology_view.interaction_notice=notice; ecology_view.notice_until=ecology.minute+10; ecology_view.update_hud()
	else: message_label.text=notice

func trainer_battle_key(event:InputEventKey)->bool:
	if not trainer_input_ready() or not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or (is_instance_valid(trainer_menu) and trainer_menu.visible): return false
	var uid:=trainer_battle_member()
	if uid=="": return false
	if event.keycode==KEY_TAB:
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

# Intercept only the two battle shortcuts before GUI focus/navigation consumes
# Tab or Space. Outside combat, Space remains the original interaction key.
func _input(event:InputEvent)->void:
	if event is InputEventKey and event.keycode in [KEY_TAB,KEY_SPACE] and trainer_battle_key(event):
		get_viewport().set_input_as_handled()
func _unhandled_key_input(event:InputEvent)->void:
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
		var action:String={KEY_C:"throw",KEY_J:"greet",KEY_K:"join",KEY_V:"toggle",KEY_M:"mode"}.get(event.keycode,"")
		if action!="" and not event.ctrl_pressed and not event.alt_pressed:
			var uid:String=ecology_view.selected if is_instance_valid(ecology_view) else ""
			trainer_notice(action,trainer_action(action,uid))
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
var region_background_setup_usec:=0
var region_background_total_usec:=0
var region_clock_cache:Dictionary={}
var region_pending:Dictionary={}
var region_wild_pending:Dictionary={}
var region_migration_cooldown:=0.0
var region_layer:CanvasLayer
var region_panel:PanelContainer
var region_label_cache:Dictionary={}
func region_label()->String:
	if not region_label_cache.has(region_active):region_label_cache[region_active]=RegionAtlas.tile(region_active).name
	return str(region_label_cache[region_active])
func snapshot()->Dictionary:
	var value:=super.snapshot()
	if region_active!=RegionAtlas.ANCHOR or not region_dormant.is_empty() or region_epoch>0:
		var visits:=region_visited.keys();visits.sort()
		value.regional_world={"version":2,"seed":RegionAtlas.SEED,"active":region_active,"dormant":region_dormant.duplicate(),"epoch":region_epoch,"visited":visits}
	return value
func apply_snapshot(value:Variant)->bool:
	if not value is Dictionary:return false
	if not value.has("regional_world"):
		var old_id:=region_active
		region_active=RegionAtlas.ANCHOR
		if not apply_local_snapshot(value):
			region_active=old_id;return false
		region_dormant.clear();region_work.clear();region_clock_cache.clear();region_visited={RegionAtlas.ANCHOR:true};region_epoch=RegionSession.clock(ecology)
		ecology.set_meta("region_id",RegionAtlas.ANCHOR);ecology.set_meta("regional_migration_enabled",true)
		return true
	if value.get("schema")!=2 or not value.get("ecology") is Dictionary or not value.get("cell") is Array or value.cell.size()!=2:return false
	for n in [value.get("map"),value.get("direction"),value.cell[0],value.cell[1]]:
		if not (n is int or n is float) or float(n)!=floor(float(n)):return false
	if not STEPS.has(int(value.direction)) or not EcologyRelease.can_open(value,ecology_spatial_enabled,ecology_size_enabled,ecology_realtime_enabled,ecology_continuous_ground_enabled,ecology_continuous_space_enabled):return false
	var meta:Variant=value.regional_world
	if not RegionSession.validate_envelope(meta,value.ecology):print("RESTORE envelope");return false
	var replacement:=RegionSession.restore_native(meta.active,value.ecology,region_known_from(value.ecology,meta.dormant))
	if replacement==null:print("RESTORE model");return false
	var previous=ecology;var old_id:=region_active
	ecology=replacement;region_active=meta.active
	if not load_map(int(value.map),vec(value.cell),int(value.direction),true):
		print("RESTORE map ",value.map," cell=",value.cell," walk=",replacement.walkable(vec(value.cell))," clear=",replacement.SpatialMotion.player_clear(replacement,vec(value.cell),vec(value.cell)))
		ecology=previous;region_active=old_id;return false
	region_dormant=meta.dormant.duplicate();region_work.clear();region_clock_cache.clear();region_visited={}
	for id in meta.get("visited",meta.dormant.keys()+[meta.active]):region_visited[id]=true
	region_epoch=int(meta.get("epoch",0));dialog_open=false
	return true
func request_step(d:int,animate:bool=true)->bool:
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
	if target=="":region_notice("已到关都自然世界边缘");return false
	var next:Ecology
	region_work.clear() # uncommitted work can be replayed from persisted checkpoint
	if region_dormant.has(target):
		next=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),region_known_ids())
	else:
		next=RegionSession.create_at_epoch(target,region_epoch)
	if next==null:region_notice("地区生成或恢复校验失败，原地区未变");return false
	var along:=float(cell.y)/maxf(1.0,ecology.map_height-1) if delta.x!=0 else float(cell.x)/maxf(1.0,ecology.map_width-1)
	var entry:=RegionAtlas.boundary_entry(next,delta,along)
	if entry.x<0:region_notice("对岸没有安全入口，请沿边界寻找其他通道");return false
	var goal:=RegionSession.clock(ecology)
	if RegionSession.clock(next)>goal:region_notice("地区时钟不一致，拒绝切换");return false
	region_pending={"model":next,"target":target,"d":d,"entry":entry,"goal":goal,"along":along}
	busy=true
	if RegionSession.clock(next)==goal and not next.biology_pending():return finish_region_travel()
	region_notice("正在补算该地区离开后的真实生态时间，Esc可取消")
	return true
func pump_region_travel()->void:
	var next:Ecology=region_pending.model
	var remaining:int=int(region_pending.goal)-RegionSession.clock(next)
	if remaining<0:cancel_region_travel("地区时钟越界，切换已取消");return
	if next.biology_pending() and remaining==0:
		next.advance_biology(6000)
	elif remaining>0:
		next.advance_realtime(maxf(0.000000001,float(remaining)*next.Motor.DT-next.rt_fraction),6000)
	if RegionSession.clock(next)==int(region_pending.goal) and not next.biology_pending():
		finish_region_travel()
	elif is_instance_valid(ecology_view):
		ecology_view.interaction_notice="补算地区生态 · 剩余 %d 固定帧 · Esc取消"%maxi(0,int(region_pending.goal)-RegionSession.clock(next))
		ecology_view.notice_until=ecology.minute+10;ecology_view.update_hud()
func cancel_region_travel(message:String)->void:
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
	var title:=Label.new();title.text="关都自然世界 · 地区地图";title.add_theme_font_size_override("font_size",22);content.add_child(title)
	var subtitle:=Label.new();subtitle.text="★ 当前   ● 已探索   ○ 未探索\n步行至地图边界进入相邻地区，Ctrl+M / Esc 关闭";content.add_child(subtitle)
	var grid:=GridContainer.new();grid.columns=RegionAtlas.WIDTH;content.add_child(grid)
	var colors:Dictionary={"forest":"#326544","grassland":"#799d4b","wetland":"#397f9d","highland":"#847c73","lowland":"#71834b","coast":"#256d9c"}
	for y in range(RegionAtlas.HEIGHT):
		for x in range(RegionAtlas.WIDTH):
			var id:=RegionAtlas.key(Vector2i(x,y));var tile:=RegionAtlas.tile(id)
			var panel:=PanelContainer.new();var style:=StyleBoxFlat.new();style.bg_color=Color(colors[tile.biome]);style.set_corner_radius_all(3);style.set_content_margin_all(4)
			if id==region_active:style.border_color=Color("#ffda76");style.set_border_width_all(2)
			panel.add_theme_stylebox_override("panel",style);grid.add_child(panel)
			var label:=Label.new();label.text=("%s %s\n%s"%["★" if id==region_active else "●" if region_visited.has(id) else "○",id,tile.name]);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.add_theme_font_size_override("font_size",13);panel.add_child(label)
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
			region_background_failures+=1;region_work_cooldown=1.0;return
		var id:String=job.id
		if result.get("id")!=id or int(result.get("clock",-1))!=int(job.goal) or int(job.goal)>now or id==region_active or int(job.epoch)!=region_epoch or region_dormant.get(id,"")!=job.prior or not result.get("snapshot") is String:
			region_background_failures+=1;return
		region_dormant[id]=result.snapshot
		region_clock_cache[id]=int(result.clock)
		region_background_setup_usec+=int(result.get("setup_us",0));region_background_total_usec+=int(result.get("total_us",0))
		region_background_commits+=1;live_save_dirty=true
		return
	if region_work.is_empty():
		region_work_cooldown-=delta
		if region_work_cooldown>0.0 or now<region_epoch+480:return
		region_work_cooldown=0.35
		var id:=RegionSession.next_remote(region_active,region_dormant,region_epoch,now,region_clock_cache)
		if id=="":return
		if region_async_enabled and region_worker.available():
			var base:int=int(region_clock_cache.get(id,region_epoch))
			var job:Dictionary={"id":id,"prior":str(region_dormant.get(id,"")),"epoch":region_epoch,"base":base,"goal":mini(now,base+480),"async":true,"known":region_known_ids()}
			if region_worker.start(job):region_work=job;return
			region_background_failures+=1;region_work_cooldown=1.0;return
		var next:Ecology
		if region_dormant.has(id):next=RegionSession.restore_native(id,RegionSession.decode(region_dormant[id]),region_known_ids())
		else:next=RegionSession.create_at_epoch(id,region_epoch)
		if next==null:return
		region_work={"id":id,"model":next,"goal":mini(now,RegionSession.clock(next)+480)}
	var next:Ecology=region_work.model
	if not RegionSession.advance_toward(next,int(region_work.goal),2500):return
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
	return region_known_from({"animals":ecology.animals,"trainers":ecology.trainers},region_dormant)
func find_region_departure(w:Ecology)->String:
	for uid in w.animals:
		if w.animals[uid].has("region_journey") and RegionMigration.ready(w,w.animals[uid]):return uid
	return ""
func pump_region_migration(delta:float)->void:
	if ecology==null or busy or dialog_open or ecology.biology_pending() or not region_pending.is_empty() or not region_wild_pending.is_empty():return
	region_migration_cooldown-=delta
	if region_migration_cooldown>0:return
	region_migration_cooldown=0.3
	var uid:=find_region_departure(ecology)
	if uid=="":return
	var target:String=ecology.animals[uid].region_journey.to
	var next:Ecology
	region_work.clear()
	if region_dormant.has(target):next=RegionSession.restore_native(target,RegionSession.decode(region_dormant[target]),region_known_ids())
	else:next=RegionSession.create_at_epoch(target,region_epoch)
	if next==null or RegionSession.clock(next)>RegionSession.clock(ecology):return
	region_wild_pending={"uid":uid,"id":target,"model":next,"goal":RegionSession.clock(ecology)}
	busy=true
	pump_wild_transition()
func pump_wild_transition()->void:
	if region_wild_pending.is_empty():return
	var next:Ecology=region_wild_pending.model
	if not RegionSession.advance_toward(next,int(region_wild_pending.goal),6000):return
	var uid:String=region_wild_pending.uid;var target:String=region_wild_pending.id
	var tx:=RegionTransfer.prepare(ecology,next,region_active,target,"wild",uid,Vector2i.ZERO,cell,region_known_ids())
	var original:Ecology=ecology
	if tx.ok:
		ecology=tx.source;ecology.rt_fraction=original.rt_fraction
		if load_map(map_id,cell,direction,true):
			region_dormant[target]=RegionSession.encode(tx.destination.snapshot())
			region_clock_cache[target]=RegionSession.clock(tx.destination)
			live_save_dirty=true
		else:ecology=original
	if ecology.animals.has(uid):
		ecology.animals[uid].erase("region_journey");ecology.animals[uid].last_region_move=ecology.minute
	region_wild_pending.clear();busy=false;live_clock_wall_usec=0
	if tx.ok:_commit_autosave()
