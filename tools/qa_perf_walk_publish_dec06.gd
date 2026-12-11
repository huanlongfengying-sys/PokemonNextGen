extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not Dense.prepare(game):quit(1);return
	game.set_process(false)
	var w=game.ecology
	# This explicit pressure fixture must admit >=100 real movements.
	# Disable the production admission budget only for this in-memory QA.
	w.set_meta("work_limits_enabled",false)
	var requests:Array=[]
	for actor in w.animals.values():
		if not w.Profiles.mobile(actor) or not w.visible_body(actor) or actor.attached!="" or w.Profiles.aquatic_resident(actor):continue
		var p:Vector2i=w.pos(actor.cell);var goals:Array=[]
		for d in w.DIRS:
			if w.walkable(p+d):goals.append(p+d)
		requests.append({"uid":actor.uid,"goals":goals,"activity":"seek_play"})
	var admitted:Array=w.Motor.queue_ground_ordered(w,requests)
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var id:String=game.region_active
	root.remove_child(game);game.free();game=null;w=null
	var a:=S.restore_native(id,state.duplicate(true))
	var b:=S.restore_native(id,state.duplicate(true))
	state.clear()
	if a==null or b==null:print("WALK_RESTORE_FAIL");quit(1);return
	a.set_meta("work_limits_enabled",false);b.set_meta("work_limits_enabled",false)
	a.set_meta("exact_walk_publish",false);b.set_meta("exact_walk_publish",true)
	a.set_meta("exact_tactical_context",false);b.set_meta("exact_tactical_context",true)
	var old_us:=0;var new_us:=0;var peak_duels:=0
	for i in range(16):
		# Alternate order to reduce first-run cache bias.
		if i%2==0:
			var t:=Time.get_ticks_usec();a.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();b.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-t
		else:
			var t:=Time.get_ticks_usec();b.advance_realtime(0.5);new_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();a.advance_realtime(0.5);old_us+=Time.get_ticks_usec()-t
		peak_duels=maxi(peak_duels,a.duels.size())
		var x:=a.snapshot();var y:=b.snapshot()
		if x!=y or a.rt_subtick!=b.rt_subtick:
			for k in x:
				if x[k]!=y.get(k):print("WALK_DIFF ",i," key=",k)
				if k=="animals" and x[k]!=y.get(k):
					for uid in x.animals:
						if not y.animals.has(uid):print("MISSING ",uid);break
						if x.animals[uid]!=y.animals[uid]:
							for key in x.animals[uid]:
								if x.animals[uid][key]!=y.animals[uid].get(key):print("ACTOR_DIFF ",uid," ",key," ",x.animals[uid][key]," / ",y.animals[uid].get(key))
							break
			quit(1);return
	print("WALK_PUBLISH_EXACT admitted=",admitted.size()," steps=480 snapshots=16 duels=",peak_duels," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	quit(0 if admitted.size()>=100 else 1)
