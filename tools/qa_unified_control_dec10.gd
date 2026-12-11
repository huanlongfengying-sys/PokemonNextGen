extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	Engine.max_fps=60
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var choice:Dictionary={};var probe:Dictionary=g.player_native_actor()
	probe.size_value=0.5
	for c in w.caves.values():
		if c.kind!="mountain":continue
		for e in c.portals:
			var q:Vector2i=w.pos(e.surface);var inside:Vector2i=w.pos(e.inside)
			if e.open and not e.get("aquatic",false) and e.width>=w.Caves.required_width(probe) and w.SpatialMotion.player_clear(w,q,q) and not w.Caves.occupied(w,c.id,inside):
				choice={"cave":c.id,"portal":e};break
		if not choice.is_empty():break
	check(not choice.is_empty(),"actual cave portal")
	if choice.is_empty():result();return
	var mouth:Vector2i=w.pos(choice.portal.surface)
	check(g.load_map(w.region_id(mouth),mouth,2) and g.activate_native_avatar(),"native actor on portal")
	if not g.native_avatar.active():result();return
	var uid:String=g.native_avatar.uid;var a:Dictionary=w.animals[uid]
	check(g.mountain_portal() and a.has("underground"),"actual native cave entry")
	if not a.has("underground"):result();return
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("ORANBERRY",1);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	a.hunger=55.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0;a.human_due=w.minute
	g.native_avatar.publish(g);g.player_auto_toggle()
	check(g.auto_player.enabled and not w.Realtime.Command.directly_controlled(w,a),"cave toggle releases same control")
	w.tick();g.native_avatar.sync_view(g)
	check(a.has("underground") and w.recent_events("human_task_receipt").any(func(e):return e.uid==uid and e.data.task=="consume:ORANBERRY" and e.data.ok),"native cave scheduler eats actual bag item")
	a.hunger=0.0;a.thirst=0.0;a.energy=100.0;a.sleep_pressure=0.0;a.human_due=w.minute
	w.tick();g.native_avatar.sync_view(g)
	check(not a.has("underground") and g.cell==mouth and g.native_avatar.uid==uid,"autonomous native cave exit updates scene")
	g.player_auto_manual()
	check(w.Realtime.Command.directly_controlled(w,a) and w.HumanNPC.owner(a)==w.Trainer.PLAYER,"manual resumes same body and bag after exit")
	root.remove_child(g);g.free();await process_frame
	g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	w=g.ecology;w.minute=720
	var stand:=Vector2i(-1,-1);var near:=Vector2i.ZERO;var far:=Vector2i.ZERO
	for y in range(g.cell.y-8,g.cell.y+9):
		for x in range(g.cell.x-8,g.cell.x+9):
			var p:=Vector2i(x,y)
			for d in w.DIRS:
				if [p,p+d,p+d*2].all(func(q):return w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and w.region_id(q)==w.region_id(p)):
					stand=p;near=p+d;far=p+d*2;break
			if stand.x>=0:break
		if stand.x>=0:break
	check(stand.x>=0,"actual three-body arena")
	if stand.x<0:result();return
	check(g.load_map(w.region_id(stand),stand,2) and g.activate_native_avatar(),"native player in arena")
	if not g.native_avatar.active():result();return
	uid=g.native_avatar.uid;a=w.animals[uid]
	w.individual.update_level(a,25);a.hp=w.Vitals.maximum(a);a.energy=100.0;g.native_avatar.publish(g)
	var first:String=w.spawn("CATERPIE",near,"MALE",false,[],true)
	var second:String=w.spawn("CATERPIE",far,"FEMALE",false,[],true)
	check(first!="" and second!="","two native opponents")
	if first=="" or second=="":result();return
	for id in [first,second]:
		var b:Dictionary=w.animals[id];w.individual.update_level(b,20);b.hp=w.Vitals.maximum(b);b.energy=100.0;b.size_value=0.5;b.hunger=0.0;b.thirst=0.0
	var P=w.Realtime.Program;var hand:Dictionary=g.Human.basic(P,"hand");var foot:Dictionary=g.Human.basic(P,"foot")
	check(P.configure_chain(w,a,{"mode":"sequence","steps":[{"when":"always","recipe":hand},{"when":"always","recipe":foot}]}),"physical chain configured")
	var edges:Array=[]
	for id in [first,second]:
		var edge={"source":uid,"target":id,"self_intent":true};edges.append(edge);w.event("actor_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,first,second],true,edges),"native hostile group admission")
	var sid:String=w.duel_of(uid)
	if sid=="":result();return
	var s:Dictionary=w.duels[sid];var m:Dictionary=s.rt.motors[uid]
	check(m.opponent==first,"nearest opponent initially selected")
	check(g.native_avatar.attack(g,second,"chain"),"player chain issued to second opponent")
	check(m.get("trainer_order",{}).get("target","")==second,"chain persists explicit target")
	check(w.Realtime.Command.decision(w,s,a,w.animals[first],m,"attack")=="hold","chain cannot attack wrong opponent")
	w.Realtime.Group.step(w,s)
	check(m.opponent==second,"actual group step selects ordered opponent")
	check(w.Realtime.Group.withdraw_member(w,s,second),"ordered opponent leaves encounter")
	w.Realtime.Command.before(w,s,a,w.animals[first],m)
	check(not m.has("trainer_order") and w.recent_events("trainer_order_cancelled").any(func(e):return e.uid==uid and e.data.kind=="chain"),"lost target cancels rather than retargets")
	root.remove_child(g);g.free();result()
