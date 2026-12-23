extends "res://tools/qa_ecology_active_search_raid.gd"
func run()->void:
	var w:=large()
	var actors:Array=[]
	for y in range(10,66,3):
		for x in range(10,66,3):
			if actors.size()>=64:break
			var p:=Vector2i(x,y)
			if not w.walkable(p) or not w.walkable(p+Vector2i.RIGHT) or w.resource_at(p)!="":continue
			var a:=native_actor(w,["CATERPIE","RATTATA","PIDGEY"][actors.size()%3],p)
			if a.is_empty():continue
			if w.Motor.queue_ground(w,a,p+Vector2i.RIGHT,"crawl"):actors.append(a.uid)
		if actors.size()>=64:break
	check(actors.size()>=32,"native legal walkers")
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var before:Array=[];var after:Array=[];var exact:=true
	# Repeat same admitted jobs, directly exercising the existing fixed-step
	# movement owner, without unrelated ecology or presentation time.
	for sample in range(3):
		var a:=large();var b:=large()
		if not a.restore(state) or not b.restore(state):quit(2);return
		a.set_meta("exact_walk_profile",false);b.set_meta("exact_walk_profile",true)
		var times:Array=[0,0]
		for i in range(30):
			for j in ([0,1] if sample%2==0 else [1,0]):
				var model:Model=a if j==0 else b
				var t:=Time.get_ticks_usec()
				for uid in actors:
					model.Motor.advance_walk(model,model.animals[uid])
				times[j]+=Time.get_ticks_usec()-t
			exact=exact and a.snapshot()==b.snapshot()
			if not exact:break
		before.append(times[0]);after.append(times[1])
		if not exact:break
	before.sort();after.sort()
	check(exact,"all paid movement snapshots identical")
	print("MOTOR_PROFILE_AB ",JSON.stringify({"walkers":actors.size(),"exact":exact,"old_us":before,"new_us":after}))
	quit(0 if failures.is_empty() else 1)
