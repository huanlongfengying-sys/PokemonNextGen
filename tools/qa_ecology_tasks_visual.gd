extends SceneTree
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Tasks=preload("res://runtime/ecology/ecology_activity_tasks.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func sheet(g,mode:String,species:int,count:int)->void:
	g.choose(species,mode,count); g.start_actual(); g.controls.hide()
	g.playing=false; g.playback=1.0
	var a:Dictionary=g.lab.world.animals[g.preview_ids[0]]
	var session:String=a.leisure_id
	check(g.actual and g.lab.world.activities.has(session),mode+" actual gallery start")
	if not g.lab.world.activities.has(session): return
	var capture:=Image.create_empty(1440,960,false,Image.FORMAT_RGBA8)
	var stages:Dictionary={}; var pictures:=0
	var first:=true
	for tick in range(34):
		if not g.lab.world.activities.has(session): break
		g.advance_visual(0.8)
		for f in range(4):
			g.lab.animate_actors(0.10)
			await create_timer(0.10).timeout
			var stage:String=a.activity
			var key:=stage+":"+str(f)
			if key in stages or stage in ["rest","seek_play","fly","game_ready"] and not first: continue
			stages[key]=true; first=false
			if pictures>=9 or (f!=0 and f!=2): continue
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			# Frame every actual participant, not a fixed center crop that
			# accidentally cuts off winged performers or their partners.
			var bounds:=Rect2(); var found:=false
			for uid in g.preview_ids:
				if not g.lab.actors.has(uid): continue
				var node:Node2D=g.lab.actors[uid]
				var pt:Vector2=root.get_canvas_transform()*node.global_position
				if not found: bounds=Rect2(pt,Vector2.ZERO); found=true
				else: bounds=bounds.expand(pt)
			var center:=bounds.get_center() if found else Vector2(im.get_size())*0.5
			var width:=clampi(ceili(maxf(480.0,maxf(bounds.size.x+180.0,(bounds.size.y+180.0)*1.5))),480,960)
			var height:=mini(640,roundi(width/1.5))
			var crop:=Rect2i(clampi(roundi(center.x-width*0.5),0,im.get_width()-width),clampi(roundi(center.y-height*0.5-20),0,im.get_height()-height),width,height)
			var panel:=im.get_region(crop); panel.resize(480,320,Image.INTERPOLATE_NEAREST)
			capture.blit_rect(panel,Rect2i(0,0,480,320),Vector2i((pictures%3)*480,(pictures/3)*320)); pictures+=1
	check(g.lab.world.totals.get("tasks_completed",{}).get(mode,0)>0,mode+" real completed activity")
	check(pictures>=3 and capture.save_png(ProjectSettings.globalize_path("res://task_visual_"+mode+".png"))==OK,mode+" timed unlabeled GPU sequence")
	print("TASK_VISUAL ",mode," stages=",stages.keys()," samples=",pictures)
func run()->void:
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate()
	root.add_child(g); await process_frame
	await sheet(g,"leaf_toss",0,1)
	await sheet(g,"leaf_pass",0,2)
	await sheet(g,"formation_flight",2,3)
	await sheet(g,"call_response",2,2)
	await sheet(g,"splash_game",0,2)
	print("TASK_VISUAL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
