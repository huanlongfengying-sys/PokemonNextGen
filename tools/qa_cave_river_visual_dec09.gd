extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const View=preload("res://runtime/ecology/ecology_cave_view.gd")
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":quit(1);return
	var w:=S.create_at_epoch("8,3",0);var c:Dictionary={}
	if w==null:quit(1);return
	for cave in w.caves.values():
		C.seep(w,cave);C.river_flow(w,cave)
		if int(cave.get("river",{}).get("stock",0))>0:c=cave;break
	if c.is_empty():quit(1);return
	var view:=View.new()
	if not view.configure(w,c.id):quit(1);return
	root.add_child(view)
	var camera:=Camera2D.new();camera.position=Vector2(51,27)*32+Vector2(16,16);camera.zoom=Vector2(1.6,1.6)
	view.add_child(camera);camera.make_current()
	for i in range(8):await process_frame
	view.sync(0.016)
	await process_frame;await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	var path:="res://.motion-unification/cave-river-remains-dec09/river-visible.png"
	var err:=im.save_png(ProjectSettings.globalize_path(path))
	print("RIVER_GPU_RESULT ",JSON.stringify({"rendered":view.river_texture!=null,"cells":c.river.cells.size(),"stock":c.river.stock,"image":[im.get_width(),im.get_height()],"saved":err==OK}))
	quit(0 if view.river_texture!=null and err==OK else 1)
