extends SceneTree
const VM=preload("res://runtime/ecology/ecology_skill_vm.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	var codes:Array=[
		[{"op":"near","distance":28},{"op":"velocity","percent":10},{"op":"turn","degrees":45},{"op":"wait","ticks":2},{"op":"turn","degrees":-90},{"op":"track","rate":10}],
		[{"op":"anchor"},{"op":"wait","ticks":20},{"op":"resume"},{"op":"accelerate","rate":100,"percent":80},{"op":"reflect","count":2}],
		[{"op":"parallel","lanes":[[{"op":"turn","degrees":45},{"op":"wait","ticks":5}],[{"op":"velocity","percent":50},{"op":"wait","ticks":3}]]},{"op":"shape","form":"cloud"},{"op":"contact_off"},{"op":"wait","ticks":3},{"op":"contact_on"}]
	]
	var checks:=0;var old_us:=0;var new_us:=0
	for source in codes:
		var code:Array=VM.compile(source)
		if code.is_empty():print("VM_FIXTURE_INVALID ",source);quit(1);return
		for spatial in [false,true]:
			var origin:Variant=Vector3(64,64,32) if spatial else Vector2(64,64)
			var heading:Variant=Vector3.RIGHT if spatial else Vector2.RIGHT
			var trace:Dictionary={"targets":[],"sensors":[],"bounces":[]}
			for age in range(1,61):
				trace.targets.append([64+age%20,64+age%5,32] if spatial else [64+age%20,64+age%5])
				trace.sensors.append({"target_speed":float(age)})
				if age==24:trace.bounces.append({"age":24,"normal":[-1,0,0] if spatial else [-1,0]})
				if age==35:trace.targets[5]=[86,84,32] if spatial else [86,84]
				for requested in [age-1,age,age]:
					var stamp:=Time.get_ticks_usec();var old:=VM.sample_spatial(code,"ball",origin,heading,requested,trace);old_us+=Time.get_ticks_usec()-stamp
					stamp=Time.get_ticks_usec();var new:=VM.sample_cached(code,"ball",origin,heading,requested,trace);new_us+=Time.get_ticks_usec()-stamp
					if old!=new:print("VM_CHECKPOINT_DIFF ",spatial," ",age," ",requested," ",old," ",new);quit(1);return
					checks+=1
	print("VM_CHECKPOINT_EXACT checks=",checks," hits=",VM.checkpoint_hits," ticks_saved=",VM.checkpoint_ticks_saved," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	root.remove_child(game);game.free();quit(0 if checks==1080 and VM.checkpoint_ticks_saved>0 else 1)
