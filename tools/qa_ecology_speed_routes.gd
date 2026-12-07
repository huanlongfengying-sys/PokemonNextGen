extends "res://tools/qa_ecology_continuous_space.gd"
func run()->void:
	check(Motor.speed(548)==480.0 and Motor.speed(1000)==480.0 and Motor.speed(25)>100 and Motor.speed(12)<Motor.speed(25),"nonlinear 548 reference with bounded low-level speeds")
	var w:=fixture(); var a:Dictionary={}; var flower:Dictionary={}; var goal:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"probe","species_id":"BUTTERFREE","is_egg":false,"size_value":0.5,"attached":""}
	for r in w.resources.values():
		if r.kind!="flower": continue
		var g:=w.pos(r.cell)
		for d in w.DIRS:
			var p:=g+d*4
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,g): continue
			if not Space.permits(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)): continue
			if not Space.permits(w,probe,Vector3(p.x*32,p.y*32,36),Vector3(g.x*32,g.y*32,36)): continue
			if not Space.permits(w,probe,Vector3(g.x*32,g.y*32,36),Vector3(g.x*32,g.y*32,0)): continue
			a=add(w,"BUTTERFREE",p)
			if a.is_empty(): continue
			flower=r; goal=g; break
		if not a.is_empty(): break
	check(not a.is_empty(),"real flower and four-cell flight corridor")
	if a.is_empty(): quit(1); return
	var stat:float=w.individual.stats(a).SPEED
	print("SPEED stat=",stat," old=",stat/548.0*320.0," flight=",Motor.locomotion_speed(w,a,"fly")," cruise=",Motor.locomotion_speed(w,a,"fast_fly"))
	var begin:=w.minute; var original:=location(w,a); var stock:int=flower.stock
	check(not w.approach(a,{"id":flower.id,"goal":goal},"fly") and a.has("rt_space") and a.rt_space.has("journey"),"resource flight retains final target")
	for i in range(5): w.advance_realtime(Motor.DT)
	var c:=clone(w); check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"route and fractional flight save exactly")
	var count:=5; var legal:=true; var prev:=location(w,a)
	while a.has("rt_space") and count<480:
		w.advance_realtime(Motor.DT); count+=1
		var p:=location(w,a)
		if p.distance_to(prev)>Motor.TEST_MAX_PX*Motor.DT+0.01 or Space.collision_count(w,a,p,true)>0: legal=false
		prev=p
		if c!=null: c.advance_realtime(Motor.DT)
	print("ROUTE_RESULT steps=",count," seconds=",count/60.0," links=",w.totals.get("continuous_route_links",0)," distance=",original.distance_to(prev)," end=",prev," minute=",w.minute," target=",goal)
	check(legal and not a.has("rt_space") and w.pos(a.cell)==goal and not Space.airborne(a) and w.minute==begin and w.totals.get("continuous_route_links",0)>=4,"takeoff, multiple edges and landing complete in a single biological interval")
	check(flower.stock==stock,"route alone cannot consume food")
	check(c!=null and norm(c.snapshot())==norm(w.snapshot()),"mid-journey reload produces identical chained flight")
	print("SPEED_ROUTES_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
