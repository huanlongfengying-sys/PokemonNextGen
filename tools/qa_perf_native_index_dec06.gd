extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void:call_deferred("run")
func make()->W:
	var w:=W.new();w.configure_kanto_test_profile(true);w.formal_predation_enabled=true;w.environment_enabled=true;w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true;w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true;w.continuous_ground_enabled=true;w.continuous_space_enabled=true;return w
func run()->void:
	var w:=make();w.setup()
	if not w.KantoTrialMap.install_founders(w):quit(1);return
	var mask_checks:=0;var full_us:=0;var bounded_us:=0
	for actor in w.animals.values():
		if not w.visible_body(actor):continue
		var center:=w.pos(actor.cell);var bounds:=Rect2i(center-Vector2i(8,8),Vector2i(17,17))
		var stamp:=Time.get_ticks_usec();var full:=w.SpatialMotion.ground_mask(w,actor);full_us+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec();var local:=w.SpatialMotion.ground_mask(w,actor,true,bounds);bounded_us+=Time.get_ticks_usec()-stamp
		for k in full.keys():
			if not bounds.has_point(Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))):full.erase(k)
		if full!=local:print("MASK_DIFF ",actor.uid);quit(1);return
		mask_checks+=1
		if mask_checks>=32:break
	print("MASK_EXACT checks=",mask_checks," full_ms=",full_us/1000.0," local_ms=",bounded_us/1000.0)
	var admitted:=0
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or not w.visible_body(a) or a.attached!="" or w.Profiles.aquatic_resident(a):continue
		var p:=w.pos(a.cell)
		for d in w.DIRS:
			var q:Vector2i=p+d
			if w.walkable(q) and w.Motor.queue_ground(w,a,q,"seek_play"):
				admitted+=1;break
	var s:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=make();var b:=make()
	if not a.restore(s.duplicate(true)) or not b.restore(s.duplicate(true)):print("NATIVE_INDEX_RESTORE_FAIL");quit(1);return
	a.native_index_enabled=false
	var t:=Time.get_ticks_usec();a.advance_realtime(0.5);var old:=Time.get_ticks_usec()-t
	t=Time.get_ticks_usec();b.advance_realtime(0.5);var new:=Time.get_ticks_usec()-t
	var x:=a.snapshot();var y:=b.snapshot();var exact:bool=x==y and a.rt_subtick==b.rt_subtick
	if not exact:
		for k in x:
			if x[k]!=y.get(k):print("INDEX_DIFF_KEY ",k)
	print("NATIVE_INDEX_EXACT admitted=",admitted," steps=30 exact=",exact," baseline_ms=",old/1000.0," optimized_ms=",new/1000.0," native_queries=",b.native_index_queries)
	quit(0 if exact and admitted>=100 and b.native_index_queries>=100 else 1)
