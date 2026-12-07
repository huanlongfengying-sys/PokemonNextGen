extends "res://tools/qa_formal_environment039.gd"
func run()->void:
	start(); await process_frame
	var w=game.ecology
	var chosen:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree" and int(str(r.id).get_slice(":",1))>=100: chosen=r; break
	check(not chosen.is_empty(),"actual generated forest tree")
	if not chosen.is_empty():
		var p:Vector2i=w.pos(chosen.cell)
		for d in w.DIRS:
			if w.walkable(p+d): p+=d; break
		check(game.load_map(Model.region_id(p),p,2),"generated forest region opens")
		await process_frame
		check(game.ecology_view.plants.has(chosen.id),"new rooted tree has actual sprite")
		await capture("environment046_forest")
	var a:Dictionary={}; var goal:=Vector2i(-1,-1)
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			var q:Vector2i=p+d*2
			if w.Entities.water_depth(w,q)<2: continue
			var observer:=Vector2i(-1,-1)
			for offset in [Vector2i(-3,0),Vector2i(3,0),Vector2i(0,-3),Vector2i(0,3),Vector2i(-2,-2),Vector2i(2,2)]:
				var candidate:Vector2i=p+offset
				if w.walkable(candidate) and Model.region_id(candidate)==Model.region_id(p):
					observer=candidate; break
			if observer.x<0: continue
			if not game.load_map(Model.region_id(p),observer,2): continue
			await process_frame
			var uid:String=w.spawn("RATICATE",p,"FEMALE",false,[],true)
			if uid=="": continue
			a=w.animals[uid]; a.size_value=0.0; a.energy=100.0; a.hunger=5.0; a.thirst=5.0
			if w.Motor.queue_dive(w,a,q): goal=q; break
			w.animals.erase(uid); a={}
		if goal.x>=0: break
	check(goal.x>=0,"actual main scene starts legal dive")
	if goal.x>=0:
		for i in range(2400):
			w.Motor.advance_space(w,a)
			if w.Motor.point3(w,a).z<=-6.0: break
		game.ecology_view.sync_actors(false)
		game.ecology_view.sync_realtime_actors()
		await process_frame
		var node:Node2D=game.ecology_view.actors.get(a.uid)
		check(node!=null and float(node.get_meta("physical_height",0.0))<0.0,"render uses real underwater physical position")
		if node!=null:
			game.ecology_view.animator.change(node,a,false,true)
			await process_frame
			check(node.get_node("Sprite").modulate.a<0.9,"submerged sprite has underwater treatment")
		await capture("environment046_dive")
		for i in range(2400):
			if not a.has("rt_space"): break
			w.Motor.advance_space(w,a)
		game.ecology_view.sync_actors(false)
		game.ecology_view.sync_realtime_actors()
		await process_frame
		check(not a.has("rt_space") and w.Motor.point3(w,a).z==0.0,"actual actor resurfaces")
		await capture("environment046_return")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ENV046 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
