extends "res://tools/qa_formal_wild_end.gd"
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	var id:=T.PLAYER
	check(T.register(w,id,10),"native trainer bag")
	var p:=Vector2i(-1,-1)
	for y in range(game.cell.y-5,game.cell.y+6):
		for x in range(game.cell.x-5,game.cell.x+6):
			var q:=Vector2i(x,y)
			if w.distance(q,game.cell)<3 or w.distance(q,game.cell)>5:continue
			if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN].all(func(c):return w.inside(c) and w.walkable(c) and w.SpatialMotion.player_clear(w,c,c) and w.region_id(c)==w.region_id(game.cell)):p=q;break
		if p.x>=0:break
	check(p.x>=0,"real legal terrain")
	if p.x<0:result();return
	var a:=actor(w,p,20,"TACKLE")
	check(not a.is_empty(),"native actor")
	if a.is_empty():result();return
	T.bind(w,a,id,"POKEBALL",true)
	var uid:String=a.uid
	w.begin_biology()
	check(w.biology_pending(),"real partially admitted biology transaction")
	var r:Dictionary=game.trainer_action("toggle",uid)
	var r2:Dictionary=game.trainer_action("toggle",uid)
	check(r.get("pending",false) and r2.get("pending",false) and game.trainer_input_queue.size()==1,"duplicate V buffered once")
	check(T.contained(a),"no mutation during transaction")
	game.pump_trainer_input()
	check(T.contained(a) and game.trainer_input_queue.size()==1,"cannot drain before transaction settles")
	w.advance_biology()
	game.pump_trainer_input()
	check(not T.contained(a) and game.trainer_input_queue.is_empty(),"same V executes automatically after transaction")
	var b:Dictionary={}
	for d in w.DIRS:
		var q:Vector2i=w.pos(a.cell)+d
		if not w.inside(q) or not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
		b=actor(w,q,20,"TACKLE")
		if not b.is_empty() and w.pos(b.cell)==q and w.Realtime.Command.hear(w,id,game.cell,a):break
		b={}
	check(not b.is_empty(),"adjacent opponent")
	if b.is_empty():result();return
	check(w.hit(a,b,1,false,{"hostile":true}) and w.Realtime.Group.start_hostile(w,[uid,b.uid]),"actual hostile fight")
	var sid:String=w.duel_of(uid)
	if sid=="":result();return
	var s:Dictionary=w.duels[sid]
	w.begin_biology()
	var cmd:Dictionary=game.trainer_battle_action("move","TACKLE",b.uid,"always",uid)
	check(cmd.get("pending",false) and game.trainer_input_queue.size()==1,"actual battle input queued")
	w.advance_biology();game.pump_trainer_input()
	check(w.duels.has(sid) and s.rt.motors[uid].get("trainer_order",{}).get("move")=="TACKLE","queued command reaches native motor")
	var paid:=false
	for i in range(300):
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.uid==uid and e.kind=="rt_move_released" and e.data.get("session")==sid and e.data.get("move")=="TACKLE"):
			paid=true;break
		if not w.duels.has(sid):break
	check(paid,"queued instruction actual paid attack")
	if w.duels.has(sid) and paid:
		check(w.Realtime.Stamina.cooldown(a,"TACKLE")>0,"actual attack cooldown")
		var again:Dictionary=game.trainer_battle_action("move","TACKLE",b.uid,"always",uid)
		print("COOLDOWN ",again)
		check(again.get("ok",false) and again.get("reason")=="cooldown_wait","next move accepted during cooldown")
		check(w.Realtime.valid(w,s,w.animals),"queued cooldown state valid")
		check(T.capture_reason(w,id,game.cell,b)=="","ordinary ground battle capture admissible")
		var before:int=T.bag(w,id).quantity("POKEBALL")
		var launch:Dictionary=game.trainer_action("throw",b.uid)
		check(launch.get("pending",false) and T.bag(w,id).quantity("POKEBALL")==before-1,"actual ball launches in battle")
		var flight=game.trainer_ball_flight
		if flight!=null:
			for i in range(500):
				game.tick_trainer_ball(0.016)
				if game.trainer_ball_flight==null:break
			check(not flight.result.is_empty() and T.bag(w,id).quantity("POKEBALL")==before-1,"battle ball settles once")
			print("CAPTURE ",flight.result)
	check(clone(w)!=null,"canonical snapshot")
	game.queue_free();await process_frame;result()
