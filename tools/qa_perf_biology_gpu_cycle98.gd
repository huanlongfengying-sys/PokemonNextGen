extends SceneTree
const Dense=preload("res://tools/qa_formal_dense_fixture.gd")
func _initialize()->void:call_deferred("run")
func percentile(values:Array,p:float)->float:
	if values.is_empty():return 0.0
	values.sort()
	return float(values[clampi(ceili(float(values.size())*p)-1,0,values.size()-1)])
func sample(enabled:bool)->Dictionary:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not Dense.prepare(game):root.remove_child(game);game.free();return {"ok":false}
	var w=game.ecology
	w.set_meta("biology_packed_admission",enabled)
	w.perf_collect=true;w.set_meta("detailed_perf",true)
	game.set_ecology_speed(10.0)
	var before:int=w.minute*480/5+w.rt_subtick
	var frames:Array=[];var times:Dictionary={};var started:=Time.get_ticks_usec();var previous:=started
	game.ecology_clock_enabled=true
	while Time.get_ticks_usec()-started<7000000:
		await process_frame
		var now:=Time.get_ticks_usec();frames.append(float(now-previous)/1000.0);previous=now
		for k in w.perf_times:times[k]=int(times.get(k,0))+int(w.perf_times[k])
		w.perf_times.clear()
	game.ecology_clock_enabled=false
	var elapsed:=float(Time.get_ticks_usec()-started)/1000000.0
	var after:int=w.minute*480/5+w.rt_subtick
	var over100:=0
	for ms in frames:
		if ms>100.0:over100+=1
	var result:Dictionary={"ok":true,"packed":enabled,"population":w.animals.size(),"seconds":elapsed,"frames":frames.size(),"actual":float(after-before)/96.0/elapsed,"minute":w.minute,"p95_ms":percentile(frames,0.95),"p99_ms":percentile(frames,0.99),"max_ms":percentile(frames,1.0),"over100":over100,"uses":int(w.get_meta("biology_packed_admission_uses",0)),"nutrition_us":int(times.get("decision_nutrition",0)),"landing_us":int(times.get("detail_landing_context",0)),"mask_us":int(times.get("detail_ground_mask",0)),"simulation_us":int(times.get("motor_execution",0))+int(times.get("realtime_combat",0))}
	root.remove_child(game);game.free();return result
func run()->void:
	if DisplayServer.get_name()=="headless":quit(1);return
	var original:Dictionary=await sample(false)
	var packed:Dictionary=await sample(true)
	print("BIO_PACK_GPU_ORIGINAL ",JSON.stringify(original))
	print("BIO_PACK_GPU_CANDIDATE ",JSON.stringify(packed))
	quit(0 if original.get("ok",false) and packed.get("ok",false) and int(packed.get("uses",0))>0 else 1)
