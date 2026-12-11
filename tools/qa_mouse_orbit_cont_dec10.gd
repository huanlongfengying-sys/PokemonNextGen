extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0;var fails:=0
func ck(ok:bool,label:String):
	checks+=1;fails+=int(not ok);print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.minute=720
	var entry:=Vector2i(-1,-1);var portal:=Vector2i(-1,-1);var best:=-1
	for c in w.caves.values():
		if c.kind!="mountain":continue
		var p:Vector2i=w.pos(c.portals[0].surface);var q:=p+Vector2i.DOWN
		var margin:=mini(mini(p.x,p.y),mini(w.map_width-1-p.x,w.map_height-1-p.y))
		if margin>best and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(p)==w.region_id(q):entry=q;portal=p;best=margin
	if entry.x<0:quit(1);return
	g.ecology=w;g.region_active="4,3"
	ck(g.load_map(w.region_id(entry),entry,8),"real volcanic mountain")
	g.refresh_climate_visual();g.climate_ambient.color=Color.WHITE
	for i in range(3):await process_frame
	var before:Dictionary=w.snapshot()
	g.input_enabled=true;g.orbit_capture(true)
	var v=g.ecology_view;var mesh=v.orbit_mesh
	ck(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and H.continuous_view(w),"captured mouse enters continuous projection")
	if not is_instance_valid(mesh):quit(1);return
	ck(mesh.chunks.size()>0 and not v.get_node("Terrain").visible and mesh.triangles>0,"GPU mesh uses existing loaded tiles instead of flat view")
	var joined:=0;var cliffs:=0;var seam_ok:=true
	for y in range(entry.y-12,entry.y+13):
		for x in range(entry.x-12,entry.x+13):
			var p:=Vector2i(x,y)
			if not w.inside(p):continue
			for d in [Vector2i.RIGHT,Vector2i.DOWN]:
				if not w.inside(p+d):continue
				var a:=H.visual_profile(w,p);var b:=H.visual_profile(w,p+d);var edge:=H.face_indices(d);var other:=H.face_indices(-d)
				if absf(a[0]-b[0])<=H.MAX_WALK_RISE:
					for k in range(3):seam_ok=seam_ok and is_equal_approx(a[edge[k]],b[other[2-k]])
					if a[0]!=b[0]:joined+=1
				else:
					seam_ok=seam_ok and not is_equal_approx(a[edge[1]],b[other[1]]);cliffs+=1
	ck(seam_ok and joined>0 and cliffs>0,"walkable slopes share exact seams, true cliffs stay separated (%d slopes, %d cliffs)"%[joined,cliffs])
	var peak:=0;var total:=0;var initial_rebuild:int=mesh.rebuild_count;var initial_written:int=v.terrain_cells_written
	for i in range(8):
		var angle:=float(i)*TAU/8.0+0.13
		var t:=Time.get_ticks_usec();ck(g.orbit_set_pose(angle,1.0),"arbitrary yaw "+str(i));var elapsed:=Time.get_ticks_usec()-t;peak=maxi(peak,elapsed);total+=elapsed
		await process_frame;await process_frame
		var center:Vector2=g.player.get_global_transform_with_canvas().origin
		ck(center.distance_to(root.get_visible_rect().size/2.0)<1.0,"player centered "+str(i))
		var at:=H.project_cell(w,entry,Vector2(16,16));var picked:=H.pick(w,at)
		ck(w.inside(picked) and H.height(w,picked)>=H.height(w,entry),"projected pointer picks actual support "+str(i))
		var on:=0;var off:=0
		for node in mesh.faces:
			if node.visible:on+=1
			else:off+=1
		ck(on>0 and off>0,"only front-facing real cliffs drawn "+str(i))
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image();ck(im.save_png("res://qa_reports/mouse_cont_"+str(i)+"_dec10.png")==OK,"GPU image "+str(i))
		var lit:=0
		for y in range(110,510,10):
			for x in range(220,940,10):
				if im.get_pixel(x,y).get_luminance()>0.05:lit+=1
		ck(lit>1700,"terrain covers viewport "+str(i))
	ck(mesh.rebuild_count==initial_rebuild and v.terrain_cells_written==initial_written,"rotation updates shader without rewriting any terrain")
	var old:float=g.orbit_yaw;var e:=InputEventMouseMotion.new();e.relative=Vector2(3,30);g._input(e);g.orbit_flush_input()
	ck(absf(g.orbit_yaw-old)>0.001 and absf(g.orbit_yaw-old)<0.1 and g.orbit_pitch<1.0,"tiny mouse motion rotates continuously and changes pitch")
	await process_frame;await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://qa_reports/mouse_cont_pitch_dec10.png")
	ck(w.snapshot()==before,"view changes leave actual world snapshot identical")
	var m:=InputEventMouseButton.new();m.button_index=MOUSE_BUTTON_MIDDLE;m.pressed=true;g._input(m)
	ck(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"restore pointer for existing right-click actions")
	ck(g.load_map(w.region_id(portal),portal,8) and g.mountain_portal(),"actual cave entrance works at arbitrary orientation")
	var cave_cell:Vector2i=g.cell
	ck(g.orbit_set_pose(1.27,0.79),"arbitrary orbit works inside actual cave")
	await process_frame;await process_frame
	ck(g.player.get_global_transform_with_canvas().origin.distance_to(root.get_visible_rect().size/2.0)<1.0,"cave player centered")
	var cave_center:Vector2=H.cave_transform(w)*(Vector2(cave_cell)*32.0+Vector2(16,16))
	ck(g.orbit_pick(cave_center)==cave_cell,"rotated cave mouse picks actual cell")
	await RenderingServer.frame_post_draw
	ck(root.get_texture().get_image().save_png("res://qa_reports/mouse_cont_cave_dec10.png")==OK,"actual rotated cave screenshot")
	ck(g.mountain_portal() and H.continuous_view(w) and absf(H.view_yaw(w)-g.orbit_yaw)<0.001,"surface orbit restored after exiting cave")
	print("CONT_ORBIT_RESULT ",checks-fails,"/",checks," avg_pose_us=",total/8," peak_pose_us=",peak," chunks=",mesh.chunks.size() if is_instance_valid(mesh) else -1," initial_rebuilds=",initial_rebuild)
	root.remove_child(g);g.free();quit(int(fails>0))
