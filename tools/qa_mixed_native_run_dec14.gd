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
	for v in [a,b]:
		v.set_meta("local_cohort_policy",true);v.set_meta("lod_motion_stride",6);v.set_meta("mixed_motion_deadlines",true);v.set_meta("local_rare_motion",true);v.set_meta("remote_macro_enabled",false);v.set_meta("lod_event_queue",false)
		v.set_meta("lod_motion_focus",Vector2i(v.map_width/2,v.map_height/2));v.set_meta("lod_motion_radius",48)
	a.set_meta("native_ground_run",false);b.set_meta("native_ground_run",true);b.set_meta("native_mixed_ground_run",true)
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
	print("NATIVE_GROUND_RUN_EXACT admitted=",admitted.size()," steps=480 snapshots=16 duels=",peak_duels," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," native_ground_run_actors=",b.get_meta("native_ground_run_actors",0)," parked=",b.mixed_motion_skipped)
	quit(0 if admitted.size()>=100 and int(b.get_meta("native_ground_run_actors",0))>=100 else 1)
