extends "res://tools/qa_formal_natural_actions.gd"
## Capture a continuous unlabeled movie with the real renderer, normal
## clock rate and genuine pre-event snapshots. Never assign activity.
const Journal=preload("res://runtime/realtime_save.gd")
const INDEX="res://formal_review_010_cases.json"
const FOCUS=["drink","eat_leaf","nectar","groom","call","answer","leaf_pass","leaf_receive","spin","hatch","emerge","hurt"]
func gather()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true
	var store:=Journal.new("res://qa_long_009_seed1.json")
	var candidates:=store.candidates()
	if candidates.is_empty() or not w.restore(candidates[0].state.world): quit(2); return
	var provenance:Dictionary=candidates[0].state
	focus=FOCUS.duplicate()
	for i in range(3*288):
		var before:=w.snapshot()
		w.tick()
		for a in w.animals.values():
			if a.alive and w.visible_body(a) and before.animals.has(a.uid):
				if a.activity in FOCUS and a.activity not in ["drink","eat_leaf","nectar"]: record_case(a.activity,a.uid,before,"natural_model")
		for j in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[j]
			if e.minute!=w.minute: break
			if e.kind in ["drink","eat_leaf","nectar"]: record_case(e.kind,e.uid,before,"resource_receipt")
		if cases.size()==focus.size(): break
	var f:=FileAccess.open(INDEX,FileAccess.WRITE)
	f.store_string(JSON.stringify({"cases":cases,"source_hash":provenance.source_hash,"checkpoint_tick":provenance.tick}, "\t")); f.close()
	print("REEL_COLLECT natural_cases=",cases.keys()," checkpoint=",provenance.tick)
	quit(0)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1: quit(2); return
	if args[0]=="collect": gather(); return
	if args[0]!="replay" or DisplayServer.get_name()=="headless": quit(2); return
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not data is Dictionary or not data.get("cases") is Dictionary: quit(2); return
	spatial=true; cases=data.cases
	start(); await process_frame
	var rec:Dictionary=game.get_map_data(2033)
	var road:=route_to(func(p):
		var target:Dictionary=game.edge_target(rec,p,4)
		return not target.is_empty() and target.map==game.ROAD_ID and p.x==0)
	check(follow(road) and game.request_step(4,false) and game.map_id==2076,"actual Pallet to Route 1")
	check(follow(route_to(func(p):return p==game.ROAD_GATE)) and game.interact(),"actual ecology entrance")
	for action in FOCUS:
		if not cases.has(action): continue
		var c:Dictionary=cases[action]
		var before:Variant=JSON.parse_string(FileAccess.get_file_as_string(c.file))
		var model:=Model.new(); model.spatial_motion_enabled=true
		if not model.restore(before): check(false,"restore "+action); continue
		var cell:=observation_cell(model,model.animals[c.uid])
		if not game.apply_snapshot({"schema":2,"map":model.region_id(cell),"cell":model.xy(cell),"direction":2,"ecology":before}):
			check(false,"load "+action); continue
		await process_frame
		game.ecology_view.hud_canvas.hide()
		if is_instance_valid(game.gate_marker): game.gate_marker.hide()
		var first_frame:=Engine.get_process_frames()
		var minute:int=game.ecology.minute
		for frame in range(20): await process_frame
		game.ecology_elapsed=0.78; game.ecology_clock_enabled=true
		var phases:Dictionary={}; var poses:Dictionary={}; var seen:=0
		for frame in range(100):
			await process_frame
			if game.ecology.minute>minute: game.ecology_clock_enabled=false
			if game.ecology.minute<=minute or not game.ecology_view.actors.has(c.uid): continue
			var node:Node2D=game.ecology_view.actors[c.uid]
			if not node.visible or node.get_meta("activity","")!=action: continue
			var s:Sprite2D=node.get_node("Sprite")
			seen+=1; phases[str(node.get_meta("phase",""))]=true
			poses[str(s.frame_coords)+str(s.scale.snapped(Vector2(0.01,0.01)))+str(snappedf(s.rotation,0.01))+str(s.position.snapped(Vector2(0.1,0.1)))]=true
		game.ecology_clock_enabled=false
		var result:Dictionary={"action":action,"uid":c.uid,"trigger":c.trigger,"minute":c.minute,"frame_start":first_frame,"frame_end":Engine.get_process_frames(),"seen_frames":seen,"phases":phases.keys(),"poses":poses.size()}
		results.append(result); print("REEL_ACTION ",JSON.stringify(result))
	var f:=FileAccess.open("res://formal_review_010_index.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"checkpoint_tick":data.checkpoint_tick,"source_hash":data.source_hash,"fps":30,"results":results,"route_failures":failures,"semantic_verdict":"not_yet_reviewed"}, "\t")); f.close()
	stop()
	print("REEL_COMPLETE clips=",results.size()," route_failures=",failures)
	quit(0 if failures.is_empty() else 1)
