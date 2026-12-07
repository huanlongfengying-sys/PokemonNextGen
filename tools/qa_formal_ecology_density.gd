extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
var checks:=0
var failures:Array[String]=[]
var path:="user://formal_density_qa_"+str(Time.get_ticks_usec())+".json"
var game:Node2D
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func start()->void:
	game=load("res://runtime/main.tscn").instantiate()
	game.autosave_path=path; game.ecology_clock_enabled=false; game.input_enabled=false
	root.add_child(game)
func stop()->void:
	root.remove_child(game); game.free()
func norm(v:Variant)->String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func projected_wing_contacts(w,view)->Dictionary:
	# Diagnose apparent contact rather than counting tiles as sprite width.
	# Bounding boxes conservatively include some transparent pixels; these
	# measurements are NOT pixel-mask collision or a visual pass criterion.
	var bodies:Array=[]
	for uid in view.actors:
		var a:Dictionary=w.animals[uid]
		if not a.alive or not Profiles.flies(a): continue
		var s:Sprite2D=view.actors[uid].get_node("Sprite")
		var rect:Rect2=view.animator.body.bounds(s.texture,s.frame)
		var global_rect:Rect2=s.global_transform*Rect2(rect.position+s.offset,rect.size)
		var state:="branch" if a.attached!="" else "air" if Profiles.airborne(a) else "ground"
		bodies.append({"uid":uid,"rect":global_rect,"state":state})
	var result:Dictionary={"winged_visible":bodies.size(),"contacts":{},"worst_overlap":0.0}
	for i in range(bodies.size()):
		for j in range(i):
			var a:Dictionary=bodies[i]; var b:Dictionary=bodies[j]
			var rect:Rect2=a.rect.intersection(b.rect)
			if not rect.has_area(): continue
			var ratio:float=rect.get_area()/maxf(1.0,minf(a.rect.get_area(),b.rect.get_area()))
			if ratio<0.10: continue
			var states:Array=[a.state,b.state]; states.sort()
			var category:String="%s/%s"%states
			result.contacts[category]=int(result.contacts.get(category,0))+1
			result.worst_overlap=maxf(result.worst_overlap,ratio)
	return result
func run()->void:
	start(); await process_frame
	var w=game.ecology
	var seam:=Vector2i(-1,-1)
	for y in range(12,36):
		var p:=Vector2i(Model.SEAM_X-1,y)
		if w.walkable(p) and w.walkable(p+Vector2i.RIGHT): seam=p; break
	if seam.x<0: check(false,"legal seam fixture"); stop(); quit(1); return
	var used:Dictionary={w.key(seam):true,w.key(seam+Vector2i.RIGHT):true}
	for a in w.animals.values(): used[w.key(w.pos(a.cell))]=true
	# Stress fixture only: actual individual constructor, legal ground cells,
	# original 8 residents retained; no manufactured action or result receipts.
	for x in range(24,40):
		for y in range(7,25):
			if w.animals.size()>=40: break
			var p:=Vector2i(x,y)
			if not w.walkable(p) or used.has(w.key(p)): continue
			var species:="CATERPIE" if w.animals.size()%3==0 else "BUTTERFREE"
			var uid:String=w.spawn(species,p,"FEMALE" if w.animals.size()%2==0 else "MALE")
			if uid!="": used[w.key(p)]=true
	check(w.animals.size()==40,"40 authoritative individuals at current population cap")
	var original_ids:Array=w.animals.keys(); original_ids.sort()
	check(game.load_map(game.FOREST_ID,seam,6),"formal renderer at physical west seam")
	var switches:=0
	for i in range(12):
		if game.request_step(6 if i%2==0 else 4,false): switches+=1
		await process_frame
		if game.ecology!=w or game.ecology_view.world!=w: break
		if not game.ecology_view.actors.keys().all(func(id):return game.ecology_view.render_region.has_point(w.pos(w.animals[id].cell))): break
	check(switches==12 and game.map_id==game.FOREST_ID and game.cell==seam,"12 real reciprocal seam transitions share one registry")
	var ids:Array=w.animals.keys(); ids.sort()
	check(ids==original_ids and w.minute==0,"scene switches neither respawn nor advance ecology while paused")
	game.ecology_view.hud_canvas.hide()
	if is_instance_valid(game.gate_marker): game.gate_marker.hide()
	var samples:Array[float]=[]
	var old:=Time.get_ticks_usec(); var start_minute:int=w.minute
	game.ecology_clock_enabled=true
	for i in range(480):
		await process_frame
		var now:=Time.get_ticks_usec()
		if i>=30: samples.append((now-old)/1000.0)
		old=now
	game.ecology_clock_enabled=false; samples.sort()
	print("DENSE_PROFILE count=",w.animals.size()," views=",game.ecology_view.actors.size()," median_ms=",samples[samples.size()/2]," p95_ms=",samples[int(samples.size()*0.95)]," max_ms=",samples.back()," elapsed_minute=",w.minute-start_minute)
	check(w.minute>start_minute and w.animals.size()==40,"real main clock progresses crowded ecology")
	check(game.ecology_view.actors.size()>0 and game.ecology_view.actors.size()<=40,"visible actor budget cannot duplicate identities")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://formal_density_actual.png"))==OK,"crowded formal GPU frame")
		print("DENSE_WING_CONTACTS ",JSON.stringify(projected_wing_contacts(w,game.ecology_view))," congestion=",w.totals.get("flight_congestion",0))
	game._commit_autosave()
	check(game.save_queue.drain(),"crowded unified write queue drains")
	var state:Dictionary=game.snapshot(); stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(state),"crowded registry and active activities reload exactly")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_DENSITY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
