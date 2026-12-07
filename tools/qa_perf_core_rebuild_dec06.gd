extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Stress=preload("res://tools/qa_perf_high_activity_dec06.gd")
func _initialize()->void:call_deferred("run")
func copy(game,w)->Array:
	var data:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var a:=S.restore_native(game.region_active,data)
	var b:=S.restore_native(game.region_active,data)
	if a==null or b==null:return []
	a.exact_activity_queue_enabled=false;a.exact_timer_batch_enabled=false;a.native_ground_span_enabled=false
	b.exact_activity_queue_enabled=true;b.exact_timer_batch_enabled=true;b.native_ground_span_enabled=false
	for feature in ["exact_native_carrier_candidates","exact_framework_tree_cache","exact_receipt_index"]:
		a.set_meta(feature,false);b.set_meta(feature,true)
	return [a,b]
func compare(a,b,label:String)->bool:
	var x:Dictionary=a.snapshot();var y:Dictionary=b.snapshot()
	if x==y and a.rt_subtick==b.rt_subtick:return true
	print("DIFF ",label," tick=",a.rt_subtick," ",b.rt_subtick)
	for k in x:
		if x[k]==y.get(k):continue
		print("DIFF_KEY ",k)
		if k=="animals":
			for uid in x.animals:
				if x.animals[uid]==y.animals.get(uid):continue
				print("DIFF_ACTOR ",uid)
				for field in x.animals[uid]:
					if x.animals[uid][field]!=y.animals[uid].get(field):print("FIELD ",field," old=",x.animals[uid][field]," new=",y.animals[uid].get(field))
				break
	return false
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	game.set_process(false)
	var pair:=copy(game,w)
	if pair.is_empty():quit(1);return
	var a:S.W=pair[0];var b:S.W=pair[1]
	var paid:=0
	for uid in a.animals:
		var p:Dictionary=a.Realtime.Stamina.spend(a.animals[uid],"TACKLE")
		if not p.is_empty():
			if p!=b.Realtime.Stamina.spend(b.animals[uid],"TACKLE"):quit(1);return
			paid+=1
	var stamp:=Time.get_ticks_usec();a.advance_realtime(2.0);var old:=Time.get_ticks_usec()-stamp
	stamp=Time.get_ticks_usec();b.advance_realtime(2.0);var new:=Time.get_ticks_usec()-stamp
	if not compare(a,b,"timer") or b.timer_steps_batched<=0:quit(1);return
	print("TIMER_EXACT paid=",paid," steps=120 batched=",b.timer_steps_batched," old_ms=",old/1000.0," new_ms=",new/1000.0)
	a=null;b=null;pair.clear()
	# Actual legal route admissions on the formal world. No artificial
	# teleport, position assignment, energy bonus or direct motion job.
	var stress:=Stress.new()
	var admitted:=0
	for actor in w.animals.values():
		if not w.Profiles.mobile(actor) or not w.visible_body(actor) or actor.attached!="" or actor.has("rt_walk") or actor.has("rt_space") or actor.has("rt_air") or w.Profiles.aquatic_resident(actor) or w.SpatialMotion.airborne(actor):continue
		var here:Vector2i=w.pos(actor.cell)
		if here.x<3 or here.y<3 or here.x>w.map_width-4 or here.y>w.map_height-4:continue
		for d in w.DIRS:
			if w.walkable(here+d) and w.Motor.queue_ground(w,actor,here+d,"crawl"):
				admitted+=1;break
		if admitted>=32:break
	if admitted<16:print("GROUND_ADMISSION_FAIL ",admitted);quit(1);return
	pair=copy(game,w)
	if pair.is_empty():quit(1);return
	a=pair[0];b=pair[1];b.native_ground_span_enabled=true
	old=0;new=0
	for i in range(10):
		stamp=Time.get_ticks_usec();a.advance_realtime(8.0/60.0);old+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec();b.advance_realtime(8.0/60.0);new+=Time.get_ticks_usec()-stamp
		if not compare(a,b,"span_%d"%i):quit(1);return
	print("GROUND_SPAN_EXACT admitted=",admitted," steps=80 calls=",b.native_ground_span_calls," native_steps=",b.native_ground_span_steps," actor_steps=",b.native_ground_span_actor_steps," old_ms=",old/1000.0," new_ms=",new/1000.0)
	if b.native_ground_span_steps<=0:quit(1);return
	a=null;b=null;pair.clear()
	while w.duels.is_empty() and w.minute<60:w.advance_realtime(1.0)
	if w.duels.is_empty():print("NO_DUEL");quit(1);return
	var stress_admitted:=stress.dispatch(w)
	pair=copy(game,w)
	if pair.is_empty():quit(1);return
	a=pair[0];b=pair[1];old=0;new=0
	for i in range(12):
		a.Realtime.Program.VM.checkpoint_enabled=false
		stamp=Time.get_ticks_usec();a.advance_realtime(0.5);old+=Time.get_ticks_usec()-stamp
		b.Realtime.Program.VM.checkpoint_enabled=true
		stamp=Time.get_ticks_usec();b.advance_realtime(0.5);new+=Time.get_ticks_usec()-stamp
		if not compare(a,b,"queue_%d"%i):quit(1);return
	print("ACTIVITY_QUEUE_EXACT steps=360 admitted=",stress_admitted," old_scans=",a.activity_queue_scans," new_scans=",b.activity_queue_scans," combat_merges=",b.activity_queue_battle_merges," old_ms=",old/1000.0," new_ms=",new/1000.0)
	stress.free();root.remove_child(game);game.free();quit(0 if b.activity_queue_battle_merges>0 else 1)
