extends "res://tools/qa_formal_research_flow_dec07.gd"
func make_fire(w,p:Vector2i)->Dictionary:
	var uid:String=w.spawn("CHARMANDER",p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	w.individual.update_level(a,35)
	a.size_value=0.0;a.nature="JOLLY";a.activity="rest";a.hunger=5.0;a.thirst=5.0;a.energy=98.0;a.entertainment=0.0;a.social=25.0;a.stress=0.0;a.sleep_pressure=0.0
	return a

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	check(w.work_limits_enabled(),"production limits on")
	var at:=Vector2i(-1,-1)
	for y in range(game.cell.y-15,game.cell.y+16):
		for x in range(game.cell.x-15,game.cell.x+16):
			var q:=Vector2i(x,y)
			if w.distance(q,game.cell)<5:continue
			var legal:=true
			for yy in range(4):
				for xx in range(6):
					var t:=q+Vector2i(xx,yy)
					if not w.inside(t) or not w.walkable(t) or not w.SpatialMotion.player_clear(w,t,t) or w.region_id(t)!=w.region_id(q):legal=false;break
				if not legal:break
			if legal:at=q;break
		if at.x>=0:break
	check(at.x>=0,"actual terrain for capacity test")
	if at.x<0:result();return
	var raw:Dictionary={"base":P.Capability.ID,"carrier":"cloud","mix":{"FIRE":100},"split":[],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":10,"count":4},"multi":true}
	for angle in [-40,-20,0,20,40]:raw.split.append({"angle":angle,"share":20})
	var p:=P.compile(raw)
	var groups:Array=[]
	for i in range(5):
		var origin:=at+Vector2i(2*(i%3),2*int(i/3))
		var ids:Array=[]
		for offset in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
			var a:=make_fire(w,origin+offset)
			if a.is_empty():continue
			if not P.configure(w,a,p):continue
			ids.append(a.uid)
		groups.append(ids)
		for uid in ids:
			for other in ids:
				if uid==other:continue
				w.animals[uid].relationships[other]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	check(groups.all(func(g):return g.size()==4),"twenty legitimate native actors with same five-lane recipe")
	if not groups.all(func(g):return g.size()==4):result();return
	for i in range(3):check(RT.Group.start(w,groups[i]),"four-member accepted group "+str(i))
	check(w.work_combat_count()==12,"voluntary capacity reserved at twelve")
	var before:Dictionary=w.snapshot()
	check(not RT.Group.start(w,groups[3]) and w.snapshot()==before,"voluntary capacity refusal no state mutation")
	var g:Array=groups[3]
	for i in range(1,4):
		check(w.hit(w.animals[g[i]],w.animals[g[1 if i==3 else 0]],1,false,{"hostile":true}),"actual urgent hostility edge")
	check(RT.Group.start_hostile(w,g),"urgent reserved four slots")
	check(w.work_combat_count()==16,"hard combat cap sixteen")
	g=groups[4]
	for i in range(1,4):
		check(w.hit(w.animals[g[i]],w.animals[g[1 if i==3 else 0]],1,false,{"hostile":true}),"another real hostile edge")
	before=w.snapshot()
	check(not RT.Group.start_hostile(w,g) and w.snapshot()==before,"urgent capacity denial no mutations")
	var peak:=0;var had_denial:=false;var paid:=0
	for i in range(110):
		w.advance_realtime(w.Motor.DT)
		peak=maxi(peak,w.work_carrier_count())
		if w.work_carrier_deferred>0:had_denial=true
		for e in w.recent_events("rt_move_released"):
			if e.data.get("program",{})==p:paid+=1
		if had_denial and w.work_carrier_count()>=15:break
	check(peak>=15 and peak<=24 and had_denial,"actual paid multi-carrier saturation")
	check(paid>0,"actual releases happened")
	var denied:=false
	for sid in w.duels:
		var session:Dictionary=w.duels[sid]
		if session.get("hostile",false):continue
		for uid in session.ids:
			var a:Dictionary=w.animals[uid];var m:Dictionary=session.rt.motors[uid]
			if m.phase!="ready" or not m.attack.is_empty():continue
			var b:Dictionary=w.animals.get(m.opponent,{})
			if b.is_empty():continue
			var energy:=RT.Stamina.state(a)
			var debit:int=w.recent_events("rt_move_released").size()
			var old:int=w.work_carrier_deferred
			var ok:=RT.arm(w,session,a,b)
			if not ok and w.work_carrier_deferred>old:
				check(RT.Stamina.state(a)==energy and w.recent_events("rt_move_released").size()==debit,"real denied arm does not debit")
				denied=true;break
		if denied:break
	check(denied,"actual arm refusal observed")
	check(clone(w)!=null,"saturated state restores")
	for sid in w.duels.keys():Combat.finish(w,sid,"interrupted")
	check(w.work_combat_count()==0 and w.work_carrier_count()==0,"paid battles settle and release capacity")
	check(clone(w)!=null,"settled receipts restore")
	print("WORK_CAPACITY_QA ",count-failed,"/",count," peak=",peak," deferrals=",w.work_carrier_deferred)
	root.remove_child(game);game.free();result()
