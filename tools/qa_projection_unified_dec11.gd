extends SceneTree
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Lab=preload("res://runtime/ecology/caterpie_lab.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures.append(label)
func reference(w,a:Dictionary,p:Vector3)->Array:
	var raw:=Vector2(p.x,p.y)
	var support:=H.display_elevation(H.sample(w,raw))
	var ground:=H.plane_project(w,raw)+H.view_anchor(w,Vector2(16,32))-Vector2(0,support)
	var elevation:=support+p.z
	var job:Dictionary=a.get("rt_space",{})
	if p.z>0.0 and not job.is_empty() and (job.get("air",false) or job.get("action","") in ["fly","hover"]):
		var route:Array=job.get("route",[]);var leg:int=job.get("leg",1);var prev:=leg+(1 if job.get("returning",false) else -1)
		if leg>=0 and leg<route.size() and prev>=0 and prev<route.size():
			var f:=Vector2(float(route[prev][0]),float(route[prev][1]));var t:=Vector2(float(route[leg][0]),float(route[leg][1]));var d:=t-f
			if d.length_squared()>=0.001:elevation=lerpf(H.display_elevation(H.sample(w,f)),H.display_elevation(H.sample(w,t)),clampf((raw-f).dot(d)/d.length_squared(),0.0,1.0))+p.z
	return [ground,elevation-support,elevation,raw]
func run():
	var w:=S.create_at_epoch("7,5",360*96)
	if w==null:quit(2);return
	var v:=Lab.new();v.world=w;var n:=Node2D.new();var uid:String=w.animals.keys()[0];n.set_meta("render_actor_uid",uid)
	var a:Dictionary=w.animals[uid];var had:bool=a.has("rt_space");var old:Variant=a.get("rt_space")
	var rng:=RandomNumberGenerator.new();rng.seed=112026
	var points:Array=[];var jobs:Array=[]
	for i in range(600):
		var p:=Vector2(rng.randf_range(32.0,float(w.map_width-2)*32.0),rng.randf_range(32.0,float(w.map_height-2)*32.0))
		var lift:=float(i%4)*25.0
		points.append(Vector3(p.x,p.y,lift))
		jobs.append({"air":true,"action":"fly","route":[[p.x-32,p.y-12],[p.x+48,p.y+24]],"leg":0 if i%2==0 else 1,"returning":i%2==0} if i%3!=0 else {})
	var mismatch:=0;var samples:=0;var old_us:=0;var new_us:=0
	for pose in [Vector2(0.0,1.0),Vector2(0.61,0.74),Vector2(2.12,0.35),Vector2(4.8,0.12)]:
		w.set_meta("presentation_continuous",true);w.set_meta("presentation_yaw",pose.x);w.set_meta("presentation_pitch",pose.y)
		for i in range(points.size()):
			a.rt_space=jobs[i];var p:Vector3=points[i]
			var t:=Time.get_ticks_usec()
			# Original caller made three samples of the same physical support.
			var ground:=H.project(w,Vector3(p.x,p.y,0));var h:=H.body_elevation(w,a,p);var support:=H.display_elevation(H.sample(w,Vector2(p.x,p.y)))
			var expected:Array=[ground,h-support,h,Vector2(p.x,p.y)]
			old_us+=Time.get_ticks_usec()-t;t=Time.get_ticks_usec()
			v.set_physical_sample(n,p)
			new_us+=Time.get_ticks_usec()-t
			var actual:Array=[n.position,n.get_meta("physical_height"),n.get_meta("render_elevation"),n.get_meta("render_world_point")]
			if actual!=expected or actual!=reference(w,a,p):mismatch+=1
			samples+=1
	if had:a.rt_space=old
	else:a.erase("rt_space")
	ck(samples==2400 and mismatch==0,"2400 sampled ground and air pose records identical")
	n.free();v.free()
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate();scene.save_enabled=false;scene.simulation_enabled=false
	root.add_child(scene);await process_frame
	var initial:Dictionary=scene.world.snapshot();var pos:Vector2=scene.player.position;var vis_errors:=0
	for step in range(16):
		scene.player.position=pos+Vector2(1600*sin(float(step)*0.6),1100*cos(float(step)*0.4))
		scene.camera.force_update_scroll()
		var area:Rect2=scene.camera_pixel_rect();var expected:Array=[]
		for actor in scene.world.animals.values():
			if scene.world.visible_body(actor) and scene.actor_visible(actor,area):expected.append(actor.uid)
		scene.refresh_actor_visibility()
		if scene.actors.size()!=expected.size():vis_errors+=1
		else:
			for id in expected:
				if not scene.actors.has(id):vis_errors+=1
	ck(vis_errors==0,"16 actual scene visibility changes preserve exact expected actor set")
	ck(scene.world.snapshot()==initial,"presentation leaves ecology snapshot unchanged")
	print("UNIFIED_PROJECTION_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"samples":samples,"mismatch":mismatch,"old_us":old_us,"new_us":new_us,"visibility_errors":vis_errors,"display":DisplayServer.get_name()}))
	root.remove_child(scene);scene.free();quit(0 if failures.is_empty() else 1)

