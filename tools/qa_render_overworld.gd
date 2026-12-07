extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = load("res://runtime/main.tscn").instantiate()
	game.autosave_enabled = false
	root.add_child(game)
	game.input_enabled = false
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im == null or im.is_empty():
		printerr("No actual rendered framebuffer")
		quit(2)
		return
	var path := ProjectSettings.globalize_path("res://overworld_preview.png")
	var err := im.save_png(path)
	print("RENDER ",im.get_size()," map=",game.map_id," cell=",game.cell," result=",err," path=",path)
	quit(0 if err==OK else 2)
