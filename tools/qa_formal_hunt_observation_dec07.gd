extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var w=S.model("4,3")
	w.setup(int(S.Atlas.tile("4,3").seed))
	w.next_uid=S.Atlas.initial_uid("4,3")
	w.minute=480
	var at:=Vector2i(-1,-1)
	var last:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_search","species_id":"CHARMANDER","is_egg":false,"size_value":0.5,"attached":""}
	for r in w.resources.values():
		if r.kind!="tree":continue
		var c:Vector2i=w.pos(r.cell)
		if w.walkable(c):continue
		for d in w.DIRS:
			var q:Vector2i=c+d*4
			if w.walkable(q) and w.SpatialMotion.landing_clear(w,probe,q):
				at=q;last=c;break
		if at.x>=0:break
	check(at.x>=0,"native tree blocks original sighting cell")
	if at.x<0:result();return
	var id:String=w.spawn("CHARMANDER",at,"MALE",false,[],true)
	check(id!="","actual search actor")
	if id=="":result();return
	var a:Dictionary=w.animals[id]
	a.hunger=65.0;a.thirst=5.0;a.energy=95.0
	var old:float=a.hunger
	# Controlled sighting record, no target position, no prey spawned or moved.
	var memory:Dictionary={"last_seen":w.xy(last)}
	check(w.Birds.search_last_seen(w,a,memory),"find alternative physical observation stand")
	var goal:Vector2i=w.pos(a.get("forage_search",{}).get("goal",[-1,-1]))
	check(goal!=last and w.distance(goal,last)<=3 and w.walkable(goal),"stand is real and near remembered point")
	for i in range(480):
		w.advance_realtime(w.Motor.DT)
		if w.pos(a.cell)==goal and not a.has("rt_walk") and not a.has("rt_space"):break
	check(w.pos(a.cell)==goal and a.energy<95.0 and a.hunger>=old,"actual paid movement reaches observation point")
	check(w.recent_events("hunt_contact_started").is_empty() and w.recent_events("meat_eaten").is_empty(),"search grants neither combat nor food")
	var first:Vector2i=goal
	check(w.Birds.search_last_seen(w,a,memory),"search another point rather than remain stuck")
	var next:Vector2i=w.pos(a.get("forage_search",{}).get("goal",[-1,-1]))
	check(next!=first and first in a.forage_search.history.map(func(v):return w.pos(v)),"observed stand enters bounded failure memory")
	var copy=S.model("4,3")
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"observation route and memory restore")
	print("HUNT_OBSERVATION_QA origin=",at," blocked=",last," first=",first," next=",next)
	result()
