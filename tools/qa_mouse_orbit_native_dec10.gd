extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
var checks:=0;var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1;failures+=int(not ok);print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	w.minute=720;g.refresh_climate_visual()
	ck(g.native_avatar.active(),"production native avatar active without fixture")
	if not g.native_avatar.active():quit(1);return
	var a:Dictionary=g.native_avatar.body(g);var start:Vector2i=g.cell;var direction:=0
	for d in g.STEPS:
		var p:Vector2i=start+g.STEPS[d]
		if w.inside(p) and w.walkable(p) and w.region_id(start)==w.region_id(p) and H.edge_allowed(w,start,p) and w.SpatialMotion.player_clear(w,start,p):direction=d;break
	ck(direction!=0,"native player has legal movement lane")
	if direction==0:quit(1);return
	g.input_enabled=true;g.orbit_capture(true)
	var mesh=g.ecology_view.orbit_mesh
	ck(g.ecology_view.render_region==Rect2i(0,0,w.map_width,w.map_height),"full active world visible across internal map seam")
	var initial:int=mesh.rebuild_count;var before:Dictionary=w.snapshot()
	var times:Array[float]=[];var max_center:=0.0
	for i in range(90):
		var t:=Time.get_ticks_usec()
		g.orbit_set_pose(float(i)*TAU/90.0,0.85+0.14*sin(float(i)*TAU/90.0))
		await process_frame
		max_center=maxf(max_center,g.player.get_global_transform_with_canvas().origin.distance_to(root.get_visible_rect().size*0.5))
		times.append(float(Time.get_ticks_usec()-t)/1000.0)
	ck(max_center<1.0,"native player fixed center during 90-frame orbit")
	ck(w.snapshot()==before,"native player's canonical world unchanged by view")
	ck(mesh.rebuild_count==initial,"no terrain mesh rebuild during rotation")
	times.sort();print("ORBIT_GPU_FRAME p50_ms=",times[45]," p95_ms=",times[85]," max_ms=",times.back())
	g.orbit_set_pose(PI*0.5,0.85)
	var screen_dir:=0
	for d in g.STEPS:
		if g.orbit_direction(d)==direction:screen_dir=d;break
	ck(screen_dir!=0,"screen-relative movement maps to legal world direction")
	var target:Vector2i=start+g.STEPS[direction]
	ck(g.request_step(g.orbit_direction(screen_dir)),"actual native movement command under rotated view")
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+9000;var frames:=0;var moving_error:=0.0
	while g.busy and Time.get_ticks_msec()<deadline:
		g.orbit_set_pose(PI*0.5+float(frames)*0.025,0.85)
		await process_frame;frames+=1
		moving_error=maxf(moving_error,g.player.get_global_transform_with_canvas().origin.distance_to(root.get_visible_rect().size*0.5))
	g.ecology_clock_enabled=false
	ck(not g.busy and g.cell==target and w.pos(a.cell)==target,"rotating during actual motor movement reaches correct cell")
	ck(frames>0 and moving_error<1.0,"camera follows actual moving native body")
	ck(g.player.position.distance_to(H.project(w,w.Motor.point3(w,a)))<0.1,"camera position equals projected actual native body")
	await RenderingServer.frame_post_draw
	ck(root.get_texture().get_image().save_png("res://qa_reports/mouse_orbit_native_dec10.png")==OK,"native gameplay GPU capture")
	print("NATIVE_ORBIT_RESULT ",checks-failures,"/",checks," moving_frames=",frames," max_center_error=",maxf(max_center,moving_error))
	root.remove_child(g);g.free();quit(int(failures>0))
