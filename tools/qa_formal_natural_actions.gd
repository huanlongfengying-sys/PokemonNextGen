extends "res://tools/qa_formal_ecology.gd"
## Natural state provenance -> actual main-scene playback. No forced
## activity or hand-authored successful receipt. This is technical wiring
## evidence and real-time visual sampling, not a semantic blind-test count.
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
var cases:Dictionary={}
var results:Array=[]
var spatial:=false
var seed_value:=20261203
var max_days:=30
var focus:Array=[]
var output_prefix:="formal_natural_007r2"
var audit_prefix:="user://natural_action_007_%s_"%str(Time.get_ticks_usec())
func record_case(action:String,uid:String,before:Dictionary,trigger:String)->void:
	if action not in Actions.action_ids() or cases.has(action) or not before.animals.has(uid): return
	if not focus.is_empty() and action not in focus: return
	# One shared checkpoint per time, with a real pre-action model snapshot.
	var filename:=audit_prefix+str(before.minute)+".json"
	if not FileAccess.file_exists(filename):
		var f:=FileAccess.open(filename,FileAccess.WRITE); f.store_string(JSON.stringify(before)); f.close()
	cases[action]={"action":action,"uid":uid,"minute":int(before.minute)+5,"trigger":trigger,"file":filename}
func collect()->void:
	var w:=Model.new(); w.spatial_motion_enabled=spatial; w.setup(seed_value)
	for i in range(max_days*288):
		var before:=w.snapshot()
		w.tick()
		for a in w.animals.values():
			if not before.animals.has(a.uid): continue
			var old:Dictionary=before.animals[a.uid]
			if not w.visible_body(a): continue
			var action:String=a.activity
			if a.is_egg:
				if int(a.get("stage_age",0))<1200: continue
				action="egg"
			elif not a.alive: action="dead" if old.alive else "corpse"
			elif a.hp==0: action="knockdown"
			elif a.activity=="rest" and (a.energy<45 or a.sleep_pressure>65 or Injury.needs_rest(a)): action="tired"
			record_case(action,a.uid,before,"model")
			if a.alive and a.hp>0 and not a.is_egg and not old.is_egg:
				if Profiles.airborne(old)!=Profiles.airborne(a):
					record_case("takeoff" if Profiles.airborne(a) else "land",a.uid,before,"air_transition")
				if old.activity=="sleep" and a.activity!="sleep": record_case("wake",a.uid,before,"wake_transition")
		for j in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[j]
			if e.minute!=w.minute: break
			if not w.animals.has(e.uid): continue
			var a:Dictionary=w.animals[e.uid]
			if e.kind=="social_contact_started": record_case("greet",a.uid,before,"social_receipt")
			elif e.kind in ["leisure_completed","game_completed","courtship_completed"] and Model.Needs.mood(a)>=60: record_case("happy",a.uid,before,"completion_receipt")
			elif e.kind in ["leisure_declined","courtship_declined"] and Model.Needs.mood(a)<55: record_case("sad",a.uid,before,"refusal_receipt")
			elif e.kind=="battle_action" and e.data.effect=="miss": record_case("flinch",e.data.target,before,"miss_receipt")
		if i%288==287:
			print("NATURAL_CASES day=",int((i+1)/288)," count=",cases.size())
			await process_frame
		if not focus.is_empty() and cases.size()==focus.size(): break
	var f:=FileAccess.open("res://natural_action_cases_007.json",FileAccess.WRITE); f.store_string(JSON.stringify(cases,"\t")); f.close()
func start()->void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=path; game.autosave_enabled=false; game.input_enabled=false
	game.ecology_clock_enabled=false; game.ecology_spatial_enabled=spatial
	root.add_child(game)
func observation_cell(w,a:Dictionary)->Vector2i:
	var at:Vector2i=w.pos(a.cell)
	var candidates:Array=[]
	for y in range(-7,8):
		for x in range(-7,8):
			var p:=at+Vector2i(x,y); var d:int=w.distance(p,at)
			if d<4 or d>8 or not w.walkable(p) or w.region_id(p)!=w.region_id(at): continue
			candidates.append(p)
	candidates.sort_custom(func(x,y):return w.distance(x,at)<w.distance(y,at) if w.distance(x,at)!=w.distance(y,at) else w.key(x)<w.key(y))
	return candidates[0] if not candidates.is_empty() else at
func replay(action:String,case:Dictionary,sheet:Image,row:int)->Dictionary:
	var before:Variant=JSON.parse_string(FileAccess.get_file_as_string(case.file))
	var model:=Model.new(); model.spatial_motion_enabled=spatial
	if not model.restore(before): return {"action":action,"status":"invalid_checkpoint"}
	var a:Dictionary=model.animals[case.uid]; var cell:=observation_cell(model,a)
	var snapshot:Dictionary={"schema":2,"map":model.region_id(cell),"cell":model.xy(cell),"direction":2,"ecology":before}
	if not game.apply_snapshot(snapshot): return {"action":action,"status":"main_load_failed"}
	await process_frame
	game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	var first_minute:int=game.ecology.minute
	game.ecology_elapsed=0.78; game.ecology_clock_enabled=true
	var seen:=false; var phases:Dictionary={}; var poses:Dictionary={}; var frame_count:=0
	var status:="not_seen"; var last_actual:=""; var clip_started:=0
	var started:=Time.get_ticks_msec()
	var crop:=Rect2i()
	# Run actual main-world clock at its normal wall-time speed. No model
	# activity is assigned by the audit. Freeze only after the trigger tick.
	while Time.get_ticks_msec()-started<2500:
		await process_frame
		if game.ecology.minute>first_minute: game.ecology_clock_enabled=false
		if not game.ecology_view.actors.has(case.uid): continue
		var node:Node2D=game.ecology_view.actors[case.uid]
		var s:Sprite2D=node.get_node("Sprite")
		last_actual=str(node.get_meta("activity",""))
		if last_actual!=action or not node.visible or game.ecology.minute<=first_minute: continue
		if not seen: seen=true; clip_started=Time.get_ticks_msec()
		phases[str(node.get_meta("phase",""))]=true
		poses[str(s.frame_coords)+str(s.position.snapped(Vector2(0.1,0.1)))+str(s.scale.snapped(Vector2(0.01,0.01)))+str(snappedf(s.rotation,0.01))]=true
		if DisplayServer.get_name()!="headless" and frame_count<5 and Time.get_ticks_msec()-clip_started>=frame_count*int(float(Actions.clip_for(action)[0])*200.0):
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			var screen:Vector2=root.get_canvas_transform()*s.global_position
			if frame_count==0: crop=Rect2i(clampi(int(screen.x)-96,0,im.get_width()-192),clampi(int(screen.y)-80,0,im.get_height()-160),192,160)
			sheet.blit_rect(im.get_region(crop),Rect2i(0,0,192,160),Vector2i(frame_count*192,row*160))
			frame_count+=1
		if seen and Time.get_ticks_msec()-clip_started>=int(float(Actions.clip_for(action)[0])*1000.0): break
	game.ecology_clock_enabled=false
	if seen: status="actual_playback" if phases.size()>=2 and poses.size()>1 else "partial_playback"
	if action=="corpse" and seen: status="actual_static_state"
	return {"action":action,"status":status,"trigger":case.trigger,"uid":case.uid,"minute":case.minute,"phases":phases.keys(),"poses":poses.size(),"frames":frame_count,"last_actual":last_actual}
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()>0 and args[0]=="spatial": spatial=true
	if args.size()>1: max_days=int(args[1])
	if args.size()>2: focus=Array(args[2].split(","))
	await collect()
	if DisplayServer.get_name()=="headless":
		for case in cases.values():
			if FileAccess.file_exists(case.file): DirAccess.remove_absolute(ProjectSettings.globalize_path(case.file))
		print("NATURAL_CASES_COMPLETE ",cases.size()); quit(); return
	start(); await process_frame
	var rec:Dictionary=game.get_map_data(2033)
	var road:=route_to(func(p):
		var target:Dictionary=game.edge_target(rec,p,4)
		return not target.is_empty() and target.map==game.ROAD_ID and p.x==0)
	check(follow(road) and game.request_step(4,false) and game.map_id==2076,"actual Pallet to Route 1")
	check(follow(route_to(func(p):return p==game.ROAD_GATE)) and game.interact(),"actual ecology entrance")
	var sheet:=Image.create_empty(960,640,false,Image.FORMAT_RGBA8); sheet.fill(Color("171e20"))
	var count:=0; var full:=0
	for action in Actions.action_ids():
		if not cases.has(action): continue
		var result:Dictionary=await replay(action,cases[action],sheet,count%4)
		result.sheet=int(count/4); result.row=count%4
		results.append(result)
		if result.status=="actual_playback": full+=1
		print("ACTION_EVIDENCE ",JSON.stringify(result))
		count+=1
		if count%4==0 or count==cases.size():
			sheet.save_png(ProjectSettings.globalize_path("res://"+output_prefix+"_%02d.png"%int((count-1)/4)))
			sheet.fill(Color("171e20"))
	var report:=FileAccess.open("res://"+output_prefix+"_index.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"spatial":spatial,"seed":seed_value,"days":max_days,"cases":cases.size(),"full_technical_playback":full,"results":results},"\t")); report.close()
	stop()
	for case in cases.values():
		if FileAccess.file_exists(case.file): DirAccess.remove_absolute(ProjectSettings.globalize_path(case.file))
	print("FORMAL_NATURAL_EVIDENCE cases=",cases.size()," full=",full," route_failures=",failures)
	quit(0 if failures.is_empty() else 1)
