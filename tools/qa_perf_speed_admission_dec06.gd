extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	var data:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=S.restore_native(game.region_active,data);var b:=S.restore_native(game.region_active,data)
	if a==null or b==null:quit(1);return
	var requests:Array=[]
	for actor in a.animals.values():
		if not a.Profiles.mobile(actor) or not a.visible_body(actor) or actor.attached!="" or actor.has("rt_walk") or actor.has("rt_space") or actor.has("rt_air") or a.duel_of(actor.uid)!="" or a.Profiles.aquatic_resident(actor):continue
		var p:Vector2i=a.pos(actor.cell);var goals:Array=[]
		for d in a.DIRS:
			if a.walkable(p+d):goals.append(p+d)
		requests.append({"uid":actor.uid,"goals":goals,"activity":"seek_play"})
	a.set_meta("exact_ordered_ground_admission",false);b.set_meta("exact_ordered_ground_admission",true)
	var t:=Time.get_ticks_usec();var old:Array=a.Motor.queue_ground_ordered(a,requests);var old_us:=Time.get_ticks_usec()-t
	t=Time.get_ticks_usec();var new:Array=b.Motor.queue_ground_ordered(b,requests);var new_us:=Time.get_ticks_usec()-t
	if old!=new or a.snapshot()!=b.snapshot():print("ADMISSION_DIFF ",old.size()," ",new.size());quit(1);return
	print("ADMISSION_EXACT admitted=",old.size()," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	a.set_meta("exact_same_cell_walk",false);b.set_meta("exact_same_cell_walk",true)
	old_us=0;new_us=0
	for i in range(8):
		t=Time.get_ticks_usec();a.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();b.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-t
		if a.snapshot()!=b.snapshot() or a.rt_subtick!=b.rt_subtick:print("WALK_DIFF ",i);quit(1);return
	print("WALK_EXACT admitted=",old.size()," steps=240 old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	root.remove_child(game);game.free();quit(0 if old.size()>=100 else 1)
