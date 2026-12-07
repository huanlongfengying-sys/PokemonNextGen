extends SceneTree
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run_round(g,kind:String,index:int,count:int)->void:
	if kind=="chase": g.choose_game(index,kind,count)
	else: g.choose(index,kind,count)
	g.start_actual()
	g.controls.hide()
	g.playing=false
	g.playback=1.0
	var a:Dictionary=g.lab.world.animals[g.preview_ids[0]]
	var session:String=a.leisure_id
	check(g.actual and g.lab.world.activities.has(session),kind+" gallery starts a real session")
	if not g.lab.world.activities.has(session): return
	var s:Dictionary=g.lab.world.activities[session]
	check(s.members.size()>=2,kind+" multiple actual participants")
	var seen:Dictionary={}; var captured:=0
	for t in range(40):
		if not g.lab.world.activities.has(session): break
		# Step the same world and animate its actual outcome over real frames.
		g.advance_visual(0.8)
		for f in range(4):
			g.lab.animate_actors(0.075)
			await create_timer(0.075).timeout
		var active:String=a.activity
		if not seen.has(active):
			seen[active]=true
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				var im:=root.get_texture().get_image()
				if im!=null and im.save_png(ProjectSettings.globalize_path("res://game_gallery_"+kind+"_"+str(index)+"_"+str(captured)+".png"))==OK: captured+=1
	check(g.lab.world.totals.get("games_completed",{}).get(kind,0)>0,kind+" live gallery round finishes via world tick")
	check(seen.has("game_search") if kind=="hide_seek" else seen.has("chase") if kind=="chase" else seen.has("race_fly" if index==2 else "race_run"),kind+" corresponding action observed")
	print("GAME_GALLERY ",kind," species=",index," stages=",seen.keys()," captures=",captured)
func run()->void:
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate(); root.add_child(g); await process_frame
	await run_round(g,"hide_seek",0,3)
	await run_round(g,"race",0,3)
	await run_round(g,"race",2,2)
	await run_round(g,"chase",0,2)
	await run_round(g,"chase",2,2)
	print("GAME_GALLERY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
