extends "res://tools/qa_environment045_interactions.gd"
func water_test()->void:
	var w:=fixture()
	var a:Dictionary={}
	var goal:=Vector2i(-1,-1)
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			var q:=p+d*2
			if E.water_depth(w,q)<2 or E.water_depth(w,p+d)<1: continue
			a=animal(w,"RATICATE",p)
			if a.is_empty(): continue
			if w.Motor.queue_dive(w,a,q):
				goal=q; break
			w.animals.erase(a.uid); a={}
		if goal.x>=0: break
	check(goal.x>=0,"real deep-water dive route accepted")
	if goal.x<0: return
	var start:=w.pos(a.cell)
	var min_depth:=0.0
	for i in range(2400):
		if not a.has("rt_space"): break
		w.Motor.advance_space(w,a)
		min_depth=minf(min_depth,w.Motor.point3(w,a).z)
		if min_depth< -0.1: break
	check(min_depth< -0.1 and a.has("rt_space"),"actual negative depth, not surface animation")
	check(w.Motor.water_reserved(w,goal),"active submerged path reserves its water cell")
	var copy:=clone(w)
	check(copy!=null,"submerged actor restores")
	if copy!=null:
		var forged:Dictionary=w.snapshot(); forged.animals[a.uid].rt_space.point[2]=-100.0
		check(not copy.restore(forged),"forged excessive dive rejected")
	check(settle(w,a) and w.pos(a.cell)==start and w.Motor.point3(w,a).z==0.0 and a.energy<100.0,"dive resurfaces and physically returns to shore")
	if copy!=null: check(settle(copy,copy.animals[a.uid]) and copy.pos(copy.animals[a.uid].cell)==start,"submerged save resumes actual motion")
	var probe:Dictionary=a.duplicate(true); probe.species_id="RATTATA"
	check(not w.Motor.queue_dive(w,probe,goal),"small rat cannot dive")
	var crosses:=0
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			for n in range(3,9):
				var q:=p+d*n
				if not w.walkable(q): continue
				var f:=Vector3(p.x*32,p.y*32,0); var t:=Vector3(q.x*32,q.y*32,0)
				if w.Motor.swim_valid(w,a,f,t,w.water_cells) and not w.Motor.swim_valid(w,probe,f,t,w.water_cells): crosses+=1
	check(crosses>0,"larger rat has legal water crossings unavailable to small rat")
	w=fixture(); a={}; goal=Vector2i(-1,-1)
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			for n in range(3,9):
				var q:=p+d*n
				if not w.walkable(q): continue
				var deep:=false
				for k in range(1,n):
					if E.water_depth(w,p+d*k)>1: deep=true
				if not deep: continue
				a=animal(w,"RATICATE",p)
				if a.is_empty(): continue
				if w.Motor.queue_terrain(w,a,q,"swim"):
					goal=q; break
				w.animals.erase(a.uid); a={}
			if goal.x>=0: break
		if goal.x>=0: break
	check(goal.x>=0,"actual deep-water crossing enters unified motor")
	if goal.x>=0:
		var deepest:=0
		for i in range(3600):
			if not a.has("rt_space"): break
			w.Motor.advance_space(w,a)
			var point:=w.Motor.point3(w,a)
			deepest=maxi(deepest,E.water_depth(w,Vector2i(roundi(point.x/32.0),roundi(point.y/32.0))))
		check(deepest>=2 and not a.has("rt_space") and w.pos(a.cell)==goal,"actual swimming crosses deep cells and exits")
	# An unconscious swimmer must never be restored on an invalid living water tile.
	w=fixture(); a={}; goal=Vector2i(-1,-1)
	for p0 in w.banks:
		var p:Vector2i=p0
		for d in w.DIRS:
			var q:=p+d*2
			if E.water_depth(w,q)<2: continue
			a=animal(w,"RATICATE",p)
			if a.is_empty(): continue
			if w.Motor.queue_dive(w,a,q): goal=q; break
			w.animals.erase(a.uid); a={}
		if goal.x>=0: break
	if goal.x>=0:
		for i in range(2400):
			if not a.has("rt_space"): break
			w.Motor.advance_space(w,a)
			if w.Motor.point3(w,a).z< -0.1: break
		a.hp=0; w.Motor.knockout_air(w,a)
		check(not a.alive and a.get("meat",{}).get("cause")=="drowning" and not a.has("rt_space"),"underwater knockout has a real drowning outcome")
		check(clone(w)!=null,"drowning corpse and ledger reload")
func forest_test()->void:
	var w:=world()
	var count_t:=0; var count_c:=0; var safe:=true
	for r in w.resources.values():
		if r.kind=="tree" and int(str(r.id).get_slice(":",1))>=100: count_t+=1
		elif str(r.id).contains(":forest_"): count_c+=1
		else: continue
		var p:=w.pos(r.cell)
		if w.water_cells.has(w.key(p)) or not w.soil.has(w.key(p)): safe=false
		for c in w.caves.values():
			for e in c.portals:
				if w.pos(e.surface)==p: safe=false
	check(count_t>0 and count_c>0 and safe,"noise forest adds real rooted entities outside water and portals")
	var c:=clone(w)
	check(c!=null and c.resources.size()==w.resources.size(),"forest reload does not regenerate resources")
	print("FOREST trees=",count_t," cover=",count_c)
func _initialize()->void:
	forest_test(); water_test()
	print("ENV046 ",checks," failed=",failed)
	quit(1 if failed else 0)
