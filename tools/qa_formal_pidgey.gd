extends "res://tools/qa_formal_ecology.gd"
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	game.ecology_birds_enabled=true; game.ecology_spatial_enabled=true; game.ecology_size_enabled=true; game.ecology_realtime_enabled=true; game.ecology_continuous_ground_enabled=true; game.ecology_continuous_space_enabled=true
	root.add_child(game)
func run()->void:
	start(); await process_frame
	check(game.ecology.animals.size()==14,"shared world has all 14 founders")
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"real forest entrance")
	var w:Model=game.ecology
	var forms:Dictionary={}
	for a in w.animals.values():
		if not w.Profiles.bird(a) or forms.has(a.species_id): continue
		var p:Vector2i=w.pos(a.cell); var at:=p
		for d in [Vector2i(0,3),Vector2i(3,0),Vector2i(-3,0),Vector2i(0,-3)]:
			if w.walkable(p+d): at=p+d; break
		var id:int=game.FOREST_ID if p.x<w.SEAM_X else game.POND_ID
		check(game.load_map(id,at,2),"actual map at "+a.species_id)
		await process_frame
		var v=game.ecology_view; v.sync_actors(false); v.hud_canvas.hide()
		check(v.actors.has(a.uid) and v.actors[a.uid].visible,"live original sprite "+a.species_id)
		forms[a.species_id]=true
		await capture("pidgey_027_"+str(a.species_id).to_lower())
	check(forms.size()==3,"all three forms rendered")
	var snap:Dictionary=game.snapshot()
	check(game._commit_autosave() and game.save_queue.drain(),"isolated unified journal committed")
	stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(snap),"real scene preserves full mixed family")
	stop()
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_PIDGEY_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
