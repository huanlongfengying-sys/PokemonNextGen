extends "res://tools/qa_formal_ecology.gd"
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
func start()->void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=path; game.input_enabled=false
	game.ecology_clock_enabled=false; game.ecology_spatial_enabled=true
	root.add_child(game)
func run()->void:
	start(); await process_frame
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://branch_stuck_007.json"))
	var fixture:=Model.new(); fixture.spatial_motion_enabled=true
	if not fixture.restore(raw): check(false,"original checkpoint valid"); stop(); quit(1); return
	var tree:Dictionary=fixture.resources["tree:12"]; var ids:Array=tree.occupants.duplicate()
	check(ids.size()==2,"both original naturally trapped identities")
	var at:=fixture.pos(tree.cell); var view_cell:=Vector2i(-1,-1)
	for d in [Vector2i(0,5),Vector2i(0,-5),Vector2i(5,0),Vector2i(-2,4)]:
		var c:Vector2i=at+d
		if fixture.walkable(c) and fixture.region_id(c)==fixture.region_id(at): view_cell=c; break
	check(view_cell.x>=0,"legal normal-camera observation cell")
	if view_cell.x<0: stop(); quit(1); return
	check(game.apply_snapshot({"schema":2,"map":fixture.region_id(view_cell),"cell":fixture.xy(view_cell),"direction":8,"ecology":raw}),"actual main scene loads the unmodified natural checkpoint")
	await process_frame
	var w=game.ecology
	game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	check(ids.all(func(id):return game.ecology_view.actors.has(id)),"both original bodies visible")
	var before:Dictionary={}
	for id in ids:
		var a:Dictionary=w.animals[id]
		before[id]=Space.location(w,a,w.pos(a.cell),0,false)
	var sheet:=Image.create_empty(1440,640,false,Image.FORMAT_RGBA8)
	var first:int=w.minute
	var progress:Dictionary={}
	for id in ids: progress[id]=[]
	var captures:=0; var frames:=0
	var canvas:Transform2D=root.get_canvas_transform()
	var center:Vector2=canvas*game.ecology_view.feet(at)+Vector2(0,-75)
	var crop:=Rect2i(clampi(int(center.x)-240,0,480),clampi(int(center.y)-160,0,320),480,320)
	game.ecology_clock_enabled=true
	while w.minute==first and frames<600:
		await process_frame; frames+=1
		if captures==0 and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			sheet.blit_rect(root.get_texture().get_image().get_region(crop),Rect2i(0,0,480,320),Vector2i.ZERO)
			captures=1
	game.ecology_clock_enabled=false
	check(w.minute==first+5,"actual main clock advances exactly one step")
	for id in ids:
		var a:Dictionary=w.animals[id]
		var seg:Dictionary=w.space_segments.get(id,{})
		var dest:=Space.location(w,a,w.pos(a.cell),int(a.flight_level),Space.airborne(a))
		check(a.attached=="" and not seg.is_empty() and seg.from==before[id] and seg.to==dest,"real departure "+id)
	var start_time:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start_time<820:
		await process_frame
		for id in ids:
			var n:Node2D=game.ecology_view.actors[id]
			var v:=Vector3(n.position.x-16,n.position.y-32,float(n.get_meta("physical_height",0)))
			progress[id].append(v)
		if DisplayServer.get_name()!="headless" and captures<6 and Time.get_ticks_msec()-start_time>=(captures-1)*140:
			await RenderingServer.frame_post_draw
			sheet.blit_rect(root.get_texture().get_image().get_region(crop),Rect2i(0,0,480,320),Vector2i(captures%3*480,captures/3*320))
			captures+=1
	for id in ids:
		var segment:Dictionary=w.space_segments[id]; var vector:Vector3=segment.to-segment.from
		var good:=true; var between:=false
		for v in progress[id]:
			var fraction:float=clampf((v-segment.from).dot(vector)/vector.length_squared(),0,1)
			if v.distance_to(Vector3(segment.from).lerp(segment.to,fraction))>1.0: good=false
			if fraction>0.05 and fraction<0.95: between=true
		check(good and between,"visible intermediate frames follow committed sweep "+id)
	if DisplayServer.get_name()!="headless":
		check(captures==6 and sheet.save_png(ProjectSettings.globalize_path("res://formal_branch_008.png"))==OK,"actual normal-camera six-frame departure sequence")
	check(game.save_queue.drain(),"unified isolated branch state saved")
	var saved:Dictionary=game.snapshot(); stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(saved),"both departed actors restored without replay")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_BRANCH_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
