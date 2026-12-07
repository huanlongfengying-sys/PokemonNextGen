extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-3,game.cell.y+4):
		for x in range(game.cell.x-3,game.cell.x+4):
			var q:=Vector2i(x,y)
			if w.distance(game.cell,q) in [2,3] and w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):p=q;break
		if p.x>=0:break
	check(p.x>=0,"nearby legal tile")
	if p.x<0:result();return
	var a:=actor(w,p,15,"THUNDERSHOCK")
	check(not a.is_empty(),"native actor")
	if a.is_empty():result();return
	a.entertainment=0
	var u=w.individual.unit(a);u.learn_move("TACKLE",0);a.merge(u.state,true)
	game.ecology_view.sync_actors(false);game.ecology_view.selected=a.uid
	game.player_research_button.pressed.emit();await process_frame
	var ed=game.ecology_view.skill_editor
	check(is_instance_valid(ed) and ed.visible,"HUD research opens existing editor")
	if not is_instance_valid(ed) or not ed.visible:result();return
	check(ed.quick_panel.visible and not ed.advanced_scroll.visible,"simple default")
	check(ed.quick_icon.texture!=null and ed.quick_mix.item_count>0,"native art and legal mix options")
	if ed.quick_mix.item_count==0:result();return
	ed.quick_mix.select(0);ed.quick_mix.item_selected.emit(0)
	var recipe:Dictionary=ed.draft()
	check(not recipe.is_empty() and not ed.get_ok_button().disabled,"simple control builds real recipe")
	ed.advanced_switch.button_pressed=true
	check(ed.advanced_scroll.visible and not ed.quick_panel.visible,"advanced expands")
	ed.advanced_switch.button_pressed=false
	check(ed.draft()==recipe,"mode switch preserves recipe")
	if DisplayServer.get_name()!="headless":
		await process_frame;await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.motion-unification/research-ui-dec07.png")
	ed.get_ok_button().pressed.emit();await process_frame
	check(a.get("skill_research",{}).get("recipe",{})==recipe,"actual research submitted")
	check(int(a.get("skill_research",{}).get("hits",-1))==0 and not a.get("skill_research",{}).get("equipped",true),"no free mastery")
	game.player_tools.get_child(0).get_child(1).pressed.emit();await process_frame
	check(game.player_bag_open(),"mouse bag button")
	game.player_bag_close()
	root.remove_child(game);game.free();result()
