extends "res://tools/qa_formal_ecology.gd"
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var requested:=true
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	game.ecology_spatial_enabled=true; game.ecology_size_enabled=true; game.ecology_realtime_enabled=true; game.ecology_continuous_ground_enabled=true; game.ecology_continuous_space_enabled=requested
	root.add_child(game)
func pos3(w:Model,a:Dictionary)->Vector3:
	return Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
func specimen(w:Model,species:String,p:Vector2i)->Dictionary:
	var uid:=w.spawn(species,p,"FEMALE",false,[],true)
	if uid=="": return {}
	var a:Dictionary=w.animals[uid]; a.size_value=0.5; a.hunger=0; a.thirst=0; a.energy=98; a.hp=Vitals.maximum(a); a.hp_residual=0.0; a.iv.SPEED=31; a.ev.SPEED=252; a.nature="JOLLY"; a.activity="rest"
	return a
func sample_route(w:Model,a:Dictionary,threshold:float,timeout:float,vertical:bool=false)->bool:
	var initial:=pos3(w,a); var last:=initial; var moved:=0; var legal:=true; var deadline:=Time.get_ticks_msec()+int(timeout*1000)
	game.ecology_clock_enabled=true
	while a.has("rt_space") and Time.get_ticks_msec()<deadline:
		await process_frame
		var p:=pos3(w,a); var view=game.ecology_view
		if "--follow-camera" in OS.get_cmdline_user_args():game.camera.zoom=Vector2(2.6,2.6); game.camera.global_position=Vector2(p.x+16,p.y+12-p.z*0.65); game.camera.force_update_scroll()
		if not view.actors.has(a.uid): legal=false
		else:
			var node:Node2D=view.actors[a.uid]
			if node.position.distance_to(Vector2(p.x+16,p.y+32))>0.02 or absf(float(node.get_meta("physical_height",-1))-p.z)>0.02: legal=false
		if p.distance_to(last)>0.001: moved+=1
		last=p
		if threshold>0 and (absf(p.z-initial.z) if vertical else p.distance_to(initial))>=threshold: break
	game.ecology_clock_enabled=false
	print("FORMAL_SPACE_SAMPLE ",a.species_id," moved=",moved," begin=",initial," end=",last," pending=",a.has("rt_space")," legal=",legal)
	return legal and moved>2 and ((absf(last.z-initial.z) if vertical else last.distance_to(initial))>=threshold if threshold>0 else not a.has("rt_space"))
func hashes()->Dictionary:
	var out:Dictionary={}
	for suffix in [".a",".b"]:
		if FileAccess.file_exists(path+suffix): out[suffix]=FileAccess.get_sha256(path+suffix)
	return out
func run()->void:
	start(); await process_frame
	check(game.ecology.continuous_space_enabled and game.ecology.realtime_clock_steps()==480,"isolated candidate uses shared physical clock")
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"real Route 1 entrance")
	var w:Model=game.ecology; var view=game.ecology_view
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	var a:Dictionary={}; var tree:Dictionary={}; var p:Vector2i
	var probe:Dictionary={"uid":"probe","species_id":"CATERPIE","size_value":0.5,"is_egg":false,"attached":"","level":1,"reserve":0,"leaf_eaten":0}
	var sorted:Array=w.resources.values(); sorted.sort_custom(func(x,y):return w.distance(w.pos(x.cell),game.cell)<w.distance(w.pos(y.cell),game.cell))
	for r in sorted:
		if r.kind!="tree" or w.distance(w.pos(r.cell),game.cell)>9: continue
		for q in w.available_cells(r,false):
			if not Space.landing_clear(w,probe,q) or not Space.branch_approach_available(w,probe,r,q): continue
			a=specimen(w,"CATERPIE",q)
			if not a.is_empty() and Space.branch_choice(w,a,r)>=0: tree=r; p=q; break
			if not a.is_empty(): w.animals.erase(a.uid); a={}
		if not tree.is_empty(): break
	check(not tree.is_empty(),"real nearby climb route")
	if tree.is_empty(): stop(); quit(1); return
	if w.distance(p,game.cell)>5: check(follow(route_to(func(c):return w.distance(c,p)<=4 and w.distance(c,p)>=3)),"player approaches actual tree")
	var uid:String=a.uid; var tree_id:String=tree.id
	check(not w.attach(a,tree_id) and a.has("rt_space"),"ordinary attachment queues physical ascent")
	view.sync_actors(false); view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	check(await sample_route(w,a,12.0,18.0,true),"actual GPU frame loop follows ascent along trunk")
	check(a.has("rt_space") and a.attached=="","no premature branch ownership")
	await capture("space_022_climb_mid")
	var snap:Dictionary=game.snapshot(); check(game._commit_autosave() and game.save_queue.drain(),"midair authoritative journal")
	stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(snap),"main save restores exact climb position")
	w=game.ecology; view=game.ecology_view; a=w.animals[uid]; tree=w.resources[tree_id]
	view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	check(await sample_route(w,a,0.0,35.0) and a.attached==tree_id,"actual ascent completes at reserved branch")
	await capture("space_022_branch_arrived")
	check(Space.descend_branch(w,a) and a.has("rt_space"),"actual descent begins")
	check(await sample_route(w,a,0.0,35.0) and a.attached=="" and pos3(w,a).z==0.0,"actual descent ends on ground")
	var b:Dictionary={}; var destination:=Vector2i(-1,-1); probe.species_id="BUTTERFREE"
	for dy in range(-5,6):
		for dx in range(-5,6):
			var q:Vector2i=game.cell+Vector2i(dx,dy); var t:=q+Vector2i.RIGHT
			if not Space.landing_clear(w,probe,q) or not Space.landing_clear(w,probe,t): continue
			if not Space.permits(w,probe,Vector3(q.x*32,q.y*32,0),Vector3(q.x*32,q.y*32,36)) or not Space.permits(w,probe,Vector3(q.x*32,q.y*32,36),Vector3(t.x*32,t.y*32,36)): continue
			b=specimen(w,"BUTTERFREE",q); destination=t; break
		if not b.is_empty(): break
	check(not b.is_empty(),"real nearby flight corridor")
	if not b.is_empty():
		Space.step(w,b,w.pos(b.cell),w.pos(b.cell),"fly",true,0); view.sync_actors(false)
		check(b.has("rt_space") and await sample_route(w,b,0.0,15.0) and Space.airborne(b),"actual takeoff frame loop")
		Space.step(w,b,destination,destination,"fly",true,0)
		check(b.has("rt_space") and await sample_route(w,b,10.0,15.0),"actual horizontal flight intermediate frames")
		await capture("space_022_flight_mid")
		check(await sample_route(w,b,0.0,15.0) and w.pos(b.cell)==destination,"actual horizontal flight endpoint")
		Space.arrive(w,b,destination)
		check(b.has("rt_space") and await sample_route(w,b,0.0,15.0) and not Space.airborne(b),"actual landing frame loop")
		await capture("space_022_landed")
	check(game._commit_autosave() and game.save_queue.drain(),"final continuous world journal")
	var bytes:=hashes(); stop(); requested=false; start(); await process_frame
	check(game.autosave_suspended and not game._commit_autosave() and hashes()==bytes,"space mode rollback refusal preserves both slots")
	stop()
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_SPACE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
