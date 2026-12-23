extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func _initialize():call_deferred("run")
func run():
	var id:="7,5"
	var a:=S.create_at_epoch(id,360*96)
	if a==null:quit(2);return
	var base:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()))
	a=S.restore_native(id,base)
	var b:=S.restore_native(id,base)
	if a==null or b==null:quit(2);return
	for w in [a,b]:
		w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1))
		O.admit(w);w.perf_collect=true
	a.set_meta("habitat_guard_pruning",false)
	var old_us:=0;var new_us:=0;var old_stage:=0;var new_stage:=0;var equal:=true
	for i in range(24):
		if i%2==0:
			var t:=Time.get_ticks_usec();a.tick();old_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();b.tick();new_us+=Time.get_ticks_usec()-t
		else:
			var t:=Time.get_ticks_usec();b.tick();new_us+=Time.get_ticks_usec()-t
			t=Time.get_ticks_usec();a.tick();old_us+=Time.get_ticks_usec()-t
		old_stage+=int(a.perf_times.get("habitat_event",0));new_stage+=int(b.perf_times.get("habitat_event",0))
		a.perf_times.clear();b.perf_times.clear()
		var x:Dictionary=JSON.parse_string(JSON.stringify(a.snapshot()));var y:Dictionary=JSON.parse_string(JSON.stringify(b.snapshot()))
		if x!=y:
			print("HABITAT_GUARD_DIFF ",i," ",x.keys().filter(func(k):return x[k]!=y.get(k)));equal=false;break
	print("HABITAT_GUARD_AB ",JSON.stringify({"equal":equal,"minutes":b.minute,"population":b.total_population(),"events":b.habitat_group_events,"old_us":old_us,"new_us":new_us,"old_habitat_us":old_stage,"new_habitat_us":new_stage}))
	quit(0 if equal and b.habitat_group_events>0 else 1)
