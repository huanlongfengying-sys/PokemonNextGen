extends "res://tools/qa_formal_ecology.gd"
func run()->void:
	start(); await process_frame
	var w=game.ecology
	var a:Dictionary={}
	var target:=Vector2i(-1,-1)
	for candidate in w.animals.values():
		if not candidate.alive or candidate.species_id!="CATERPIE" or candidate.attached!="": continue
		var p:Vector2i=w.pos(candidate.cell)
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			if w.walkable(p+d): a=candidate; target=p+d; break
		if not a.is_empty(): break
	check(not a.is_empty(),"real map source and adjacent tile")
	if a.is_empty(): stop(); quit(1); return
	w.die(a,"age")
	check(game.load_map(Model.region_id(target),target,2),"formal map loads at real meat")
	await process_frame
	game.ecology_view.sync_actors(false)
	check(game.ecology_view.meat_views.size()>0,"formal surface meat sprite")
	check(game.interact() and game.ecology_view.interaction_notice.contains("绿毛虫肉"),"Z inspection actual material")
	await capture(".motion-unification/meat041-formal-surface")
	game._commit_autosave()
	check(game.save_queue.drain(),"formal save drain")
	var state:Dictionary=game.snapshot()
	stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(state),"formal restart exact state")
	check(game.ecology_view!=null and game.ecology_view.meat_views.size()>0,"meat sprite restored")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_MEAT041_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)