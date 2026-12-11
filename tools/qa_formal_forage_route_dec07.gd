extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var w=S.model("4,3")
	w.setup(int(S.Atlas.tile("4,3").seed))
	w.next_uid=S.Atlas.initial_uid("4,3")
	w.minute=480
	var at:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_forager","species_id":"CHARMANDER","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(4,70):
		for x in range(4,120):
			var q:=Vector2i(x,y)
			if not range(7).all(func(i):return w.walkable(q+Vector2i(i,0)) and w.SpatialMotion.landing_clear(w,probe,q+Vector2i(i,0))):continue
			at=q;break
		if at.x>=0:break
	check(at.x>=0,"real seven-cell unobstructed terrain")
	if at.x<0:result();return
	var uid:String=w.spawn("CHARMANDER",at,"MALE",false,[],true)
	check(uid!="","native hungry forager")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid]
	a.hunger=65.0;a.thirst=5.0;a.energy=95.0;a.activity="rest"
	var start_h:float=a.hunger;var start_e:float=a.energy
	var goal:=at+Vector2i(6,0)
	check(w.FoodSearch.navigate_to(w,a,goal),"existing real search job queues movement")
	check(a.get("rt_walk",{}).get("forage_goal",[])==w.xy(goal),"committed route retains its exact search goal")
	var copy=S.model("4,3")
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"in-flight forage goal restores")
	var bad:Dictionary=w.snapshot()
	bad.animals[uid].rt_walk.forage_goal=w.xy(goal+Vector2i(1,0))
	var rejected=S.model("4,3")
	check(not rejected.restore(bad),"forged search destination rejected")
	var reached_minute:=-1
	for i in range(480):
		w.advance_realtime(w.Motor.DT)
		if w.pos(a.cell)==goal and not a.has("rt_walk") and not a.has("rt_space"):
			reached_minute=w.minute;break
	check(reached_minute==480,"all six actual edges completed before next biology tick")
	check(a.hunger>start_h and a.energy<start_e,"search pays actual movement cost without food")
	check(w.recent_events("meat_eaten").is_empty(),"search never credits food")
	var resumed:Dictionary=copy.animals.get(uid,{})
	var resumed_minute:=-1
	if not resumed.is_empty():
		for i in range(480):
			copy.advance_realtime(copy.Motor.DT)
			if copy.pos(resumed.cell)==goal and not resumed.has("rt_walk") and not resumed.has("rt_space"):
				resumed_minute=copy.minute;break
	print("FORAGE_RESUME_DIAG minute=",resumed_minute," current=",copy.minute," cell=",resumed.get("cell")," energy=",resumed.get("energy")," state=",resumed.get("rt_walk",{})," goal=",resumed.get("forage_search",{})," target=",resumed.get("target",""))
	check(resumed_minute==reached_minute and absf(float(resumed.get("energy",0))-float(a.energy))<0.001,"restored in-flight route completes with equal physical cost")
	print("FORAGE_ROUTE_QA reached=",reached_minute," goal=",goal," cell=",a.cell," hunger=",a.hunger," energy=",a.energy)
	result()
