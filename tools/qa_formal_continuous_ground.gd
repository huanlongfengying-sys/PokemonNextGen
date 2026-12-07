extends "res://tools/qa_formal_ecology.gd"
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var requested:=true
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	game.ecology_spatial_enabled=true; game.ecology_size_enabled=true; game.ecology_realtime_enabled=true; game.ecology_continuous_ground_enabled=requested
	root.add_child(game)
func hashes()->Dictionary:
	var result:Dictionary={}
	for suffix in [".a",".b"]:
		if FileAccess.file_exists(path+suffix): result[suffix]=FileAccess.get_sha256(path+suffix)
	return result
func run()->void:
	start(); await process_frame
	check(game.ecology.continuous_ground_enabled,"isolated main world enables ordinary motor")
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"actual road entrance to same ecology")
	var w:Model=game.ecology; var v=game.ecology_view
	if v==null: stop(); quit(1); return
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	var pair:Array=[]; var probe:Dictionary={"uid":"preview","species_id":"CATERPIE","is_egg":false,"size_value":0.5,"attached":""}
	for dy in range(-5,6):
		for dx in range(-5,6):
			var p:Vector2i=game.cell+Vector2i(dx,dy); var q:=p+Vector2i.RIGHT
			if p.x<0 or q.x>=w.SEAM_X or not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,q) or not Motor.clear(w,probe,Vector2(p)*32,Vector2(q)*32): continue
			pair=[p,q]; break
		if not pair.is_empty(): break
	check(pair.size()==2,"legal nearby ground route")
	if pair.is_empty(): stop(); quit(1); return
	var uid:=w.spawn("CATERPIE",pair[0],"FEMALE"); var a:Dictionary=w.animals[uid]; a.size_value=0.5; a.hunger=0; a.thirst=0; a.energy=98; a.iv.SPEED=31; a.ev.SPEED=252; a.nature="JOLLY"
	var origin:=Motor.point(a); var endpoint:=Vector2(pair[1])*32.0
	check(not w.approach(a,{"id":"","goal":pair[1]},"crawl") and a.has("rt_walk"),"ordinary approach starts actual motor")
	v.sync_actors(false); v.hud_canvas.hide()
	game.ecology_clock_enabled=true
	var deadline:=Time.get_ticks_msec()+8000
	while Motor.point(a).distance_to(origin)<4 and Time.get_ticks_msec()<deadline: await process_frame
	game.ecology_clock_enabled=false
	check(a.has("rt_walk") and Motor.point(a).distance_to(origin)>=4 and Motor.point(a).distance_to(endpoint)>1,"real frame loop advances without precommitting destination")
	check(v.actors.has(uid) and v.actors[uid].position.distance_to(Motor.point(a)+Vector2(16,32))<0.02,"visible sprite equals authoritative actual position")
	await capture("ground_021_midroute")
	var snap:Dictionary=game.snapshot(); check(game._commit_autosave() and game.save_queue.drain(),"real mid-walk journal")
	stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(snap),"real main reload preserves continuous state")
	w=game.ecology; v=game.ecology_view; a=w.animals[uid]
	var legal:=true; var frames:=0; var last:=Motor.point(a); var moved:=0
	game.ecology_clock_enabled=true; deadline=Time.get_ticks_msec()+12000
	while a.has("rt_walk") and Time.get_ticks_msec()<deadline:
		await process_frame
		var now:=Motor.point(a)
		if now.distance_to(last)>0.001: moved+=1
		last=now; frames+=1
		if not v.actors.has(uid) or v.actors[uid].position.distance_to(now+Vector2(16,32))>0.02: legal=false
	game.ecology_clock_enabled=false
	check(legal and moved>8 and not a.has("rt_walk") and Motor.point(a).distance_to(endpoint)<0.001,"rendered traversal ends exactly at real destination")
	await capture("ground_021_arrived")
	check(game._commit_autosave() and game.save_queue.drain(),"final real journal commits")
	var bytes:=hashes(); stop(); requested=false; start(); await process_frame
	check(game.autosave_suspended and not game._commit_autosave() and bytes==hashes(),"old candidate cannot roll back continuous save")
	stop()
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_GROUND_QA ",checks," failed=",failures," frames=",frames," moved=",moved); quit(0 if failures.is_empty() else 1)
