extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
var failures:Array[String]=[]
var checks:=0
var game
var spatial_test:=false
var path:="user://formal_combat_qa_"+str(Time.get_ticks_usec())+".json"
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func start()->void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=path; game.ecology_clock_enabled=false; game.input_enabled=true; game.ecology_spatial_enabled=spatial_test
	root.add_child(game)
func stop()->void:
	root.remove_child(game); game.free()
func setup_pair()->Array:
	var w=game.ecology
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=420
	var at:=Vector2i(-1,-1)
	for x in range(5,15):
		if w.walkable(Vector2i(x,24)) and w.walkable(Vector2i(x+1,24)) and w.walkable(Vector2i(x-1,24)): at=Vector2i(x,24); break
	if at.x<0: return []
	var ids:Array=[]
	for p in [at,at+Vector2i.RIGHT]:
		var uid:String=w.spawn("CATERPIE",p,"FEMALE"); ids.append(uid)
		var a:Dictionary=w.animals[uid]; a.activity="rest"; a.hunger=5; a.thirst=5; a.energy=95; a.entertainment=40; a.social=20; a.nature="JOLLY"
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		a.relationships[ids[1] if uid==ids[0] else ids[0]]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":420}
	return ids
func route_near(goal:Vector2i)->Array:
	var rec:Dictionary=game.get_map_data(game.map_id)
	var q:Array[Vector2i]=[game.cell]; var seen:Dictionary={game.cell:null}; var directions:Dictionary={}
	var i:=0
	while i<q.size():
		var p:=q[i]; i+=1
		# Real player approach now startles a wild creature within two cells.
		# Invite from the legitimate 3..5 cell range, without clearing danger.
		if game.ecology.distance(p,goal)>=3 and game.ecology.distance(p,goal)<=4 and game.ecology.animals.values().all(func(a):return game.ecology.distance(p,game.ecology.pos(a.cell))>=3):
			var out:Array=[]
			while seen[p]!=null: out.push_front(directions[p]); p=seen[p]
			return [true,out]
		for d in [2,4,6,8]:
			var next:Vector2i=p+game.STEPS[d]
			if seen.has(next) or not game.can_walk(rec,p,d) or game.ecology.animals.values().any(func(a):return game.ecology.distance(next,game.ecology.pos(a.cell))<=2): continue
			seen[next]=p; directions[next]=d; q.append(next)
	return [false,[]]
func wait_for(predicate:Callable,seconds:float)->bool:
	var elapsed:=0.0
	while elapsed<seconds:
		if predicate.call(): return true
		await create_timer(0.05).timeout; elapsed+=0.05
	return predicate.call()
func capture_series(ids:Array)->void:
	if DisplayServer.get_name()=="headless": return
	var sheet:=Image.create_empty(1440,720,false,Image.FORMAT_RGBA8)
	for i in range(6):
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		if i==2: im.save_png(ProjectSettings.globalize_path("res://formal_combat_012_spatial_actual_frame.png" if spatial_test else "res://formal_combat_actual_frame.png"))
		var a:Vector2=game.ecology_view.actors[ids[0]].global_position; var b:Vector2=game.ecology_view.actors[ids[1]].global_position
		var screen:Vector2=game.get_viewport().get_canvas_transform()*((a+b)*0.5+Vector2(0,-20))
		var rect:=Rect2i(clampi(int(screen.x)-120,0,im.get_width()-240),clampi(int(screen.y)-90,0,im.get_height()-180),240,180)
		var tile:=im.get_region(rect); tile.resize(480,360,Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(tile,Rect2i(0,0,480,360),Vector2i(i%3*480,i/3*360))
		await create_timer(0.13).timeout
	check(sheet.save_png(ProjectSettings.globalize_path("res://formal_combat_012_spatial_timed_frames.png" if spatial_test else "res://formal_combat_timed_frames.png"))==OK,"actual engine time-sampled unlabeled battle frames")
func run()->void:
	spatial_test="spatial" in OS.get_cmdline_user_args()
	start(); await process_frame
	if spatial_test: check(game.ecology.spatial_motion_enabled,"spatial candidate active only in isolated formal combat")
	var initial:=norm(game.snapshot())
	check(not game.request_wild_spar() and norm(game.snapshot())==initial,"formal battle port refuses requests outside ecology")
	var ids:=setup_pair()
	check(ids.size()==2,"isolated same-identity combat fixture in formal world")
	if ids.size()!=2: quit(2); return
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact() and game.map_id==game.FOREST_ID,"formal original road entrance and player camera")
	var w=game.ecology; var route:=route_near(w.pos(w.animals[ids[0]].cell))
	check(route[0],"player can walk to actual pair")
	for d in route[1]:
		if not game.request_step(d,true): check(false,"actual movement step"); break
		await wait_for(func():return not game.busy,1.0)
	check(w.distance(game.cell,w.pos(w.animals[ids[0]].cell)) in [3,4] and ids.all(func(uid):return not w.Defense.active(w.animals[uid])),"actual animated player movement into invitation range without startling wild actors")
	var input:=InputEventKey.new(); input.keycode=KEY_B; input.pressed=true
	Input.parse_input_event(input); await process_frame
	var release:=InputEventKey.new(); release.keycode=KEY_B; release.pressed=false; Input.parse_input_event(release)
	check(w.duels.size()==1,"B input invokes accepted formal encounter")
	if w.duels.is_empty(): stop(); quit(2); return
	game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	game.ecology_clock_enabled=true
	var occurred:=await wait_for(func():return int(w.totals.get("battle_serial",0))>=1,8.0)
	game.ecology_clock_enabled=false
	check(occurred,"real main-world clock executes actual move")
	if not occurred: stop(); quit(2); return
	var serial:int=w.totals.battle_serial; var hit_count:int=w.totals.get("hit_serial",0); var state:Dictionary=game.snapshot()
	check(hit_count>0,"actual battle committed damage receipt")
	var committed:Dictionary=game.wild_battle_receipts("battle_action",0)
	check(committed.valid and not committed.gap and committed.latest==serial and committed.receipts.size()==serial,"formal compatibility port exposes authoritative actions")
	var hits:Dictionary=game.wild_battle_receipts("hit",0)
	check(hits.valid and hits.latest==hit_count and hits.receipts.size()==hit_count,"actual damage receipts share committed serial")
	var exposed:Dictionary=game.wild_battle_actor(ids[0]); var old_hp:int=w.animals[ids[0]].hp
	exposed.hp=-1; exposed.moves.clear(); committed.receipts[0].data.damage=999
	check(w.animals[ids[0]].hp==old_hp and not w.animals[ids[0]].moves.is_empty() and norm(game.snapshot())==norm(state),"external battle read view cannot mutate owner")
	var receipt:Dictionary={}
	for e in w.events:
		if e.kind=="hit": receipt=e
	check(not receipt.is_empty() and game.ecology_view.actors[receipt.uid].has_meta("pending_hit"),"real target receives timed impact cue")
	await capture_series(ids)
	check(w.totals.battle_serial==serial and w.totals.hit_serial==hit_count and norm(game.snapshot())==norm(state),"animation cannot decide or repeat combat damage")
	check(game.save_queue.drain(),"active battle saved through single formal writer")
	stop(); start(); await process_frame
	w=game.ecology
	check(norm(game.snapshot())==norm(state) and game.map_id==game.FOREST_ID and w.duels.size()==1,"active battle and all HP/PP reloaded in formal map")
	check(game.ecology_view.rendered_battle_serial==serial and game.ecology_view.rendered_hit_serial==hit_count,"reload never replays committed impact cue")
	check(game.wild_battle_receipts("battle_action",serial).receipts.is_empty() and game.wild_battle_receipts("hit",hit_count).receipts.is_empty(),"persisted cursor sees no duplicate result after reload")
	check(not game.wild_battle_receipts("hit",hit_count+1).valid,"future receipt cursor rejected")
	game.ecology_clock_enabled=true
	var done:=await wait_for(func():return w.duels.is_empty(),12.0)
	game.ecology_clock_enabled=false
	check(done and int(w.totals.get("spar_completed",0))==1 and w.totals.battle_serial>serial,"actual continuation resolves remaining turns")
	var tail:Dictionary=game.wild_battle_receipts("battle_action",serial)
	check(tail.valid and not tail.gap and tail.receipts.size()==tail.latest-serial,"continuation provides only new authoritative turns")
	check(w.animals[ids[0]].alive and w.animals[ids[1]].alive and w.totals.deaths==0,"formal fight is non-lethal")
	check(not game.ecology_view.request_spar(game.cell),"cooldown prevents repeated immediate battle")
	var target:Dictionary=w.animals[ids[1]]
	target.hp=0; target.hp_residual=0.0; target.hunger=100
	w.tick_animal(target)
	check(target.alive,"initial starvation KO preserves life")
	for i in range(6): w.tick()
	game.ecology_view.sync_actors()
	check(not target.alive and w.visible_body(target) and game.ecology_view.actors.has(target.uid),"health failure produces actual visible corpse")
	await create_timer(1.1).timeout
	check(game.ecology_view.actors[target.uid].get_meta("activity")=="corpse","death transitions to settled corpse instead of repeated fall")
	game._commit_autosave(); check(game.save_queue.drain(),"corpse saved in same formal world")
	var corpse_state:Dictionary=game.snapshot()
	stop(); start(); await process_frame
	w=game.ecology
	check(norm(game.snapshot())==norm(corpse_state) and game.ecology_view.actors.has(ids[1]),"corpse and history restored without recreating living individual")
	w.minute=int(w.animals[ids[1]].corpse_until); game.ecology_view.sync_actors()
	check(not game.ecology_view.actors.has(ids[1]) and w.animals.has(ids[1]),"corpse decay clears view but not lineage")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_COMBAT_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
