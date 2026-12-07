extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Animator=preload("res://runtime/presentation/ecology_readable_animator.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Gallery=preload("res://runtime/ecology/ecology_gallery.gd")
var checks:=0
var failed:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var w:=Model.new(); w.setup(); w.animals.clear()
	var uid:=w.spawn("CATERPIE",Vector2i(12,35),"FEMALE")
	var a:Dictionary=w.animals[uid]; a.activity="crawl"
	var animator:=Animator.new(); animator.particles_enabled=false; animator.sounds_enabled=false
	var node:=animator.make(a); root.add_child(node); node.set_meta("physical_motion",true); node.set_meta("physical_height",0.0)
	var s:Sprite2D=node.get_node("Sprite"); var m:ShaderMaterial=s.material
	for q in [0.0,0.5,1.0]:
		a.size_value=q
		for d in [2,4,6,8]:
			a.direction=d; node.set_meta("gait_phase",0.0); node.set_meta("gait_last_point",Vector3(node.position.x,node.position.y,0))
			var dir:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}[d]
			var phases:=[]; var legal:=true
			for i in range(12):
				node.position+=dir*0.37; animator.update(node,a,1.0/60.0,1.0,true)
				phases.append(node.get_meta("gait_phase"))
				if s.frame_coords.y!=d/2-1 or s.position.length()>0.001 or absf(s.rotation)>0.001 or not s.scale.is_equal_approx(Vector2.ONE*0.55*Body.Profiles.Size.scale(a)) or float(m.get_shader_parameter("amplitude"))!=0.0: legal=false
			check(legal and phases[0]!=phases[-1] and float(m.get_shader_parameter("facing_sign"))==(-1.0 if d==4 else 1.0),"size %s direction %d travel-driven original frames, no bob or wave"%[q,d])
			var before:float=node.get_meta("gait_phase")
			for i in range(30): animator.update(node,a,1.0/60.0,1.0,true)
			check(node.get_meta("gait_phase")==before and s.frame_coords.x==0 and float(m.get_shader_parameter("crawl_arch"))==0 and float(m.get_shader_parameter("crawl_compress"))==0,"blocked motion settles without in-place wriggle")
	node.free()
	var gallery=load("res://runtime/ecology/ecology_gallery.tscn").instantiate(); root.add_child(gallery); await process_frame
	gallery.playing=false; gallery.choose(0,"crawl",1); gallery.playing=false
	var id:String=gallery.preview_ids[0]; var n:Node2D=gallery.lab.actors[id]
	for d in range(4):
		gallery.direction_picker.select(d); gallery.apply_preview_direction(); gallery.advance_visual(0.15)
		check(n.get_node("Sprite").frame_coords.y==d,"gallery direction selector %d"%d)
	var age:float=n.get_meta("action_age"); gallery.playback=0.25; gallery.advance_visual(0.2)
	check(is_equal_approx(float(n.get_meta("action_age"))-age,0.05),"quarter speed advances preview exactly 0.05s")
	age=n.get_meta("action_age"); gallery.playback=4.0; gallery.advance_visual(0.2)
	check(is_equal_approx(float(n.get_meta("action_age"))-age,0.8),"four times speed advances preview exactly 0.8s")
	if DisplayServer.get_name()!="headless":
		gallery.playback=1.0; gallery.direction_picker.select(2); gallery.apply_preview_direction(); gallery.advance_visual(0.25)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://gait_023_gallery.png")
	gallery.free(); print("DIRECTIONAL_GAIT_QA ",checks," failures=",failed); quit(0 if failed==0 else 1)
