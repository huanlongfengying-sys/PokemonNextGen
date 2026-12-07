extends "res://tools/qa_formal_wild_end.gd"
const C=preload("res://runtime/ecology/ecology_competition.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
func make(w,species:String,p:Vector2i)->Dictionary:
	var uid:String=w.spawn(species,p,"FEMALE",false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid]
	w.individual.update_level(a,20)
	var u=w.individual.unit(a);u.learn_move("TACKLE",0)
	a.moves=a.moves.filter(func(x):return x.id=="TACKLE")
	a.size_value=0.0;a.nature="BRAVE";a.age=4320;a.stage_age=4320;a.activity="rest";a.hunger=30.0;a.thirst=5.0;a.energy=98.0;a.entertainment=90.0;a.social=90.0;a.stress=0.0;a.sleep_pressure=0.0
	return a
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame
	var w=game.ecology
	var at:=Vector2i(-1,-1);var resource:Dictionary={}
	for r in w.resources.values():
		if r.kind!="seed":continue
		var q:Vector2i=w.pos(r.cell)
		if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>25:continue
		if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.ONE].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t) and w.region_id(t)==w.region_id(q)):
			at=q;resource=r;break
	check(at.x>=0,"actual finite seed venue")
	if at.x<0:result();return
	var aa:=make(w,"PIKACHU",at);var ab:=make(w,"PIKACHU",at+Vector2i.DOWN)
	var ba:=make(w,"RATTATA",at+Vector2i.RIGHT);var bb:=make(w,"RATTATA",at+Vector2i.ONE)
	check(not aa.is_empty() and not ab.is_empty() and not ba.is_empty() and not bb.is_empty(),"four actual bodies")
	if aa.is_empty() or ab.is_empty() or ba.is_empty() or bb.is_empty():result();return
	for pair in [[aa,ab],[ba,bb]]:
		pair[0].relationships[pair[1].uid]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		pair[1].relationships[pair[0].uid]=pair[0].relationships[pair[1].uid].duplicate(true)
		check(w.Tribes.create(w,pair[0],pair[1])!="","real tribe forms")

	# Deliberately arranged unit fixture; NOT a natural-war acceptance.
	var groups:Array=[]
	for pair in [[aa,ab],[ba,bb]]:
		var g:Dictionary=w.tribes[w.Tribes.group_of(w,pair[0].uid)]
		w.Tribes.elect(w,g)
		groups.append(g)
	w.minute+=120
	for g in groups:
		w.Tribes.elect(w,g)
		check(g.leader!="","leader elected")
		if g.leader=="":result();return
		g.territory=w.xy(w.Tribes.territory(w,g))
	# Give each existing body a legal staging cell outside the watch radius.
	# The actual mission, not this setup, must move it back to the boundary.
	for a in [aa,ab,ba,bb]:
		var old:Vector2i=w.pos(a.cell)
		for d in [Vector2i(0,3),Vector2i(0,-3),Vector2i(3,0),Vector2i(-3,0)]:
			var q:Vector2i=old+d
			if w.walkable(q) and w.Motor.clear(w,a,w.Motor.point(a),Vector2(q)*32.0):
				a.cell=w.xy(q);a.erase("rt_position");break
	var before:int=int(resource.stock)
	for g in groups:
		check(w.Tribes.plan_border(w,g),"shared food territory schedules collective patrol")
		if g.get("mission",{}).is_empty():result();return
		check(g.mission.slots.size()==2 and g.mission.kind=="border_watch","all two household members take part")
	check(int(resource.stock)==before and w.duels.is_empty(),"planning does not fabricate shortage or war")
	var copy=clone(w)
	check(copy!=null,"active patrol restores")
	var arrived:=false
	var moved:=0
	for i in range(20):
		for g in groups:
			w.Tribes.advance_mission(w,g)
		for j in range(360):
			for a in [aa,ab,ba,bb]:
				var old:Vector2=w.Motor.point(a)
				if a.has("rt_walk"):w.Motor.advance_walk(w,a)
				if w.Motor.point(a)!=old:moved+=1
		if groups.all(func(g):return g.get("mission",{}).get("watch",0)>0):
			arrived=true;break
		w.minute+=5
	check(arrived and moved>0,"actual collective motor travel and arrival")
	print("BORDER_FIXTURE ",JSON.stringify({"moved":moved,"groups":groups}))
	if not arrived:result();return
	check(w.Tribes.border_arrived(w,aa) and not w.Tribes.border_claim(w,aa,ba).is_empty(),"physical shared boundary claim")
	C.tick(w)
	check(w.recent_events("competition_warning").size()>0 and w.duels.is_empty(),"boundary warning precedes combat")
	w.minute+=5
	C.tick(w)
	var sid:String=w.duel_of(aa.uid)
	check(sid!="" and w.Realtime.Group.ecological_contest(w.duels[sid]),"collective patrol escalates via normal competition scheduler")
	if sid!="":
		var declaration:Dictionary=C.group_claim(w,w.duels[sid])
		check(groups.all(func(g):return g.mission.is_empty()),"duty ownership handed to actual battle")
		var copy2=clone(w)
		check(copy2!=null,"post-patrol war restores")
		for i in range(1800):
			w.advance_realtime(w.Motor.DT)
			if copy2!=null:copy2.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid):break
		var hits:Array=w.recent_events("hit").filter(func(e):return e.data.get("session")==sid)
		var paid:Array=w.recent_events("rt_move_released").filter(func(e):return e.data.session==sid)
		check(not hits.is_empty() and not paid.is_empty() and not w.duels.has(sid),"actual paid war concludes")
		check(hits.all(func(e):return (e.uid in declaration.sides[0] and e.data.attacker in declaration.sides[1]) or (e.uid in declaration.sides[1] and e.data.attacker in declaration.sides[0])),"no friendly fire")
		check(copy2!=null and copy2.snapshot()==w.snapshot() and clone(w)!=null,"war replay identical")
		print("BORDER_BATTLE ",JSON.stringify({"paid":paid.size(),"hits":hits.size(),"result":w.recent_events("tribe_conflict_ended")}))

	root.remove_child(game);game.free();result()
