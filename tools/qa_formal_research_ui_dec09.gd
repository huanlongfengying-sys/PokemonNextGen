extends "res://tools/qa_formal_research_flow_dec07.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology;var view=game.ecology_view
	var pos:=Vector2i(-1,-1)
	for d in [Vector2i(2,0),Vector2i(-2,0),Vector2i(0,2),Vector2i(0,-2),Vector2i(1,1),Vector2i(-1,-1),Vector2i(3,0)]:
		var q:Vector2i=game.cell+d
		if w.walkable(q) and w.SpatialMotion.landing_clear(w,{"uid":"qa_ui","species_id":"CHARMANDER","is_egg":false,"size_value":0.0,"attached":""},q):pos=q;break
	check(pos.x>=0,"nearby legal cell")
	if pos.x<0:result();return
	var uid:String=w.spawn("CHARMANDER",pos,"MALE",false,[],true)
	check(uid!="","real native actor")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid];a.size_value=0.0;a.age=4320;a.stage_age=4320;a.nature="JOLLY";a.contest.smart=255;a.activity="sleep";a.energy=60.0
	check(T.register(w,T.PLAYER,10),"native bag")
	T.bind(w,a,T.PLAYER,"POKEBALL",false)
	check(T.owned(a,T.PLAYER),"actual owned partner")
	view.sync_actors(false);view.selected=uid
	w.begin_biology()
	check(w.biology_pending(),"actual incomplete biological tick")
	game.busy=true
	game.player_energy_button.pressed.emit()
	var energy=game.player_energy_view
	check(is_instance_valid(energy) and energy.visible and is_same(energy.actor,a),"energy button opens during busy biological tick")
	if is_instance_valid(energy):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/research_ui_energy_dec09.png")
	game.player_research_button.pressed.emit()
	var ed=view.skill_editor
	check(is_instance_valid(ed) and ed.visible and is_same(ed.actor,a),"research button opens during busy biological tick and sleep")
	if not is_instance_valid(ed) or not ed.visible:result();return
	check(not energy.visible,"energy closes when switching to research")
	var raw:Dictionary={"carrier":"line","mix":{"FIRE":100}}
	var recipe:=P.compile(raw)
	ed.set_recipe(recipe);ed.quick_sync();ed.refresh()
	check(ed.draft()==recipe and not ed.get_ok_button().disabled,"legal draft selectable")
	if DisplayServer.get_name()!="headless":
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://qa_reports/research_ui_editor_dec09.png")
		var button:Button=ed.get_ok_button()
		check(Rect2(Vector2.ZERO,Vector2(ed.size)).encloses(button.get_global_rect()) and ed.position.y>=0 and ed.position.y+ed.size.y<=root.size.y,"quick confirm fully inside real viewport")
		ed.advanced_switch.button_pressed=true
		await process_frame;await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(ed.size)).encloses(button.get_global_rect()) and ed.position.y+ed.size.y<=root.size.y,"advanced confirm fully inside real viewport")
		root.get_texture().get_image().save_png("res://qa_reports/research_ui_advanced_dec09.png")
		ed.advanced_switch.button_pressed=false
		await process_frame;await RenderingServer.frame_post_draw
	var serial:int=w.recent_events("skill_research_started").size()
	# Click the real confirm button before the pending biology finishes.
	ed.get_ok_button().pressed.emit()
	check(not view.research_pending.is_empty() and not a.has("skill_research"),"submission queued without mutation inside unfinished tick")
	game.busy=false
	for i in range(200):
		if view.research_pending.is_empty():break
		await process_frame
	check(view.research_pending.is_empty() and not w.biology_pending(),"actual scene loop commits at safe boundary")
	check(a.get("skill_research",{}).get("recipe",{})==recipe and w.recent_events("skill_research_started").size()==serial+1,"one real research submission")
	check(clone(w)!=null,"post-submit native save restores")
	# Owned, contained partner remains inspectable.
	game.player_energy_button.pressed.emit()
	check(energy.visible and is_same(energy.actor,a),"energy reopens after research")
	game.player_research_button.pressed.emit()
	check(ed.visible and not energy.visible,"research reopens after energy")
	root.remove_child(game);game.free();result()
