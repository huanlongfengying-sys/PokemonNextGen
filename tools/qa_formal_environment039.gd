extends "res://tools/qa_formal_cave034.gd"
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	game.ecology_environment_enabled=true
	game.ecology_birds_enabled=true; game.ecology_caves_enabled=true; game.ecology_rodents_enabled=true
	game.ecology_spatial_enabled=true; game.ecology_size_enabled=true; game.ecology_realtime_enabled=true; game.ecology_continuous_ground_enabled=true; game.ecology_continuous_space_enabled=true
	root.add_child(game)
func capture(name:String)->void:
	await super.capture(name.replace("cave034","environment039"))
func run()->void:
	start(); await process_frame
	check(game.ecology.initialized,"environment actual main initializes")
	var p:=Vector2i(12,12)
	while not game.ecology.walkable(p): p.x+=1
	check(game.load_map(Model.region_id(p),p,2),"actual forest opens")
	await process_frame
	await capture("environment039_forest")
	var images:Dictionary={}
	for r in game.ecology.resources.values():
		if r.kind=="tree" and game.ecology_view.plants.has(r.id):
			var sprite:Sprite2D=game.ecology_view.plants[r.id]
			if sprite.texture!=null: images[hash(sprite.texture.get_image().get_data())]=true
	check(images.size()>=3,"different actual loaded tree textures")
	p=Vector2i(44,16)
	while not game.ecology.walkable(p): p.y-=1
	check(game.load_map(Model.region_id(p),p,2),"actual watershed opens")
	await process_frame
	await capture("environment039_water")
	stop()
	await super.run()
