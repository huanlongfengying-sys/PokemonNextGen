extends "res://tools/qa_formal_environment039.gd"
const CaveView=preload("res://runtime/ecology/ecology_cave_view.gd")
func run()->void:
	start(); await process_frame
	var w=game.ecology
	var chosen:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree" and w.Entities.tree_slots(r)>=4 and not r.environment.get("legacy_geometry",false): chosen=r; break
	check(not chosen.is_empty(),"large tree available for rendering fixture")
	if not chosen.is_empty():
		var p:Vector2i=w.pos(chosen.cell)
		for d in w.DIRS:
			if w.walkable(p+d): p+=d; break
		check(game.load_map(Model.region_id(p),p,2),"actual main scene loads nest tree")
		await process_frame
		# Render fixture only: actual reproduction separately tested by ENV045.
		chosen.nest={"id":"visual:nest:0","slot":2,"egg":"","materials":4}
		chosen.extra_nests={"3":{"id":"visual:nest:1","slot":3,"egg":"","materials":3}}
		game.ecology_view.sync_nests()
		var views:Dictionary=game.ecology_view.nest_views
		check(views.has("visual:nest:0") and views.has("visual:nest:1"),"two actual independent nest sprites")
		if views.has("visual:nest:0") and views.has("visual:nest:1"):
			check(views["visual:nest:0"].position!=views["visual:nest:1"].position and views["visual:nest:0"].texture!=null and views["visual:nest:1"].texture!=null,"distinct branch anchors and native textures")
		game.ecology_view.hud_canvas.visible=false
		await capture("environment045_nests")
		game.ecology_view.hud_canvas.visible=true
		chosen.erase("nest"); chosen.erase("extra_nests"); game.ecology_view.sync_nests()
		check(not views.has("visual:nest:0") and not views.has("visual:nest:1"),"removed nest records remove both views")
	var c:Dictionary=w.caves["burrow:0001"]
	var mouth:=C.pos(c.portals[0].surface)
	check(game.load_map(Model.region_id(mouth),mouth,2),"actual burrow mouth opens")
	await process_frame
	game.ecology_view.inspect_burrow(c)
	var cv=game.ecology_view.cave_inspection
	check(cv!=null and cv.world==w,"real cave renderer uses same world")
	c.materials={"stone":2,"branch":1,"wood":1}; cv.sync(0.0)
	check(cv.material_views.size()==4,"four stored units display as four physical sprites")
	var loaded:=true
	for s in cv.material_views.values():
		if s.texture==null: loaded=false
	check(loaded,"all material sprites use loaded asset textures")
	await capture("environment045_storage")
	c.materials={"stone":1}; cv.sync(0.0)
	check(cv.material_views.size()==1,"material consumption removes displayed units")
	c.erase("materials"); game.ecology_view.close_burrow()
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ENV045_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
