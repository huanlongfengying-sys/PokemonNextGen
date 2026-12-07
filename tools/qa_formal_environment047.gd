extends "res://tools/qa_formal_ecology.gd"
const Life=preload("res://runtime/ecology/ecology_bird_life.gd")
func start()->void:
	game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_path=path; game.ecology_clock_enabled=false; game.input_enabled=false
	root.add_child(game)
func run()->void:
	start(); await process_frame
	var w=game.ecology
	var birds:Array=[]
	for a in w.animals.values():
		if a.species_id in ["PIDGEY","PIDGEOTTO"]: birds.append(a)
	check(birds.size()>=4 and not w.player_perception_enabled,"formal observer mode and both bird stages")
	var count:=0
	for a in birds:
		var at:Vector2i=w.pos(a.cell)
		for d in w.DIRS:
			var q:Vector2i=at+d; var p:Vector2i=at+d*2
			if not w.inside(q) or not w.inside(p): continue
			w.player_previous=p; w.player_obstacle=q
			w.notice_player_step(p,q)
			w.Defense.observe_player(w,a)
			w.Defense.alert(w,a,"player",q,"player")
			Life.relay_alarm(w,a)
			if a.get("defense",{}).get("source")=="player" or a.get("bird_avoid",{}).get("source")=="player": count+=1
	check(count==0,"all three direct player perception paths disabled")
	var a:Dictionary=birds[0]
	a.bird_avoid={"source":"player","cell":a.cell.duplicate(),"until":w.minute+30,"kind":"alarm"}
	check(not Life.avoid(w,a) and not a.has("bird_avoid"),"old player alarm is cleared")
	w.player_obstacle=Vector2i(-1,-1); w.player_previous=Vector2i(-1,-1)
	var old:=0
	for r in w.resources.values():
		if r.kind in ["tree","grass","shrub","flower"] and w.Caves.near_portal(w,w.pos(r.cell),2): old+=1
	check(old==0,"fresh cave buffer contains no tall vegetation")
	var b:Dictionary={}
	for c in w.caves.values():
		if c.kind=="burrow": b=c; break
	check(not b.is_empty(),"real burrow still exists")
	if not b.is_empty():
		var p:Vector2i=w.pos(b.portals[0].surface)
		check(game.load_map(Model.region_id(p),p,2),"formal scene reaches actual burrow mouth")
		await process_frame
		var lab=game.ecology_view
		var sprite:Sprite2D=lab.cave_entrances.get(b.id+":0")
		var expected:Texture2D=lab.texture("env7_burrow")
		check(sprite!=null and sprite.texture==expected and sprite.texture.get_width()==32,"native grassy mound replaces square hole")
		lab.hud_canvas.visible=false
		await capture("environment047_burrow")
		lab.hud_canvas.visible=true
	var grass:Dictionary={}
	for r in w.resources.values():
		if r.kind=="grass" and r.environment.health>=40 and r.environment.trampled<60: grass=r; break
	if not grass.is_empty():
		var p:Vector2i=w.pos(grass.cell)
		var observer:=p
		for d in w.DIRS:
			if w.walkable(p+d): observer=p+d; break
		check(game.load_map(Model.region_id(p),observer,2),"actual grass region opens")
		await process_frame
		var lab=game.ecology_view
		var s:Sprite2D=lab.plants.get(grass.id)
		var image:Image=w.Entities.cover_image(grass)
		check(s!=null and s.texture.get_height()==28 and image.get_size()==Vector2i(32,28) and s.hframes==1 and s.vframes==1,"single grass crop, shared cover geometry")
		lab.hud_canvas.visible=false
		await capture("environment047_grass")
		lab.hud_canvas.visible=true
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ENV047 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
