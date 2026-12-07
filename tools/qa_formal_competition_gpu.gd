extends "res://tools/qa_ecology_competition.gd"
const OUT="res://.motion-unification/competition-accept-20261206/"
func capture(name:String)->bool:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(OUT+name+".png")==OK
func run()->void:
	if DisplayServer.get_name()=="headless": quit(2); return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false; game.input_enabled=false
	root.add_child(game); await process_frame
	var w:Model=game.ecology
	check(w.initialized and preload("res://tools/qa_formal_founder_policy.gd").valid(w),"actual formal main scene")
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=480
	var at:=point(w)
	var a:=add(w,"SCYTHER",at); var b:=add(w,"PINSIR",at+Vector2i(1,1))
	if a.is_empty() or b.is_empty(): game.free(); quit(1); return
	check(game.load_map(Model.region_id(at),at+Vector2i.DOWN*6,2),"actual formal camera on contest terrain")
	await process_frame
	var view=game.ecology_view
	view.hud_canvas.hide()
	var warned:=false; var hit_seen:=false; var settled:=false
	var origin:=Motor.point(a)
	# Actual biology scheduler, native fixed movement and view. Never
	# call start_competition or resolve from the fixture.
	for tick_index in range(4800):
		w.advance_realtime(Motor.DT)
		if w.rt_subtick==0:
			print("GPU_STEP ",w.minute," ",a.cell,"/",b.cell," ",a.activity,"/",b.activity," energy=",a.energy,"/",b.energy," needs=",a.hunger,"/",b.hunger," defense=",a.get("defense",{}),"/",b.get("defense",{}))
		if tick_index%8==0 or w.minute%5==0 and w.rt_subtick==0:
			view.sync_actors(false); view.sync_realtime_actors(); view.animate_actors(Motor.DT)
			await process_frame
		if not warned and not event_rows(w,"competition_warning").is_empty():
			view.sync_actors(false); view.sync_realtime_actors(); view.animate_actors(Motor.DT)
			warned=true
			check(await capture("competition-warning"),"GPU real warning frame")
		if not hit_seen and not hits(w).is_empty():
			view.sync_actors(false); view.sync_realtime_actors(); view.animate_actors(Motor.DT)
			hit_seen=true
			check(await capture("competition-hit"),"GPU actual paid hit frame")
		if not event_rows(w,"competition_ended").is_empty():
			settled=true; break
	check(warned and hit_seen and settled,"actual warning, collision, damage and settlement")
	print("GPU_TRACE ",w.minute," ",w.rt_subtick," pos=",a.cell,"/",b.cell," activities=",a.activity,"/",b.activity," events=",w.events.filter(func(e):return e.kind in ["competition_warning","competition_started","competition_ended","competition_yielded","rt_move_released","battle_action","hit"]))
	check(Motor.point(a).distance_to(origin)>1.0,"actual reposition in formal scene")
	game.free(); await process_frame
	print("FORMAL_COMPETITION_GPU ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
