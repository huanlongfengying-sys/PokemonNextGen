extends "res://tools/qa_formal_ecology.gd"
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const OcclusionAudit=preload("res://tools/qa_ecology_render_occlusion.gd")
var occlusion_audit:=OcclusionAudit.new()
var max_cover_ratio:=0.0
var legal_cover_samples:=0
var visual_samples:=0
var density:=48
func start()->void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false; game.ecology_spatial_enabled=true
	root.add_child(game)
func contacts(w)->Dictionary:
	var bodies:Array=[]
	for a in w.animals.values():
		if not w.visible_body(a): continue
		bodies.append({"a":a,"p":Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))})
	var physical:=0; var projected:=0
	for i in range(bodies.size()):
		var a:Dictionary=bodies[i]
		for j in range(i):
			var b:Dictionary=bodies[j]
			if Space.overlaps(a.a,a.p,b.a,b.p): physical+=1
		var others:Array=[]
		for j in range(bodies.size()):
			if i==j: continue
			var b:Dictionary=bodies[j]
			others.append([b.p,b.p,b.p,Vector3.ZERO,Space.projection_body(b.a),false])
		if not Space.projection_permits(a.a,a.p,a.p,others): projected+=1
	return {"physical":physical,"projected":projected,"bodies":bodies.size()}
func visual_contacts()->int:
	if not is_instance_valid(game.ecology_view): return 0
	var sprites:Array=[]
	for uid in game.ecology_view.actors:
		var s:Sprite2D=game.ecology_view.actors[uid].get_node("Sprite")
		sprites.append(s)
	var result:Dictionary=occlusion_audit.audit(sprites)
	visual_samples+=1; max_cover_ratio=maxf(max_cover_ratio,float(result.worst))
	if result.pairs>0 and result.violations==0: legal_cover_samples+=1
	if result.violations>0 and not has_meta("first_overlap"):
		set_meta("first_overlap",true); print("VISUAL_OVER_50 ",game.ecology.minute," ",result.details)
	return int(result.violations)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty(): density=clampi(int(args[0]),48,80)
	start(); await process_frame
	var w=game.ecology
	check(w.spatial_motion_enabled and game.map_id==2033,"candidate on actual main scene, isolated save")
	var rec:Dictionary=game.get_map_data(2033)
	var road:=route_to(func(p):
		var target:Dictionary=game.edge_target(rec,p,4)
		return not target.is_empty() and target.map==game.ROAD_ID and p.x==0)
	check(follow(road) and game.request_step(4,false) and game.map_id==2076,"actual Pallet to Route 1")
	check(follow(route_to(func(p):return p==game.ROAD_GATE)) and game.interact(),"original grass entrance")
	check(game.ecology_view.world==w,"same registry in forest")
	# Stress fixture only: populate through the authoritative constructor,
	# initially at legally separated real cells. No completed activities,
	# artificial resource allocation or forced movement are inserted.
	for i in range(84): w.tick()
	var prototype:Dictionary={}
	for a in w.animals.values():
		if Profiles.flies(a): prototype=a.duplicate(); prototype.uid=""; prototype.attached=""; break
	if prototype.is_empty(): check(false,"adult prototype"); stop(); quit(1); return
	for y in range(7,40,2):
		for x in range(7,57,3):
			if w.animals.size()>=density: break
			var p:=Vector2i(x,y)
			if not Space.landing_clear(w,prototype,p): continue
			w.spawn("BUTTERFREE",p,"FEMALE" if w.animals.size()%2==0 else "MALE")
		if w.animals.size()>=density: break
	check(w.animals.size()==density,str(density)+" actual identities in stress fixture")
	# The 84 preparatory ticks were deliberately off-clock. Synchronize the
	# newly populated scene before measuring actual real-time interpolation.
	game.ecology_view.sync_actors(false)
	game.ecology_view.animate_actors(0.0)
	var initial:=contacts(w)
	print("DENSE_INITIAL ",JSON.stringify(initial))
	check(initial.physical==0 and initial.projected==0,"initial physical clearance and cumulative half-body planning budget")
	check(follow(route_to(func(p):return p.x>=10 and p.x<=16 and p.y>=10 and p.y<=14)),"walk into visible dense population")
	game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	var frames:Array[float]=[]; var max_physical:=0; var max_projection:=0; var max_visual:=0; var previous:=Time.get_ticks_usec()
	var sheet:=Image.create_empty(1440,640,false,Image.FORMAT_RGBA8)
	game.ecology_clock_enabled=true
	var start_minute:int=w.minute; var last_capture:=-1
	for i in range(2400):
		await process_frame
		var now:=Time.get_ticks_usec(); frames.append((now-previous)/1000.0); previous=now
		if i%4==0:
			var c:=contacts(w); max_physical=maxi(max_physical,c.physical); max_projection=maxi(max_projection,c.projected)
		if i%20==0: max_visual=maxi(max_visual,visual_contacts())
		var phase:=mini(5,int((w.minute-start_minute)/10))
		if phase>last_capture and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image(); im.resize(480,320,Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(im,Rect2i(0,0,480,320),Vector2i(phase%3*480,phase/3*320)); last_capture=phase
		if w.minute-start_minute>=60: break
	game.ecology_clock_enabled=false
	frames.sort()
	print("FORMAL_HALF_SPACE count=",w.animals.size()," minutes=",w.minute-start_minute," physical_max=",max_physical," projected_max=",max_projection," visual_over_half_max=",max_visual," alpha_cover_max=",max_cover_ratio," alpha_samples=",visual_samples," legal_cover_samples=",legal_cover_samples," median_ms_with_QA=",frames[frames.size()/2]," p95_ms_with_QA=",frames[int(frames.size()*0.95)])
	check(w.minute-start_minute>=60,"actual main clock advances concurrent autonomous stress")
	check(max_physical==0 and max_projection==0,"natural movement maintains physical and cumulative half-body planning clearance")
	check(max_visual==0 and visual_samples>0,"actual transformed atlas alpha silhouette cumulative cover at most half in samples")
	if DisplayServer.get_name()!="headless": check(sheet.save_png(ProjectSettings.globalize_path("res://formal_spatial_011_%d.png"%density))==OK,"unlabeled time-sampled formal GPU frame sequence")
	check(follow(route_to(func(p):return p.x==Model.SEAM_X-1 and not game.edge_target(game.get_map_data(game.map_id),p,6).is_empty())),"real walk to forest seam")
	var seam:Vector2i=game.cell
	check(game.request_step(6,false) and game.map_id==game.POND_ID and game.ecology==w,"actual east seam transition")
	check(game.request_step(4,false) and game.cell==seam and game.ecology==w,"actual return west")
	check(game.save_queue.drain(),"unified candidate save drained")
	var saved:Dictionary=game.snapshot()
	stop(); start(); await process_frame
	check(game.ecology.spatial_motion_enabled and norm(game.snapshot())==norm(saved),"candidate reload preserves exact registry")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_SPACE_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
