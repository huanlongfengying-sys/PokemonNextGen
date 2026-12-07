extends "res://tools/qa_formal_ecology.gd"
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Audit=preload("res://tools/qa_ecology_render_occlusion.gd")
var requested:=true
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.ecology_spatial_enabled=true; game.ecology_size_enabled=true; game.ecology_realtime_enabled=requested
	game.input_enabled=false; game.ecology_clock_enabled=false; root.add_child(game)
func setup_pair(w:Model)->Array:
	var probe:Dictionary={"uid":"qa_probe","species_id":"CATERPIE","is_egg":false,"size_value":1.0,"attached":""}
	var small:=probe.duplicate(); small.size_value=0.0
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=420; w.space_segments.clear()
	for dy in range(-5,6):
		for dx in range(-5,6):
			var p:Vector2i=game.cell+Vector2i(dx,dy); var q:=p+Vector2i.RIGHT
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,small,q) or not Space.landing_clear(w,small,q+Vector2i.RIGHT): continue
			var ids:Array=[]
			for item in [[p,1.0],[q,0.0]]:
				var uid:=w.spawn("CATERPIE",item[0],"FEMALE")
				if uid=="": break
				var a:Dictionary=w.animals[uid]; a.size_value=item[1]; a.activity="rest"; a.hunger=5.0; a.thirst=5.0; a.energy=98.0; a.stress=0.0; a.nature="JOLLY"; a.entertainment=40.0; a.social=25.0
				var unit=w.individual.unit(a); unit.learn_move("TACKLE",0); a.merge(unit.state,true); ids.append(uid)
			if ids.size()!=2:
				for uid in ids: w.animals.erase(uid)
				continue
			var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
			a.iv.SPEED=31; b.iv.SPEED=0
			a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
			return ids
	return []
func receipt_count(w:Model)->int: return int(w.totals.get("hit_serial",0))
func await_dash(w:Model,id:String)->bool:
	for i in range(600):
		await process_frame
		if not w.duels.has(id): return false
		var s:Dictionary=w.duels[id]
		if s.phase=="realtime" and s.rt.motors.values().any(func(m):return m.phase=="dash"): return true
	return false
func hashes()->Dictionary:
	var result:Dictionary={}
	for suffix in [".a",".b"]:
		if FileAccess.file_exists(path+suffix): result[suffix]=FileAccess.get_sha256(path+suffix)
	return result
func capture_crop(name:String,ids:Array)->void:
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image(); var center:=Vector2.ZERO
	for uid in ids: center+=game.ecology_view.actors[uid].global_position
	center/=ids.size(); var screen:=root.get_canvas_transform()*(center+Vector2(0,-12))
	var rect:=Rect2i(clampi(int(screen.x)-100,0,im.get_width()-200),clampi(int(screen.y)-80,0,im.get_height()-160),200,160)
	var crop:=im.get_region(rect); crop.resize(600,480,Image.INTERPOLATE_NEAREST)
	check(crop.save_png(ProjectSettings.globalize_path("res://"+name+".png"))==OK,"actual GPU capture "+name)
func run()->void:
	start(); await process_frame
	check(game.ecology.realtime_combat_enabled,"isolated formal main world chooses real-time candidate")
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"real original Route 1 gate enters shared ecology")
	var w:Model=game.ecology; var v=game.ecology_view; var ids:=setup_pair(w)
	check(ids.size()==2,"legal controlled extreme cohort in formal map")
	if ids.size()!=2: stop(); quit(1); return
	var venue_cell:=w.pos(w.animals[ids[0]].cell)
	if w.distance(venue_cell,game.cell)>5:
		check(follow(route_to(func(p):return w.distance(p,venue_cell)<=4 and w.distance(p,venue_cell)>=3)),"actual player moves into invitation range")
	v.sync_actors(false); v.hud_canvas.hide()
	game.camera.zoom=Vector2(3.0,3.0); game.camera.global_position=(Motor.point(w.animals[ids[0]])+Motor.point(w.animals[ids[1]]))*0.5+Vector2(16,16); game.camera.force_update_scroll()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	check(game.request_wild_spar(),"actual B interaction dispatches accepted tackle session")
	var id:=w.duel_of(ids[0]); game.ecology_clock_enabled=true
	var dash:=await await_dash(w,id); game.ecology_clock_enabled=false
	check(dash and receipt_count(w)==0,"actual frame loop reaches released dash before HP damage")
	if not dash: stop(); quit(1); return
	await process_frame
	var bars_ok:=true; var spent_visible:=false
	for uid in ids:
		var node:Node2D=v.actors[uid]; var bar:Line2D=node.get_node("StaminaFill"); var track:Line2D=node.get_node("StaminaTrack")
		var ratio:float=float(w.Realtime.Stamina.units(w.animals[uid]))/w.Realtime.Stamina.MAX
		if not track.visible or not bar.visible or bar.points.size()!=2 or absf(bar.points[0].distance_to(bar.points[1])-24.0*ratio)>0.01: bars_ok=false
		if ratio<1.0: spent_visible=true
	check(bars_ok and spent_visible,"actual world stamina bars reflect spent individual resource")
	await capture_crop("stamina_020_release",ids)
	var before:Dictionary=game.snapshot(); check(game._commit_autosave() and game.save_queue.drain(),"actual main journal stores mid-dash")
	stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(before) and game.ecology.duels.has(id),"formal reload preserves mid-dash motors, stamina and cooldown")
	w=game.ecology; v=game.ecology_view; v.hud_canvas.hide()
	game.camera.zoom=Vector2(3.0,3.0); game.camera.global_position=(Motor.point(w.animals[ids[0]])+Motor.point(w.animals[ids[1]]))*0.5+Vector2(16,16); game.camera.force_update_scroll()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	var positions:Dictionary={}; var moving_frames:=0; var align:=true; var samples:=0; var worst:=0.0; var audit:=Audit.new(); var hit_seen:=false; var captured_dash:=false; var captured_hit:=false
	for uid in ids: positions[uid]=Motor.point(w.animals[uid])
	game.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+60000
	while w.duels.has(id) and Time.get_ticks_msec()<deadline:
		await process_frame
		var sprites:Array=[]
		for uid in ids:
			if not v.actors.has(uid): align=false; continue
			var at:=Motor.point(w.animals[uid]); var node:Node2D=v.actors[uid]
			if node.position.distance_to(at+Vector2(16,32))>0.02: align=false
			if positions[uid].distance_to(at)>0.02: moving_frames+=1
			positions[uid]=at; sprites.append(node.get_node("Sprite"))
		if samples%4==0:
			var scan:Dictionary=audit.audit(sprites); worst=maxf(worst,float(scan.worst))
		samples+=1
		if not captured_dash and moving_frames>=6:
			captured_dash=true; await capture_crop("stamina_020_dash",ids)
		if not captured_hit and receipt_count(w)>0:
			captured_hit=true; hit_seen=true
			await capture_crop("stamina_020_contact",ids)
	game.ecology_clock_enabled=false
	print("FORMAL_REALTIME samples=",samples," moving_frames=",moving_frames," worst_alpha=",worst," hits=",receipt_count(w))
	check(align and moving_frames>10,"actual sprite anchors follow continuous authority each rendered frame")
	check(worst<=0.5 and hit_seen,"actual battle body samples obey half-body visibility and show real impact")
	check(not w.duels.has(id) and int(w.totals.get("spar_completed",0))==1,"real main frame loop completes nonlethal tackle bout")
	var final_state:Dictionary=game.snapshot(); check(game._commit_autosave() and game.save_queue.drain(),"final real-time world saved")
	var bytes:=hashes(); stop(); requested=false; start(); await process_frame
	check(game.autosave_suspended and not game._commit_autosave() and bytes==hashes(),"disabling real-time candidate refuses rollback without overwriting either journal")
	stop(); requested=true; start(); await process_frame
	check(not game.autosave_suspended and norm(game.snapshot())==norm(final_state),"re-enabled real-time world resumes exact saved HP, stamina, cooldown and positions")
	stop()
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate(); root.add_child(g); await process_frame
	g.size_picker.select(4); g.start_realtime_tackle(); check(g.actual and g.lab.world.realtime_combat_enabled,"gallery real tackle button enters same world authority")
	if g.actual:
		g.controls.hide(); var end:=Time.get_ticks_msec()+12000
		while g.actual and Time.get_ticks_msec()<end: await process_frame
		check(not g.actual and int(g.lab.world.totals.get("hit_serial",0))>0 and not g.lab.save_enabled,"gallery completes real collision bout without save writes")
		await capture("stamina_020_gallery")
	g.free()
	print("FORMAL_REALTIME_TACKLE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
