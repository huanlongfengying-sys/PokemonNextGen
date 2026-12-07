extends "res://tools/qa_ecology_spatial_competition.gd"
const Audit=preload("res://tools/qa_ecology_render_occlusion.gd")
func visual_case(mode:String)->void:
	var w:=fixture("BUTTERFREE"); var ids:=w.animals.keys(); ids.sort()
	var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	var session_id:=""
	if mode=="spar":
		check(Combat.start(w,a.uid,b.uid),"visual spar accepted through real combat owner")
		session_id=w.duel_of(a.uid)
	else:
		check(Leisure.start(w,a,mode),mode+" visual invitation")
		if a.leisure_id=="": return
		session_id=a.leisure_id
		check(Leisure.join(w,w.activities[session_id],b,"performer",Leisure.slot_for(w,w.activities[session_id],b)),mode+" visual peer joins")
	if session_id=="": return
	var view=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	view.world=w; view.save_enabled=false; view.simulation_enabled=false
	root.add_child(view); await process_frame
	view.hud_canvas.hide(); view.player.hide(); view.set_process_unhandled_key_input(false)
	view.seconds_per_tick=0.40
	var sheet:=Image.create_empty(1440,720,false,Image.FORMAT_RGBA8)
	var audit:=Audit.new(); var seen:Dictionary={}; var captures:=0; var max_cover:=0.0; var violations:=0
	var phases:Dictionary={}; var completed:=false; var trail_samples:=0; var samples:=0
	var captured_images:Array[Image]=[]
	for t in range(36):
		w.tick(); view.sync_actors()
		var pa:=Games.body_location(w,a); var pb:=Games.body_location(w,b)
		view.player.position=Vector2((pa.x+pb.x)*0.5+16,(pa.y+pb.y-pa.z-pb.z)*0.5+32)
		var phase:String=w.duels.get(session_id,{}).get("phase","done") if mode=="spar" else w.activities.get(session_id,{}).get("game",{}).get("phase","done")
		phases[phase]=true; seen[a.activity]=true; seen[b.activity]=true
		for f in range(3):
			await create_timer(0.14).timeout
			var result:Dictionary=audit.audit([view.actors[a.uid].get_node("Sprite"),view.actors[b.uid].get_node("Sprite")])
			max_cover=maxf(max_cover,float(result.worst)); violations=maxi(violations,int(result.violations))
			samples+=1
			if view.actors[a.uid].get_node("CompetitiveTrailA").visible or view.actors[b.uid].get_node("CompetitiveTrailA").visible: trail_samples+=1
			if captures<6 and (t%2==0 or phase=="done" or t<3) and f==1:
				await RenderingServer.frame_post_draw
				var im:=root.get_texture().get_image()
				# Actual gameplay camera crop; no sprites composited or resized in-world.
				var sa:Sprite2D=view.actors[a.uid].get_node("Sprite"); var sb:Sprite2D=view.actors[b.uid].get_node("Sprite")
				var focus:Vector2=root.get_canvas_transform()*((sa.global_position+sb.global_position)*0.5+Vector2(0,-18))
				var region:=Rect2i(clampi(int(focus.x)-240,0,maxi(0,im.get_width()-480)),clampi(int(focus.y)-180,0,maxi(0,im.get_height()-360)),mini(480,im.get_width()),mini(360,im.get_height()))
				var tile:=im.get_region(region); tile.resize(480,360,Image.INTERPOLATE_NEAREST)
				captured_images.append(tile); captures+=1
		if phase=="done":
			completed=int(w.totals.get("spar_completed",0))>0 if mode=="spar" else int(w.totals.get("games_completed",{}).get(mode,0))>0
			break
	print("VISUAL_SPATIAL_COMPETITION ",mode," complete=",completed," phases=",phases.keys()," actions=",seen.keys()," cover=",max_cover," violations=",violations," frames=",captures," trail_samples=",trail_samples," samples=",samples)
	check(completed,mode+" actual world clock completes competitive activity")
	check(violations==0,mode+" sampled actual transformed opaque silhouettes at most half")
	check(seen.has("chase") if mode=="chase" else seen.has("race_fly") if mode=="race" else int(w.totals.get("battle_serial",0))>0,mode+" actual action observed")
	check(trail_samples>0 if mode in ["chase","race"] else trail_samples==0,mode+" actual move-only wake feedback")
	if captures>0:
		sheet=Image.create_empty(1440,ceili(captures/3.0)*360,false,Image.FORMAT_RGBA8)
		for i in range(captures): sheet.blit_rect(captured_images[i],Rect2i(0,0,480,360),Vector2i(i%3*480,i/3*360))
	check(captures>0 and sheet.save_png(ProjectSettings.globalize_path("res://competition_012_"+mode+"_actual.png"))==OK,mode+" actual GPU sequence")
	root.remove_child(view); view.free(); await process_frame
func run()->void:
	if DisplayServer.get_name()=="headless": quit(2); return
	await visual_case("chase")
	await visual_case("race")
	await visual_case("spar")
	print("SPATIAL_COMPETITION_VISUAL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
