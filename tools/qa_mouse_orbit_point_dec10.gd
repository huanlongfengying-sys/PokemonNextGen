extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
var checks:=0;var fails:=0
func ck(ok:bool,label:String)->void:
	checks+=1;fails+=int(not ok);print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run():
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;w.minute=720
	var a:Dictionary=g.native_avatar.body(g);var start:Vector2=w.Motor.point(a)
	var heading:=Vector2.ZERO
	for i in range(16):
		var d:=Vector2.RIGHT.rotated(float(i)*TAU/16.0+0.17);var goal:=start+d*16.0;var q:=H.cell(goal)
		if not w.inside(q) or not w.Entities.surface_passable(w,a,q) or not w.Motor.clear(w,a,start,goal):continue
		if not H.edge_allowed(w,g.cell,q):continue
		if w.distance(g.cell,q)>1:continue
		heading=d;break
	ck(heading!=Vector2.ZERO,"legal non-cardinal real motor route")
	if heading==Vector2.ZERO:quit(1);return
	g.input_enabled=true;g.orbit_capture(true);g.orbit_set_pose(heading.angle()*-1.0+PI/2.0,0.83)
	var energy:float=a.energy
	ck(g.orbit_walk(Vector2.DOWN),"screen down submits actual arbitrary world vector")
	if not a.get("rt_walk",{}).has("point_goal"):quit(1);return
	var expected:Vector2=w.Motor.unpack(a.rt_walk.point_goal)
	ck(expected.distance_to(start+heading*16.0)<0.001,"inverse view maps exact unquantized heading")
	ck(w.Motor.valid_walk(w,a),"native job validator accepts exact point")
	g.set_ecology_speed(1.0);g.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+9000;var frames:=0;var error:=0.0
	while g.busy and Time.get_ticks_msec()<deadline:
		g.orbit_set_pose(g.orbit_yaw+0.012,0.83);await process_frame;frames+=1
		error=maxf(error,g.player.get_global_transform_with_canvas().origin.distance_to(root.get_visible_rect().size*0.5))
	g.ecology_clock_enabled=false
	ck(not g.busy and w.Motor.point(a).distance_to(expected)<0.001,"paid native movement arrives at subcell destination without snapping")
	ck(a.energy<energy and w.Motor.valid_position(w,a),"real exertion and canonical cell ownership")
	ck(frames>0 and error<0.01,"camera centered during movement and yaw")
	while w.biology_pending():w.advance_biology(0)
	var saved:Dictionary=g.snapshot()
	var uid:String=a.uid
	ck(g.apply_snapshot(saved) and g.ecology.animals.has(uid) and g.ecology.Motor.point(g.ecology.animals[uid]).distance_to(expected)<0.001,"formal snapshot restores exact subcell position")
	print("POINT_ORBIT_RESULT ",checks-fails,"/",checks," frames=",frames," error=",error)
	root.remove_child(g);g.free();quit(int(fails>0))
