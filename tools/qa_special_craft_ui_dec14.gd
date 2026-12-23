extends "res://tools/qa_cave_expeditions_dec13.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var hero:Dictionary=g.native_avatar.body(g)
	var owner:String=w.Trainer.PLAYER
	var c:Dictionary={}
	for row in w.caves.values():
		if X.mode(row)=="tera" and row.get("large_gallery_v1",false) and not X.destinations(row).is_empty():c=row;break
	check(not c.is_empty(),"actual native Tera cave source")
	if c.is_empty():result();return
	var mouth:Vector2i=w.pos(c.portals[0].surface)
	check(stand(g,mouth) and g.mountain_portal(),"real player enters actual source cave")
	var before:int=w.Trainer.bag(w,owner).quantity("ROCKTERASHARD")
	var goals:Array=c.expedition.goals.duplicate(true)
	var all_walked:=true
	for i in range(goals.size()):
		if not travel(g,c,w.pos(goals[i])):all_walked=false;break
		if int(c.expedition.stage)==i:X.visit(w,hero)
	check(all_walked and c.expedition.rewarded,"paid native cave exploration and crystal collection")
	var after:int=w.Trainer.bag(w,owner).quantity("ROCKTERASHARD")
	check(after>=before+2,"actual cave resource enters original bag")
	if after<before+2:result();return
	# The isolated travel helper only steps the player. Complete the real
	# guardian's admitted native reservation before testing shared egress.
	var guard:Dictionary=w.animals.get(c.expedition.guardian,{})
	for tick in range(16000):
		if guard.is_empty() or not guard.get("underground",{}).has("motion"):break
		w.advance_actor_motion(guard)
	if not guard.is_empty() and guard.has("underground"):w.Caves.update_expedition_guard(w,guard,c)
	var exit_tile:Vector2i=w.pos(c.portals[0].inside)
	var route:Array=w.Caves.actor_path(w,c,hero,w.pos(hero.underground.cell),exit_tile)
	var walked:bool=not route.is_empty()
	for i in range(1,route.size()):
		if not walked:break
		var next:Vector2i=w.pos(route[i]);w.Caves.request_move(w,hero,next)
		for tick in range(16000):
			if not hero.underground.has("motion"):break
			w.advance_actor_motion(hero)
		g.native_avatar.sync_view(g)
		walked=w.pos(hero.underground.cell)==next
	check(walked and g.mountain_portal() and not hero.has("underground"),"native walk out of cave with collected shards")
	if hero.has("underground"):result();return
	g.input_enabled=true
	var bag=w.Trainer.bag(w,owner)
	bag.add("ECO_QUARTZ",12);bag.add("ECO_REFINED_METAL",6)
	w.trainers[owner].bag=bag.snapshot()
	g.player_survival.energy=100.0
	g.open_craft()
	var cv=g.craft_view
	check(is_instance_valid(cv),"player craft menu opens")
	if not is_instance_valid(cv):result();return
	cv.select_recipe("special_z_ring");cv.refresh(true)
	check(cv.page=="craft" and cv.category.get_selected_id()==cv.SPECIAL_GROUP and cv.recipes.item_count==34,"special recipes in distinct visible category")
	check(cv.info.text.contains("共鸣装配") and cv.info.text.contains("太晶洞穴") and cv.icon.texture!=null,"original item icon and explicit resource guidance")
	if DisplayServer.get_name()!="headless":await capture("special_craft_ui_dec14")
	cv.configure_mode("build")
	check(cv.category.get_item_index(cv.SPECIAL_GROUP)<0 and not cv.catalog_rows.is_empty(),"no battle recipes in construction category")
	cv.select_recipe("special_z_ring");cv.refresh(true)
	check(not cv.make_button.disabled,"real recipe enabled with collected shards")
	cv.make_button.pressed.emit();g.pump_gear()
	check(not g.craft_job.is_empty(),"native craft job starts")
	if g.craft_job.is_empty():result();return
	for i in range(5000):
		if g.craft_job.is_empty():break
		w.advance_realtime(4.0,0,240);g.sync_player_needs();g.pump_gear()
		if i%40==0:await process_frame
	bag=w.Trainer.bag(w,owner)
	check(bag.quantity("ZRING")==1 and bag.quantity("ROCKTERASHARD")==after-2,"actual cave shards consumed into canonical Z ring")
	var stored:Dictionary=bag.snapshot()
	cv.refresh(true)
	check(cv.make_button.disabled and cv.make_button.tooltip_text.contains("同类永久手环"),"repeat recipe rejected despite sufficient other materials")
	check(w.Trainer.bag(w,owner).snapshot()==stored,"duplicate rejection preserves real resources")
	cv.hide()
	check(g.apply_snapshot(g.snapshot()),"actual cave and crafted ring survive canonical save")
	root.remove_child(g);g.free();result()
