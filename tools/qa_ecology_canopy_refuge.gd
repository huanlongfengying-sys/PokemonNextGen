extends "res://tools/qa_ecology_defense.gd"
func run()->void:
	var w:=fixture()
	for r in w.resources.values():
		if r.kind=="grass": r.stock=0
	var a:Dictionary={}; var target:Dictionary={}; var threat:=Vector2i(-1,-1); var previous:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="tree": continue
		for d in w.DIRS:
			var p:Vector2i=w.pos(r.cell)+d
			var t:=p+d*2; var prev:=t+d
			if not w.walkable(p) or not w.walkable(t) or not w.walkable(prev): continue
			a=larva(w,p)
			if a.is_empty(): continue
			a.size_value=0.0
			var choice:=w.Defense.canopy_choice(w,a,t)
			if not choice.is_empty() and w.pos(choice.goal)==p:
				target=choice; threat=t; previous=prev; break
			w.animals.erase(a.uid); a={}
		if not a.is_empty(): break
	check(not a.is_empty() and not target.is_empty(),"native canopy silhouette has a reachable branch with sufficient cover")
	if a.is_empty(): quit(1); return
	var uid:String=a.uid
	w.player_obstacle=threat; w.notice_player_step(previous,threat)
	w.Defense.tick(w,a)
	check(w.Defense.active(a) and a.has("rt_space") and a.attached=="" and not w.Defense.concealed(w,a),"actual climb queued without teleport or premature hiding")
	var mid:=false
	for i in range(360):
		w.advance_realtime(0.1)
		if a.has("rt_space") and Motor.unpack3(a.rt_space.point).z>5:
			mid=true
		if w.Defense.concealed(w,a): break
	check(mid and w.Defense.concealed(w,a) and a.attached==target.id and uid in w.resources[target.id].occupants,"physical ascent completes and only occupied branch grants concealment")
	if w.Defense.concealed(w,a):
		check(w.Habitat.canopy_cover(a,w.resources[a.attached],w.branch_slot(a))>=0.60,"actual crown silhouette covers at least 60 percent of bounding rectangle")
		check(not w.Defense.detectable(w,threat,a),"distant observer cannot select canopy refuge occupant")
		var c:=clone(w)
		check(c!=null and c.Defense.concealed(c,c.animals[uid]),"hidden canopy state survives save restore")
		var bad:=w.snapshot(); bad.animals[uid].defense.canopy_slot=99
		check(not w.restore(bad),"forged canopy slot rejected")
	w.player_obstacle=Vector2i(-1,-1); w.player_previous=Vector2i(-1,-1)
	for i in range(240):
		w.advance_realtime(0.1)
		if not w.Defense.active(a): break
	check(not w.Defense.active(a),"after threat absence resumes normal life")
	print("CANOPY_REFUGE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
