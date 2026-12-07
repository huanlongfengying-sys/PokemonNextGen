extends SceneTree
const Terrain=preload("res://runtime/ecology/ecology_terrain.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var lab=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	lab.save_enabled=false; lab.simulation_enabled=false
	root.add_child(lab); await process_frame
	var w=lab.world
	var old:Dictionary=w.water_cells.duplicate(true)
	var patterns:Array=JSON.parse_string(FileAccess.get_file_as_string("res://native_input/27501.json")).patterns
	var dirs=[Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.LEFT,Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(1,1)]
	var p=Vector2i(12,12); var all_valid=true; var used:Dictionary={}
	for mask in range(256):
		w.water_cells.clear(); w.water_cells[w.key(p)]=true
		for i in range(8):
			if mask&(1<<i): w.water_cells[w.key(p+dirs[i])]=true
		var q=Terrain.water_pattern(w,p)
		if q<0 or q>=patterns.size(): all_valid=false
		used[q]=true
	check(all_valid,"all 256 occupancy masks match source patterns")
	check(used.size()==47,"47 connected/isolated topology variants covered")
	w.water_cells.clear(); w.water_cells.merge(old)
	check(Terrain.water_pattern(w,Vector2i(43,23))==0,"pond interior uses open water")
	check(w.water_cells==old,"render test leaves authoritative water mask unchanged")
	if DisplayServer.get_name()!="headless":
		lab.player.position=lab.feet(Vector2i(43,23)); lab.hud_canvas.hide()
		await create_timer(0.30).timeout; await RenderingServer.frame_post_draw
		var im0=root.get_texture().get_image()
		check(im0.save_png(ProjectSettings.globalize_path("res://caterpie_pond_visual_0.png"))==OK,"actual pond frame 0 saved")
		await create_timer(0.30).timeout; await RenderingServer.frame_post_draw
		var im1=root.get_texture().get_image()
		check(im1.save_png(ProjectSettings.globalize_path("res://caterpie_pond_visual_1.png"))==OK,"actual pond frame 1 saved")
		check(im0.get_data()!=im1.get_data(),"rendered frames change with time")
	print("TERRAIN_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
