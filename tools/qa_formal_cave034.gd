extends "res://tools/qa_formal_ecology.gd"
const C=preload("res://runtime/ecology/ecology_caves.gd")
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	game.ecology_birds_enabled=true; game.ecology_caves_enabled=true; game.ecology_rodents_enabled=true
	game.ecology_spatial_enabled=true; game.ecology_size_enabled=true; game.ecology_realtime_enabled=true; game.ecology_continuous_ground_enabled=true; game.ecology_continuous_space_enabled=true
	root.add_child(game)
func run()->void:
	start(); await process_frame
	check(game.ecology.initialized and game.ecology.rodent_family_enabled,"actual main initialized rodent candidate")
	if not game.ecology.initialized: stop(); quit(1); return
	var w:Dictionary=game.ecology.caves[C.MOUNTAIN_ID]; var e:Dictionary=w.portals[0]; var p:=C.pos(e.surface)
	check(game.load_map(Model.region_id(p),p,2),"isolated fixture starts at real cave mouth")
	check(game.interact() and game.map_id==C.MOUNTAIN_MAP,"Z enters actual mountain map")
	if game.map_id!=C.MOUNTAIN_MAP: stop(); quit(1); return
	check(game.cave_view.world==game.ecology and game.cell==C.pos(e.inside),"same ecology owner and linked interior cell")
	await capture("cave034_mountain")
	var goal:=C.pos(w.portals[1].inside)
	var route:=C.path(w,game.cell,goal,32.0)
	check(not route.is_empty(),"connected path inside mountain")
	var walked:=true
	for i in range(1,route.size()):
		var delta:Vector2i=C.pos(route[i])-game.cell; var d:int=2 if delta.y>0 else 8 if delta.y<0 else 6 if delta.x>0 else 4
		if not game.request_step(d,false): walked=false; break
	check(walked and game.cell==goal,"actual player traverses second mouth")
	game._commit_autosave(); check(game.save_queue.drain(),"underground save commits")
	var state:Dictionary=game.snapshot(); stop(); start(); await process_frame
	check(game.map_id==C.MOUNTAIN_MAP and norm(game.snapshot())==norm(state),"restart restores cave map and whole state")
	check(game.interact() and game.map_id==Model.region_id(C.pos(w.portals[1].surface)) and game.cell==C.pos(w.portals[1].surface),"actual second exit returns correct surface cell")
	var b:Dictionary={}
	for c in game.ecology.caves.values():
		if c.kind=="burrow": b=c; break
	if not b.is_empty():
		p=C.pos(b.portals[0].surface)
		check(game.load_map(Model.region_id(p),p,2),"isolated fixture reaches burrow mouth")
		game.ecology_view.inspect_burrow(b); await process_frame
		await capture("cave034_burrow")
	print("FORMAL_CAVE_QA ",checks," failed=",failures)
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	quit(0 if failures.is_empty() else 1)
