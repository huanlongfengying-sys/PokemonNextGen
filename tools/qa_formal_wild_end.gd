extends SceneTree
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
var count:=0
var failed:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,msg:String)->void:
	count+=1
	if not ok: failed+=1
	print("PASS " if ok else "FAIL ",msg)
func clone(w):
	var n:=W.new()
	n.configure_kanto_test_profile(true)
	n.spatial_motion_enabled=true; n.size_variation_enabled=true; n.realtime_combat_enabled=true; n.continuous_ground_enabled=true; n.continuous_space_enabled=true
	n.caves_enabled=true; n.rodent_family_enabled=true; n.bird_family_enabled=true; n.environment_enabled=true
	return n if n.restore(w.snapshot()) else null
func actor(w,p:Vector2i,level:int,move:String)->Dictionary:
	var id:String=w.spawn("CHANSEY" if move=="GROWL" else "PIKACHU" if move=="THUNDERSHOCK" else "RATTATA",p,"FEMALE",false,[],true)
	if id=="": return {}
	var a:Dictionary=w.animals[id]
	w.individual.update_level(a,level)
	var u=w.individual.unit(a); u.learn_move(move,0); a.merge(u.state,true)
	var row:Dictionary=w.Realtime.pp_entry(a,move).duplicate(true)
	if row.is_empty(): return {}
	if move=="GROWL":
		u.learn_move("TACKLE",0); a.merge(u.state,true)
		var tackle:Dictionary=w.Realtime.pp_entry(a,"TACKLE").duplicate(true)
		if tackle.is_empty(): return {}
		a.moves=[row,tackle]
	else: a.moves=[row]
	a.size_value=0.5; a.activity="rest"; a.hunger=5; a.thirst=5; a.energy=98; a.stress=0; a.social=20; a.sleep_pressure=0
	return a
func result()->void:
	print("WILD_END_QA ",count-failed,"/",count)
	quit(0 if failed==0 else 1)
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w=game.ecology
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal world")
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-5,game.cell.y+6):
		for x in range(game.cell.x-5,game.cell.x+6):
			var q:=Vector2i(x,y)
			if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>5: continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.RIGHT+Vector2i.DOWN].all(func(z):return w.inside(z) and w.walkable(z) and w.SpatialMotion.player_clear(w,z,z) and w.region_id(z)==w.region_id(game.cell) and w.Habitat.sight_clear(w,Vector3(game.cell.x*32.0,game.cell.y*32.0,16),Vector3(z.x*32.0,z.y*32.0,8))): p=q; break
		if p.x>=0: break
	check(p.x>=0,"valid real terrain")
	if p.x<0: result(); return
	var mode:String="group" if "group" in OS.get_cmdline_user_args() else "long"
	var a:=actor(w,p,80,"TACKLE" if mode=="group" else "GROWL")
	var b:=actor(w,p+Vector2i.RIGHT,5 if mode=="group" else 80,"TACKLE" if mode=="group" else "GROWL")
	check(not a.is_empty() and not b.is_empty(),"native actors")
	if a.is_empty() or b.is_empty(): result(); return
	for x in [a,b]:
		x.relationships[b.uid if x.uid==a.uid else a.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
	if mode=="group":
		var c:=actor(w,p+Vector2i.DOWN,80,"THUNDERSHOCK" if "ranged" in OS.get_cmdline_user_args() else "TACKLE")
		check(not c.is_empty(),"third actor")
		if c.is_empty(): result(); return
		for peer in [b,c]:
			if w.Combat.legal_spacing(a,peer,w.pos(peer.cell)-w.pos(a.cell),false): continue
			for dir in [Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN]:
				var dest:Vector2i=w.pos(a.cell)+dir
				if not w.SpatialMotion.landing_clear(w,peer,dest): continue
				var goal:=Vector2(dest)*32.0
				for i in range(100):
					var pos:Vector2=w.Motor.point(peer)
					if pos.distance_to(goal)<0.01: break
					if not w.Motor.move(w,peer,pos.move_toward(goal,2.0)): break
				if w.Combat.legal_spacing(a,peer,w.pos(peer.cell)-w.pos(a.cell),false): break
		print("GROUP CELLS ",a.cell," ",b.cell," ",c.cell," hp ",a.hp," ",b.hp," ",c.hp)
		var ab:bool=w.hit(a,b,1,false,{"hostile":true}); var ac:bool=w.hit(a,c,1,false,{"hostile":true})
		print("GROUP EDGES ",ab," ",ac," ",w.Realtime.Group.conflict_edges(w,[a.uid,b.uid,c.uid]))
		check(ab and ac,"real hostile edges from native damage")
		var ok:bool=w.Realtime.Group.start_hostile(w,[a.uid,b.uid,c.uid])
		check(ok,"native hostile group begins")
		if not ok: result(); return
		var sid:String=w.duel_of(a.uid); var s:Dictionary=w.duels[sid]
		var ko_tick:=-1; var continued:=false
		for i in range(1000):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid): break
			if b.hp==0 and ko_tick<0:
				ko_tick=s.rt.ticks
				check(s.rt.get("retired",{}).get(b.uid)=="knockout","KO retires only victim")
				check(clone(w)!=null,"KO group in-flight snapshot restores")
			if ko_tick>=0 and w.events.any(func(e):return e.kind=="hit" and e.data.get("session")==sid and e.data.get("rt",{}).get("tick",0)>ko_tick and e.uid in [a.uid,c.uid] and e.data.attacker in [a.uid,c.uid]):
				continued=true; break
		check(ko_tick>=0,"actual paid blow knocks out one participant")
		print("GROUP RESULT ",w.events.filter(func(e):return e.data.get("session")==sid and e.kind in ["hit","field_combat_retired","field_combat_end","group_conflict_ended","battle_action"]))
		check(continued,"other opposing pair continues with real damage")
		for i in range(1400):
			if not w.duels.has(sid): break
			w.advance_realtime(w.Motor.DT)
		check(not w.duels.has(sid),"group eventually resolves naturally")
		check(clone(w)!=null,"completed group snapshot")
	else:
		check(T.register(w,T.PLAYER,10),"trainer registered")
		T.bind(w,a,T.PLAYER,"POKEBALL",false)
		a.relationships[T.PLAYER]={"affinity":90,"trust":90,"contact_minutes":300,"last_contact":w.minute}
		game.ecology_view.selected=b.uid
		check(game.trainer_battle_action("start","",b.uid).ok,"formal challenge")
		var sid:String=w.duel_of(a.uid)
		if sid=="": result(); return
		for i in range(12):
			w.Combat.tick(w)
			if w.duels.has(sid) and w.duels[sid].phase=="realtime": break
			w.advance_realtime(0.5)
		if not w.duels.has(sid) or w.duels[sid].phase!="realtime": check(false,"real-time admission"); result(); return
		var s:Dictionary=w.duels[sid]
		check(w.Realtime.open_fight(s),"trainer challenge uses field rules")
		var seen:=false
		for i in range(1500):
			w.advance_realtime(w.Motor.DT)
			if not w.duels.has(sid): break
			if s.rt.launched>=7 and s.turn>=7:
				seen=true
				check(s.rt.ending=="","seventh paid move does not end field combat")
				check(clone(w)!=null,"over-six attack receipts and pending state restore")
				break
		check(seen,"actual seven settled moves")
		print("LONG DIAG ",s.turn," ",s.rt.launched," ticks ",s.rt.ticks," energy ",a.energy," ",b.energy," hp ",a.hp," ",b.hp," events ",w.events.filter(func(e):return e.data.get("session")==sid and e.kind in ["field_combat_end","spar_finished","spar_cancelled"]))
		if w.duels.has(sid):
			check(game.trainer_battle_action("tactic","defend").ok,"player can stop attacking")
			
			# Move opponent using native motor to a lawful remote position if possible.
			var start:Vector2=w.Motor.point(b)
			for i in range(180):
				var at:Vector2=w.Motor.point(b)
				var d:Vector2=(at-w.Motor.point(a)).normalized()
				if d==Vector2.ZERO: d=Vector2.RIGHT
				if not w.Motor.move(w,b,at+d*2): break
			print("DISENGAGE moved ",w.Motor.point(b).distance_to(start))
			
			for i in range(1000):
				if not w.duels.has(sid): break
				w.advance_realtime(w.Motor.DT)
			check(not w.duels.has(sid),"no-progress/contact loss or exhaustion terminates")
			check(clone(w)!=null,"ended field snapshot")
	game.queue_free(); await process_frame
	result()
