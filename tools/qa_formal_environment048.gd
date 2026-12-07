extends "res://tools/qa_formal_environment047.gd"
func run()->void:
	var original:=Store.new("user://nextgen_overworld_v1.json")
	var saved:=original.candidates()
	check(not saved.is_empty(),"actual formal save is available read-only")
	if saved.is_empty(): quit(1); return
	var old:Dictionary=saved[0].state
	var isolated:=Store.new(path)
	check(isolated.commit(old),"copy real save into isolated alternating journal")
	start(); await process_frame
	var w=game.ecology
	check(not game.autosave_suspended and game.is_ecology_map(game.map_id),"actual formal startup migrates existing save")
	var moved:=0; var missing:=0; var stock_delta:=0
	for id in old.ecology.resources:
		var r:Dictionary=old.ecology.resources[id]
		if not w.resources.has(id): missing+=1; continue
		var now:Dictionary=w.resources[id]
		if r.cell!=now.cell: moved+=1
		if r.kind in ["flower","grass","shrub"] and old.ecology.totals.get("environment039",false): stock_delta+=absi(int(r.stock)-int(now.stock))
	check(missing==0 and stock_delta==0,"existing resources preserved, no unexplained plant stock change")
	var stale:=0
	for a in w.animals.values():
		if a.get("defense",{}).get("source")=="player" or a.get("bird_avoid",{}).get("source")=="player": stale+=1
	check(stale==0,"no player-sourced alarm in real migrated save")
	var blocked:=0; var travelled:=0; var paths:=0
	for a in w.animals.values():
		if a.species_id not in ["PIDGEY","PIDGEOTTO","PIDGEOT"] or not w.visible_body(a): continue
		var at:Vector2i=w.pos(a.cell)
		for d in w.DIRS:
			var p:Vector2i=at+d*2; var q:Vector2i=at+d
			if not w.walkable(p) or not w.walkable(q) or Model.region_id(p)!=Model.region_id(q) or not w.SpatialMotion.player_clear(w,p,p): continue
			if not game.load_map(Model.region_id(p),p,2): continue
			var direction:int=2 if d.y<0 else 8 if d.y>0 else 6 if d.x<0 else 4
			if not w.SpatialMotion.player_clear(w,p,q): continue
			if game.request_step(direction,false):
				travelled+=1
				if not w.SpatialMotion.player_clear(w,q,at) and not game.request_step(direction,false): blocked+=1
				w.advance_realtime(0.8)
				paths+=1
			break
	check(travelled>=2,"actual player steps toward multiple birds through formal input path")
	check(blocked>0,"at least one physical bird collision is still enforced")
	var alarm:=0
	for e in w.events:
		if e.kind in ["danger_detected","bird_alarm_relay"] and e.data.get("source")=="player" and e.minute>=int(old.ecology.minute): alarm+=1
	check(alarm==0,"actual approach and clock emit no new player alarms")
	print("APPROACH travelled=",travelled," blocked=",blocked," ticks=",paths)
	var overlap:=0; var portals:=0; var wrong_art:=0
	for c in w.caves.values():
		for i in range(c.portals.size()):
			var p:Vector2i=w.pos(c.portals[i].surface); portals+=1
			for r in w.resources.values():
				if r.kind in ["grass","shrub","flower","tree"] and w.distance(p,w.pos(r.cell))<=2:
					overlap+=1
					print("OVERLAP ",c.id,":",i," mouth=",p," resource=",r.id," kind=",r.kind," cell=",r.cell," refs=",w.animals.values().filter(func(a):return a.get("target")==r.id or a.get("defense",{}).get("refuge")==r.id or (w.visible_body(a) and w.distance(w.pos(a.cell),w.pos(r.cell))<=1)).map(func(a):return [a.uid,a.activity,a.cell,a.get("target","")]))
			var observer:=p
			for d in w.DIRS:
				if w.walkable(p+d) and w.SpatialMotion.player_clear(w,p+d,p+d): observer=p+d; break
			if not game.load_map(Model.region_id(p),observer,2): wrong_art+=1; continue
			await process_frame
			var lab=game.ecology_view
			var s:Sprite2D=lab.cave_entrances.get(c.id+":"+str(i))
			if s==null or s.texture!=lab.texture("env7_burrow" if c.kind=="burrow" else "env4_mountain_mouth"): wrong_art+=1
			if c.kind=="burrow" and i==0:
				lab.hud_canvas.visible=false
				await capture("environment048_migrated_burrow")
				lab.hud_canvas.visible=true
	check(portals>=3 and wrong_art==0,"all real migrated cave mouths use native assets")
	print("PORTAL_AUDIT portals=",portals," remaining_cover=",overlap," moved=",moved)
	check(overlap==0,"no plant within two-cell buffer in migrated actual save")
	var mountain:Dictionary=w.caves.get(w.Caves.MOUNTAIN_ID,{})
	if not mountain.is_empty():
		var mouth:Vector2i=w.pos(mountain.portals[0].surface)
		check(game.load_map(Model.region_id(mouth),mouth,2) and game.interact() and game.is_cave_map(game.map_id),"player really enters repaired mountain")
		var goal:Vector2i=w.pos(mountain.portals[1].inside)
		var route:Array=w.Caves.path(mountain,game.cell,goal,32.0)
		var walked:bool=not route.is_empty()
		for i in range(1,route.size()):
			var d:Vector2i=w.pos(route[i])-game.cell
			if not game.request_step(2 if d.y>0 else 8 if d.y<0 else 6 if d.x>0 else 4,false): walked=false; break
		check(walked and game.cell==goal,"actual interior walking connects both preserved mouths")
		check(game.interact() and game.cell==w.pos(mountain.portals[1].surface),"other exit resolves repaired surface coordinate")
	check(game._commit_autosave() and game.save_queue.drain(),"actual migrated gameplay commits only isolated save")
	var state:Dictionary=game.snapshot()
	stop(); start(); await process_frame
	check(not game.autosave_suspended and norm(game.snapshot())==norm(state),"restart preserves exact played state")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ENV048 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
