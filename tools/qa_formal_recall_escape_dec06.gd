extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-8,game.cell.y+9):
		for x in range(game.cell.x-8,game.cell.x+9):
			var q:=Vector2i(x,y)
			if w.distance(q,game.cell)<3 or not w.inside(q):continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i(2,0)].all(func(c):return w.inside(c) and w.walkable(c) and w.SpatialMotion.player_clear(w,c,c) and w.region_id(c)==w.region_id(q)):p=q;break
		if p.x>=0:break
	check(p.x>=0,"legal terrain")
	if p.x<0:result();return
	var aid:String=w.spawn("PINSIR",p,"MALE",false,[],true)
	var bid:String=w.spawn("ABRA",p+Vector2i.RIGHT,"FEMALE",false,[],true)
	check(aid!="" and bid!="","native Pinsir Abra")
	if aid=="" or bid=="":result();return
	var a:Dictionary=w.animals[aid];var b:Dictionary=w.animals[bid]
	for row in [a,b]:
		row.activity="rest";row.hunger=5;row.thirst=5;row.energy=98;row.stress=0;row.sleep_pressure=0;row.size_value=0.5
	print("NATIVE ",a.moves," ",b.moves," cells ",a.cell," ",b.cell)
	check(b.moves.size()==1 and b.moves[0].id=="TELEPORT","native Abra learnset")
	check(w.hit(a,b,1,false,{"hostile":true}),"real initial hostility")
	check(w.Realtime.Group.start_hostile(w,[aid,bid]),"hostile encounter")
	var sid:String=w.duel_of(aid)
	if sid=="":result();return
	var s:Dictionary=w.duels[sid];var escape:Dictionary={};var paid:=false
	print("CHOICES ",w.Realtime.Program.native_combat_choices(w,s,b)," selected ",w.Realtime.Program.selected(w,s,b))
	for i in range(600):
		w.advance_realtime(w.Motor.DT)
		for row in w.events:
			if row.uid==bid and row.data.get("session")==sid:
				if row.kind=="rt_move_released" and row.data.move=="TELEPORT":paid=true
				if row.kind=="battle_action" and row.data.get("effect")=="space":escape=row
		if not escape.is_empty() or not w.duels.has(sid):break
	check(paid,"Abra autonomously pays Teleport")
	check(not escape.is_empty() and w.Motor.unpack(escape.data.rt.space.from).distance_to(w.Motor.unpack(escape.data.rt.space.to))>=15.99,"real spatial escape")
	check(clone(w)!=null,"teleport snapshot restores")
	var owner:=T.PLAYER
	check(T.register(w,owner,10),"native trainer")
	T.bind(w,a,owner,"POKEBALL",false)
	var stand:=Vector2i(-1,-1)
	for d in w.DIRS:
		var q:Vector2i=w.pos(a.cell)+d*2
		if w.inside(q) and w.walkable(q) and w.SpatialMotion.player_clear(w,q,q) and T.contact(w,owner,q,a,6):stand=q;break
	check(stand.x>=0,"legal recall range")
	if stand.x<0:result();return
	if w.duels.has(sid):
		var r:=T.recall_result(w,owner,stand,aid)
		print("RECALL COMBAT ",r)
		check(r.ok and T.contained(a) and w.duel_of(aid)=="" and not w.duels.has(sid),"active battle recall settles")
	else:check(T.recall(w,owner,stand,aid),"recall after escape")
	check(clone(w)!=null,"contained snapshot restores")
	check(T.release_actor(w,owner,stand,aid),"release same actor")
	var walking:=false
	for d in w.DIRS:
		var q:Vector2i=w.pos(a.cell)+d
		if w.Motor.queue_ground(w,a,q,"crawl"):walking=true;break
	check(walking and a.has("rt_walk"),"native walking before recall")
	var hp:int=a.hp;var energy:float=a.energy
	var r:=T.recall_result(w,owner,stand,aid)
	print("RECALL WALK ",r)
	check(r.ok and T.contained(a) and not a.has("rt_walk"),"walking recall")
	check(a.hp==hp and a.energy==energy and T.team(w,owner)==[aid],"identity and vitality retained")
	check(clone(w)!=null,"walking recall snapshot restores")
	# Exercise the real input-facing toggle, including the rejection text.
	check(game.load_map(w.region_id(stand),stand,2),"formal player recall location")
	w=game.ecology;a=w.animals[aid]
	var release:Dictionary=game.trainer_action("toggle",aid)
	check(release.get("ok",false) and not T.contained(a),"formal V release")
	var b2:=near(w,a)
	var c2:=near(w,b2) if not b2.is_empty() else {}
	check(not b2.is_empty() and not c2.is_empty(),"two additional real opponents")
	if not b2.is_empty() and not c2.is_empty():
		var edges:bool=w.hit(a,b2,1,false,{"hostile":true}) and w.hit(b2,c2,1,false,{"hostile":true})
		check(edges and w.Realtime.Group.start_hostile(w,[aid,b2.uid,c2.uid]),"three-way native hostile encounter")
		var group:String=w.duel_of(aid)
		if group!="":
			var gs:Dictionary=w.duels[group]
			# Wait until a paid attack from the other two participants exists.
			for i in range(180):
				w.advance_realtime(w.Motor.DT)
				if not w.duels.has(group):break
				if not gs.rt.motors[b2.uid].attack.is_empty() or not gs.rt.motors[c2.uid].attack.is_empty():break
			check(w.duels.has(group) and (not gs.rt.motors[b2.uid].attack.is_empty() or not gs.rt.motors[c2.uid].attack.is_empty()),"other combatant already paid an attack")
			var gresult:Dictionary=game.trainer_action("toggle",aid)
			print("GROUP RECALL ",gresult)
			check(gresult.get("ok",false),"formal recall accepted during group")
			for i in range(240):
				if T.contained(a):break
				w.advance_realtime(w.Motor.DT)
			check(T.contained(a) and w.duel_of(aid)=="","one recall request completes")
			check(w.duel_of(b2.uid)!="" and w.duel_of(b2.uid)==w.duel_of(c2.uid),"remaining pair continues")
			check(clone(w)!=null,"group recall canonical snapshot restores")
	game.queue_free();await process_frame;result()
func near(w,a:Dictionary)->Dictionary:
	for d in w.DIRS:
		var p:Vector2i=w.pos(a.cell)+d
		if not w.inside(p) or not w.walkable(p) or not w.SpatialMotion.landing_clear(w,a,p):continue
		var other:=actor(w,p,15,"TACKLE")
		if not other.is_empty() and w.pos(other.cell)==p:return other
	return {}
