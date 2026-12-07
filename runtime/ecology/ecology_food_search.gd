extends RefCounted
## Bounded information-gathering goal, using the existing donor BFS and
## physical navigation. A failed search never grants food, HP or energy.
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
const RADIUS:=8
const HISTORY:=8
const TIMEOUT:=90

static func valid_cell(w,p:Variant)->bool:
	return p is Array and p.size()==2 and w.Combat.integral(p[0]) and w.Combat.integral(p[1]) and w.inside(w.pos(p))

static func valid(w,a:Dictionary,now:int)->bool:
	if not a.has("forage_search"): return true
	var s:Variant=a.forage_search
	if not s is Dictionary or not s.get("history") is Array or s.history.size()>HISTORY: return false
	if not s.history.all(func(p):return valid_cell(w,p)): return false
	if not s.has("goal"): return s.size()==1
	return s.size()==3 and valid_cell(w,s.goal) and w.Combat.integral(s.get("until")) and s.until>=0 and s.until<=now+TIMEOUT

static func abandon(a:Dictionary)->void:
	if not a.has("forage_search"): return
	var s:Dictionary=a.forage_search
	if s.has("goal"):
		s.history.append(s.goal.duplicate())
		if s.history.size()>HISTORY: s.history.pop_front()
		s.erase("goal"); s.erase("until")

static func seek(w,a:Dictionary)->bool:
	if not w.expanded_formal_kanto or not w.Profiles.mobile(a) or a.has("rt_space") or a.has("rt_walk") or a.has("rt_air") or a.has("underground") or w.duel_of(a.uid)!="" or w.Defense.active(a): return false
	if a.energy<12: return false
	if a.attached!="":
		var before:String=a.attached
		w.approach(a,{},"fly" if w.Profiles.flies(a) else "crawl")
		return a.has("rt_space") or a.has("rt_walk") or a.attached!=before
	if not a.has("forage_search"): a.forage_search={"history":[]}
	var s:Dictionary=a.forage_search
	var here:Vector2i=w.pos(a.cell)
	if s.has("goal") and (w.pos(s.goal)==here or w.minute>=int(s.until)): abandon(a)
	var wet:bool=w.Profiles.aquatic_resident(a)
	var flying:bool=w.Profiles.flies(a)
	var blocked:Dictionary=w.ground_blockers(a.uid)
	var prior:Dictionary={}
	if wet: prior=Reach.water_routes(w,here,blocked,RADIUS)
	if not s.has("goal"):
		var candidates:Dictionary={}
		if wet: candidates=prior
		elif flying:
			for y in range(-RADIUS,RADIUS+1):
				for x in range(-RADIUS,RADIUS+1):
					var p:=here+Vector2i(x,y)
					if absi(x)+absi(y)<=RADIUS and w.walkable(p) and not blocked.has(w.key(p)): candidates[p]=true
		else: candidates=Reach.distances(w,here,RADIUS,blocked)
		var best:=Vector2i(-1,-1); var score:=-INF
		for p in candidates:
			var d:int=w.distance(here,p)
			if d<3 or p==w.player_obstacle: continue
			var novelty:float=RADIUS
			for old in s.history: novelty=minf(novelty,float(w.distance(w.pos(old),p)))
			var value:float=novelty*4.0+d+float(posmod(w.Entities.hash_cell(w,p,int(a.personal_id)%997),100))/100.0
			if value>score: score=value; best=p
		if best.x<0: return false
		s.goal=w.xy(best); s.until=w.minute+TIMEOUT
		w.event("forage_search_started",a.uid,{"goal":s.goal.duplicate()})
	var goal:Vector2i=w.pos(s.goal)
	if wet:
		if not prior.has(goal): prior=Reach.water_routes(w,here,blocked,RADIUS*2)
		var path:=Reach.path_from(prior,here,goal)
		if not path.is_empty() and w.Motor.queue_ground(w,a,path[0],"swim"): return true
	else:
		var before:Vector3=w.Motor.point3(w,a)
		if w.approach(a,{"id":"","goal":goal},"fly" if flying else "crawl"): return true
		if a.has("rt_space") or a.has("rt_walk") or w.Motor.point3(w,a).distance_to(before)>0.001: return true
	abandon(a)
	return false
