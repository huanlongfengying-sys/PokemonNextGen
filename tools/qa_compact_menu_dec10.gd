extends SceneTree
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func shot(name:String)->void:
	await process_frame;await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/ui_art_restored_"+name+".png")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	g.orbit_capture(false);w.minute=720;g.climate_visual_minute=-1;g.refresh_climate_visual();g.refresh_player_hud(1.0)
	await shot("final_world")
	print("HUD ",g.survival_panel.size," PARTY ",g.player_party_panel.size," TOOLS ",g.player_tools.size)
	ck(g.survival_panel.size.y<=64 and g.survival_bars.values().all(func(r):return not r.row.visible),"collapsed normal status")
	ck(g.player_party_row.get_child_count()==1,"empty party placeholders removed")
	var hud_skin:StyleBox=g.survival_panel.get_theme_stylebox("panel")
	ck(hud_skin is StyleBoxTexture and hud_skin.texture==g.PlayerUI.compact_frame_texture(),"HUD uses resized original pixel border texture")
	g.hud_details_button.pressed.emit();await shot("final_status")
	ck(g.survival_bars.values().all(func(r):return r.row.visible),"status expands on demand")
	g.hud_details_button.pressed.emit()
	var a:Dictionary=g.native_avatar.body(g)
	a.thirst=80.0;g.native_avatar.publish(g);g.refresh_player_hud(1.0)
	ck(g.survival_bars.thirst.row.visible and not g.survival_bars.hunger.row.visible,"critical thirst shown alone")
	a.thirst=0.0;g.native_avatar.publish(g)
	g.player_bag_toggle();g.refresh_player_hud(1.0);await shot("final_bag")
	ck(g.player_bag_open(),"native bag opens")
	if not g.player_bag_open():quit(1);return
	print("BAG ",g.player_bag_view.frame.size*g.player_bag_view.frame.scale)
	var v=g.player_bag_view
	var actual:Vector2=v.frame.size*v.frame.scale
	ck(actual.x<=v.size.x*0.45+1 and actual.y<=v.size.y*0.6 and v.frame.position.x>v.size.x*0.5,"original bag dock bounded")
	ck(v.background.texture==g.PlayerUI.texture("bag/bg_3") and v.list.get_theme_stylebox("selected").texture==g.PlayerUI.texture("bag/cursor") and v.tabs.size()==8,"original pocket artwork and cursor restored")
	ck(v.bag_art.texture!=null and v.list.item_count==1 and v.list.get_item_icon(0)!=null,"native bag art and item")
	ck(not g.player_party_panel.visible,"no party behind bag")
	v.set_pocket(9);ck(v.list.item_count==0 and not v.action.visible and not v.plant_action.visible and not v.eat_action.visible,"empty pocket hides actions")
	v.tabs[4].pressed.emit()
	ck(v.pocket==5 and v.background.texture==g.PlayerUI.texture("bag/bg_5"),"original pocket controls change actual artwork")
	await shot("berry_pocket")
	v.set_pocket(3)
	var before:Dictionary=w.trainers[w.Trainer.PLAYER].bag.duplicate()
	v.action.pressed.emit()
	ck(not g.player_bag_open() and w.trainers[w.Trainer.PLAYER].bag==before,"native ball selection preserves stock")
	g.craft_button.pressed.emit();await shot("final_craft")
	ck(is_instance_valid(g.craft_view) and g.craft_view.visible,"craft toolbar opens")
	if not is_instance_valid(g.craft_view):quit(1);return
	var c=g.craft_view
	print("CRAFT ",c.size," recipes=",c.recipes.item_count)
	ck(c.size.x<=380,"craft dock bounded")
	ck(c.recipes.get_theme_stylebox("panel") is StyleBoxTexture and c.recipes.get_theme_stylebox("panel").texture==g.PlayerUI.compact_frame_texture(),"craft uses resized original texture")
	ck(c.recipes.item_count<g.Equipment.RECIPES.size() and not c.equip_strip.visible and c.page=="craft","craft filters buildings")
	g.open_build();await shot("final_build")
	ck(c.page=="build" and c.category.get_selected_id()==3 and c.recipes.item_count>0 and c.recipes.item_count<70,"default structural category")
	c.search.text="build_wall";c.rebuild()
	ck(c.recipes.item_count==1 and c.selected=="build_wall","search native recipe")
	c.select_recipe("build_tank")
	ck(c.selected=="build_tank" and c.category.get_selected_id()==c.recipe_group("build_tank"),"station recipe selects correct group")
	c.configure_mode("build");c.category.select(0);c.rebuild()
	var seen:Array=[]
	for i in range(c.recipes.item_count):seen.append(c.recipes.get_item_metadata(i))
	c.configure_mode("craft");c.category.select(0);c.rebuild()
	for i in range(c.recipes.item_count):seen.append(c.recipes.get_item_metadata(i))
	ck(seen.size()==g.Equipment.RECIPES.size() and g.Equipment.RECIPES.keys().all(func(id):return id in seen),"all recipes reachable")
	g.open_equipment();await shot("final_gear")
	ck(c.page=="gear" and c.equip_strip.visible,"explicit gear page")
	g.player_bag_toggle();g.refresh_player_hud(1.0)
	ck(g.player_bag_open() and not c.visible,"panels exclusive")
	g.close_player_panels()
	ck(not g.primary_panel_open(),"close returns to world")
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	bag.add("ECO_WOOD",20);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	g.open_craft();c.select_recipe("plank")
	var stock:int=g.Equipment.counts(w).get("ECO_PLANK",0)
	c.make_button.pressed.emit();g.pump_gear()
	ck(not g.craft_job.is_empty() and g.craft_job.id=="plank","real selected recipe starts work")
	if not g.craft_job.is_empty():
		w.minute+=int(g.craft_job.duration);g.pump_gear()
	ck(g.Equipment.counts(w).get("ECO_PLANK",0)==stock+int(g.Equipment.RECIPES.plank.quantity),"native material transaction completes")
	g.close_player_panels()
	print("COMPACT_MENU ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
