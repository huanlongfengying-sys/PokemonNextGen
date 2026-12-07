extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	if w==null or w.animals.size()<50:print("FORMAL_WORLD_UNAVAILABLE");quit(1);return
	print("FORMAL_RESTORE_TEST population=",w.animals.size())
	var requests:Array=[]
	for actor in w.animals.values():
		if not w.Profiles.mobile(actor) or not w.visible_body(actor) or actor.attached!="" or actor.has("rt_walk") or actor.has("rt_space") or actor.has("rt_air") or w.duel_of(actor.uid)!="" or w.Profiles.aquatic_resident(actor):continue
		var p:Vector2i=w.pos(actor.cell);var goals:Array=[]
		for d in w.DIRS:
			if w.walkable(p+d):goals.append(p+d)
		requests.append({"uid":actor.uid,"goals":goals,"activity":"seek_play"})
	var admitted:Array=w.Motor.queue_ground_ordered(w,requests)
	var data:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var old_us:=0;var new_us:=0
	for i in range(4):
		var a:=S.model(game.region_active);var b:=S.model(game.region_active)
		a.set_meta("exact_restore_solid_index",false)
		var t:=Time.get_ticks_usec()
		if not a.restore(data):print("OLD_RESTORE_FAIL");quit(1);return
		old_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec()
		if not b.restore(data):print("NEW_RESTORE_FAIL");quit(1);return
		new_us+=Time.get_ticks_usec()-t
		if a.snapshot()!=b.snapshot():print("RESTORE_DIFF");quit(1);return
	var solids:Dictionary={}
	for r in data.resources.values():
		if r.kind not in ["water","leaf"] and w.Entities.solid(r):solids[w.pos(r.cell)]=true
	if admitted.is_empty():print("NO_ADMISSION");quit(1);return
	var actor:Dictionary=w.animals[admitted[0]] if admitted[0] is String else {}
	if actor.is_empty():
		for v in w.animals.values():
			if v.has("rt_walk"):actor=v;break
	if actor.is_empty():print("NO_WALKING_ACTOR");quit(1);return
	var count:=0
	for p in solids:
		if w.Motor.saved_walkable(w,actor,p,data.water_cells,data.resources,int(data.minute))!=w.Motor.saved_walkable(w,actor,p,data.water_cells,data.resources,int(data.minute),solids):print("SOLID_DIFF");quit(1);return
		count+=1
		if count>=512:break
	var bad:Dictionary=data.duplicate(true)
	bad.animals[actor.uid].rt_walk.goal=[-1,-1]
	var a:=S.model(game.region_active);a.set_meta("exact_restore_solid_index",false)
	var b:=S.model(game.region_active)
	if a.restore(bad) or b.restore(bad):print("BAD_ACCEPTED");quit(1);return
	print("RESTORE_SOLID_EXACT population=",w.animals.size()," admitted=",admitted.size()," solid_checks=",count," restores=4 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," invalid_rejected=true")
	root.remove_child(game);game.free();quit(0 if admitted.size()>=20 and count>0 else 1)
