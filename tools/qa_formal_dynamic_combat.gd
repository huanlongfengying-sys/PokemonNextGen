extends "res://tools/qa_formal_wild_end.gd"
func near_actor(w,a:Dictionary,used:Array,move:String="TACKLE")->Dictionary:
	for dir in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
		var p:Vector2i=w.pos(a.cell)+dir
		if not w.inside(p) or not w.walkable(p) or w.region_id(p)!=w.region_id(w.pos(a.cell)) or used.has(p): continue
		if not w.SpatialMotion.landing_clear(w,a,p): continue
		var b:=actor(w,p,60,move)
		if b.is_empty(): continue
		if w.pos(b.cell)==p: return b
	return {}
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal population")
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-6,game.cell.y+7):
		for x in range(game.cell.x-6,game.cell.x+7):
			var q:=Vector2i(x,y)
			if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>5: continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.RIGHT+Vector2i.DOWN,q+Vector2i(2,0),q+Vector2i(2,1)].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(game.cell) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(z.x*32.0,z.y*32.0,8))): p=q; break
		if p.x>=0: break
	check(p.x>=0,"legal ground")
	if p.x<0: result(); return
	var a:=actor(w,p,60,"TACKLE" if "exhausted" in OS.get_cmdline_user_args() else "THUNDERSHOCK")
	if a.is_empty(): check(false,"spawn a"); result(); return
	var used:Array=[w.pos(a.cell)]
	var b:=near_actor(w,a,used,"TACKLE" if "exhausted" in OS.get_cmdline_user_args() else "THUNDERSHOCK"); check(not b.is_empty(),"second adjacent native actor")
	if b.is_empty(): result(); return
	used.append(w.pos(b.cell))
	var c:Dictionary={}
	if "exhausted" in OS.get_cmdline_user_args():
		c=near_actor(w,a,used,"THUNDERSHOCK"); check(not c.is_empty(),"third adjacent native actor")
		if c.is_empty(): result(); return
		used.append(w.pos(c.cell))
		c.energy=14.5
		check(w.hit(a,b,1,false,{"hostile":true}) and w.hit(a,c,1,false,{"hostile":true}),"native three-member hostility")
		check(w.Realtime.Group.start_hostile(w,[a.uid,b.uid,c.uid]),"low-energy participant enters actual encounter")
		var sid:String=w.duel_of(c.uid)
		if sid=="": result(); return
		for i in range(600):
			w.advance_realtime(w.Motor.DT)
			if w.duel_of(c.uid)=="": break
		check(w.events.any(func(row):return row.kind=="rt_move_released" and row.uid==c.uid and row.data.session==sid),"last paid move really released")
		check(w.events.any(func(row):return row.kind=="field_combat_detached" and row.uid==c.uid and row.data.reason=="exhausted"),"actual energy depletion detaches one actor")
		check(w.duel_of(c.uid)=="" and c.alive and c.hp>0,"same exhausted individual released to normal ecology")
		check(w.duel_of(a.uid)!="" and w.duel_of(a.uid)==w.duel_of(b.uid) and w.duel_of(a.uid)!=sid,"remaining opposing edge continues in its own native encounter")
		check(clone(w)!=null,"split encounter restores")
		game.queue_free(); await process_frame; result(); return
	var d:=near_actor(w,b,used); check(not d.is_empty(),"fourth adjacent native actor")
	if d.is_empty(): result(); return
	used.append(w.pos(d.cell))
	var e:=near_actor(w,d,used); check(not e.is_empty(),"fifth adjacent native actor")
	if e.is_empty(): result(); return
	used.append(w.pos(e.cell))
	print("CELLS ",a.cell," ",b.cell," ",d.cell," ",e.cell)
	check(w.hit(a,b,1,false,{"hostile":true}),"actual first contact")
	check(w.Realtime.Group.start_hostile(w,[a.uid,b.uid]),"first ground engagement")
	var first:String=w.duel_of(a.uid)
	check(first!="","active first")
	if first=="": result(); return
	for i in range(120):
		w.advance_realtime(w.Motor.DT)
		if not w.duels.has(first) or w.duels[first].rt.launched>0: break
	var paid:int=w.duels[first].rt.launched
	check(paid>0 and w.duels[first].rt.motors.values().any(func(m):return not m.attack.is_empty()),"paid attack already active before newcomer")
	# Fixture admission uses the actual current cell after autonomous reposition.
	# Spawn the newcomer only now, at a physically legal adjacent position.
	used=[w.pos(a.cell),w.pos(b.cell),w.pos(d.cell),w.pos(e.cell)]
	c=near_actor(w,a,used,"TACKLE"); check(not c.is_empty(),"third adjacent native actor")
	if c.is_empty():result();return
	print("ACTUAL CONTACT ",c.cell," -> ",a.cell)
	# Direct hit is the actual world damage API; no invented hostility receipt.
	check(w.hit(c,a,1,false,{"hostile":true}),"third actor intervenes through real hit")
	check(w.field_requests.size()==1 and w.duels.has(first),"pending topology preserves active fight")
	check(clone(w)!=null,"pending request and paid attacks restore")
	for i in range(300):
		w.advance_realtime(w.Motor.DT)
		if w.field_requests.is_empty(): break
	var sid:String=w.duel_of(a.uid)
	check(sid!="" and sid!=first and w.duel_of(c.uid)==sid and w.duel_of(b.uid)==sid,"three actors share successor")
	if sid=="" or not w.duels.has(sid): result(); return
	check(w.events.filter(func(row):return row.kind=="battle_action" and row.data.get("session")==first).size()==paid,"all predecessor paid moves settled exactly once")
	check(clone(w)!=null,"joined encounter reload")
	check(w.hit(d,e,1,false,{"hostile":true}),"actual second independent contact")
	check(w.Realtime.Group.start_hostile(w,[d.uid,e.uid]),"second native engagement")
	var second:String=w.duel_of(d.uid)
	check(second!="" and second!=sid,"two independent encounters")
	if second=="": result(); return
	check(T.register(w,T.PLAYER,10),"native trainer")
	T.bind(w,d,T.PLAYER,"POKEBALL",false)
	d.relationships[T.PLAYER]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
	# Direct verified command interface, with the actual trainer's signal check.
	var accepted:bool=w.Realtime.Command.start(w,T.PLAYER,game.cell,d.uid,b.uid)
	if not accepted:
		# The native hostile hit is a second legitimate bridge if trainer sight is blocked.
		print("TRAINER SIGNAL ",w.Realtime.Command.source_at(w,game.cell,d)," ",w.Realtime.Command.source_at(w,game.cell,b))
	check(accepted,"trainer commands an already engaged ally to intervene")
	check(w.field_requests.size()==1,"merge request pending")
	check(clone(w)!=null,"pending trainer bridge restores")
	for i in range(400):
		w.advance_realtime(w.Motor.DT)
		if w.field_requests.is_empty(): break
	var merged:String=w.duel_of(d.uid)
	check(merged!="" and merged!=sid and merged!=second and w.duels[merged].ids.size()==5,"five-way engagement with no fixed four-actor limit")
	if merged=="" or not w.duels.has(merged): result(); return
	check([a,b,c,d,e].all(func(row):return w.duel_of(row.uid)==merged),"one owner per physical actor")
	check(not w.duels.has(first) and not w.duels.has(second) and not w.duels.has(sid),"no duplicate predecessor sessions")
	check(clone(w)!=null,"five-way active restore")
	var forged:Dictionary=w.snapshot()
	forged.duels[merged].conflict_edges[0].hit=99999999
	check(not W.new().restore(forged),"forged hostility rejected")
	var hit_count:=0
	for i in range(600):
		w.advance_realtime(w.Motor.DT)
		hit_count=w.events.filter(func(row):return row.kind=="hit" and row.data.get("session")==merged and row.data.has("rt")).size()
		if hit_count>0 or not w.duels.has(merged): break
	check(hit_count>0,"actual continued attack in merged group")
	check(clone(w)!=null,"merged paid contact reload")
	game.queue_free(); await process_frame
	result()
