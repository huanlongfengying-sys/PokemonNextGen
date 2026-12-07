extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1; print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func capture(name:String)->void:
	await process_frame; await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://"+name+".png")==OK,"actual GPU "+name)
func run()->void:
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate(); root.add_child(g); await process_frame
	g.controls.hide(); g.size_picker.select(2)
	for mode in ["hop","roll"]:
		g.choose(0,mode,1); g.start_actual(); g.playing=false
		var w:Model=g.lab.world; var uid:String=g.preview_ids[0]; var a:Dictionary=w.animals[uid]; var n:Node2D=g.lab.actors[uid]
		var start:Vector2=n.position; var seen:=false; var max_height:=0.0; var max_displacement:=0.0; var max_rotation:=0.0; var legal:=true; var recorded:=false
		for i in range(1500):
			g.advance_visual(1.0/30.0)
			var p:=w.SpatialMotion.location(w,a,w.pos(a.cell),0,false)
			if n.position.distance_to(Vector2(p.x+16,p.y+32))>0.02 or absf(float(n.get_meta("physical_height",0))-p.z)>0.02: legal=false
			max_height=maxf(max_height,p.z); max_displacement=maxf(max_displacement,n.position.distance_to(start)); max_rotation=maxf(max_rotation,absf(float(n.get_node("Sprite").rotation)))
			if w.Motor.exercise_job(a): seen=true
			if not recorded and ((mode=="hop" and p.z>3.0) or (mode=="roll" and absf(float(n.get_node("Sprite").rotation))>1.0)):
				await capture("exercise_025_"+mode); recorded=true
			if not g.actual: break
		check(seen and legal and recorded and (max_height>3.0 if mode=="hop" else max_displacement>6.0 and max_rotation>1.0),mode+" real gallery motor matches every rendered sample")
		check(int(w.totals.get("exercise_completed",0))>=3 and int(w.totals.leisure_modes.get(mode,0))>=15 and a.leisure_id=="",mode+" actual activity settles after physical cycles")
		print("EXERCISE_GPU ",mode," height=",max_height," displacement=",max_displacement," rotation=",max_rotation," completed=",w.totals.get("exercise_completed",0))
	g.choose(0,"drink",1); g.start_actual(); g.playing=false
	var w:Model=g.lab.world; var uid:String=g.preview_ids[0]; var a:Dictionary=w.animals[uid]; var n:Node2D=g.lab.actors[uid]
	var has_receipt:=false; var contact_seen:=false; var max_line:=0.0; var initial:int=w.resources["water:pond"].stock
	for i in range(3600):
		g.advance_visual(0.05)
		var rec:Dictionary=n.get_meta("food_receipt",{})
		if rec.get("kind","")=="drink" and rec.data.has("contact"):
			has_receipt=true
			var line:Line2D=n.get_node("MouthContact")
			if line.visible:
				contact_seen=true; max_line=maxf(max_line,line.points[0].distance_to(line.points[-1])); await capture("exercise_025_water_contact"); break
	check(has_receipt and w.resources["water:pond"].stock<initial,"actual gallery drink uses measured contact receipt")
	check(contact_seen and max_line<=4.01,"actual GPU shows short mouth contact, not fake straw")
	print("CONTACT_GPU length=",max_line)
	g.free(); print("EXERCISE_CONTACT_GPU_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
