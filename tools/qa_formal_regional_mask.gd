extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	if w==null or not preload("res://tools/qa_formal_founder_policy.gd").valid(w):quit(1);return
	var mismatches:=0;var old_usec:=0;var new_usec:=0;var checks:=0
	var expected:int=w.animals.values().filter(func(a):return w.Profiles.mobile(a)).size()
	for a in w.animals.values():
		if not w.Profiles.mobile(a):continue
		var t:=Time.get_ticks_usec();var old:Dictionary=w.SpatialMotion.ground_mask(w,a,false);old_usec+=Time.get_ticks_usec()-t
		t=Time.get_ticks_usec();var new:Dictionary=w.SpatialMotion.ground_mask(w,a,true);new_usec+=Time.get_ticks_usec()-t
		if old!=new:mismatches+=1;print("MASK_MISMATCH ",a.uid)
		checks+=1
	print("REGIONAL_MASK checks=",checks," mismatches=",mismatches," old_ms=",old_usec/1000.0," new_ms=",new_usec/1000.0)
	root.remove_child(game);game.free();quit(0 if mismatches==0 and checks==expected and expected>0 else 1)
