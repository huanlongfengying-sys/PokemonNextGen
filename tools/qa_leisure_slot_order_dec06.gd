extends SceneTree
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	if w==null:quit(1);return
	var snapshot:Dictionary=w.snapshot()
	var count:=0;var found:=0;var old_us:=0;var new_us:=0;var old_paths:=0;var new_paths:=0
	for a in w.animals.values():
		if not w.Profiles.mobile(a) or w.Profiles.aquatic_resident(a):continue
		for offset in [Vector2i.ZERO,Vector2i(3,0),Vector2i(-3,2)]:
			var center:Vector2i=w.pos(a.cell)+offset
			if not w.inside(center):continue
			var s:Dictionary={"center":w.xy(center),"mode":"dance" if count%2==0 else "chat","members":{}}
			for b in w.animals.values():
				if b.uid!=a.uid and w.distance(w.pos(b.cell),center)<=8:
					s.members[b.uid]={"slot":b.cell}
					break
			w.set_meta("exact_ordered_leisure_slot",false)
			var q:int=w.path_queries
			var t:=Time.get_ticks_usec()
			var old:Array=w.Leisure.slot_for(w,s,a)
			old_us+=Time.get_ticks_usec()-t;old_paths+=w.path_queries-q
			w.set_meta("exact_ordered_leisure_slot",true)
			q=w.path_queries;t=Time.get_ticks_usec()
			var new:Array=w.Leisure.slot_for(w,s,a)
			new_us+=Time.get_ticks_usec()-t;new_paths+=w.path_queries-q
			if old!=new:print("SLOT_DIFF ",a.uid," ",old," ",new);quit(1);return
			count+=1
			if not new.is_empty():found+=1
	var same:bool=snapshot==w.snapshot()
	print("LEISURE_SLOT_EXACT checks=",count," found=",found," old_paths=",old_paths," new_paths=",new_paths," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0," snapshot_equal=",same)
	root.remove_child(game);game.free();quit(0 if count>=100 and found>0 and new_paths<old_paths and same else 1)
