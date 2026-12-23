extends "res://tools/qa_max_transition_dec14.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology
	var owner:String=w.Trainer.PLAYER
	var den:Dictionary={}
	for c in w.caves.values():
		if X.mode(c)=="dynamax":den=c;break
	
	if den.is_empty():result();return
	var mouth:Vector2i=w.pos(den.portals[0].surface)
	if not stand(g,mouth) or not g.mountain_portal() or not g.mountain_portal():check(false,"den discovery setup");result();return
	
	
	var cells:Array=[]
	for y in range(mouth.y-5,mouth.y+6):
		for x in range(mouth.x-5,mouth.x+6):
			var at:=Vector2i(x,y)
			if w.distance(at,mouth)<2 or w.distance(at,mouth)>5 or not w.inside(at) or not w.walkable(at) or w.resource_at(at)!="" or not w.SpatialMotion.player_clear(w,at,at):continue
			if not w.Habitat.sight_clear(w,Vector3(mouth.x*32.0,mouth.y*32.0,16),Vector3(at.x*32.0,at.y*32.0,8)):continue
			cells.append(at)
	
	if cells.size()<2:result();return
	cells.sort_custom(func(a,b):return open_score(w,a)>open_score(w,b))



	var pair:=actors(w,cells,"BLASTOISE",owner,"CHANSEY")
	check(pair.size()==2,"native actors")
	if pair.size()!=2:result();return
	var uid:String=pair[0];var foe:String=pair[1]
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	var u=w.individual.unit(a)
	u.learn_move("TERABLAST",0 if a.moves.size()>=4 else -1);a.merge(u.state,true)
	check(a.moves.any(func(slot):return slot.id=="TERABLAST"),"actual legal learned Tera Blast")
	w.individual.update_level(b,95);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	var bag=w.Trainer.bag(w,owner);bag.add("TERAORB");bag.add("STELLARTERASHARD",50);w.trainers[owner].bag=bag.snapshot()
	check(Special.change_type(w,owner,uid,"STELLARTERASHARD").ok,"paid native shard change")
	var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
	w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"real hostile encounter")
	var sid:String=w.duel_of(uid)
	if not w.duels.has(sid):result();return
	w.Realtime.Command.bind_direct(w,foe)
	check(g.trainer_battle_action("tactic","defend","","always",uid).ok,"native waiting tactic")
	check(g.trainer_battle_action("tera","","","always",uid).ok,"native Stellar activation")
	var session:Dictionary=w.duels[sid]
	var receipts:Array=[]
	var proofs:Array=[]
	for n in range(2):
		for i in range(600):
			if not w.duels.has(sid):break
			var motor:Dictionary=session.rt.motors[uid]
			if motor.phase=="ready" and motor.get("attack",{}).is_empty():break
			w.advance_realtime(w.Motor.DT)
		if not w.duels.has(sid):check(false,"battle alive");break
		var order:Dictionary=g.trainer_battle_action("move","TERABLAST",foe,"always",uid)
		check(order.ok,"actual player order "+str(n+1))
		if not order.ok:print(order);break
		var hit:Dictionary={}
		var terminal:Dictionary={}
		for i in range(1000):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.uid!=uid or e.data.get("session")!=sid:continue
				if e.kind=="battle_action" and e.data.get("move")=="TERABLAST" and int(e.data.get("damage",0))>0 and not receipts.any(func(d):return d.serial==e.data.serial):hit=e.data
				if e.kind=="stellar_action_settled" and e.data.get("move")=="TERABLAST" and not proofs.any(func(d):return d.serial==e.data.serial):terminal=e.data
			if not hit.is_empty() and not terminal.is_empty():break
		check(not hit.is_empty() and not terminal.is_empty(),"real paid hit and drop "+str(n+1))
		print("STELLAR_NATIVE ",n," damage ",hit.get("damage",0)," proof ",terminal)
		if hit.is_empty() or terminal.is_empty():break
		receipts.append(hit.duplicate(true));proofs.append(terminal.duplicate(true))
		check(terminal.attack==hit.rt.attack and terminal.serial==hit.serial and terminal.tick==hit.rt.tick,"real terminal provenance")
		check(terminal.drops.attack.after==minf(6.0,terminal.drops.attack.before+1.0) and terminal.drops.special_attack.after==minf(6.0,terminal.drops.special_attack.before+1.0),"attack and special attack lowered once")
		check(terminal.types==(["STELLAR"] if n==0 else []),"first use boost consumed once, self cost every actual action")
		if w.duels.has(sid):
			var motor:Dictionary=session.rt.motors[uid]
			var state_before:=motor.duplicate(true)
			var event_count:int=w.recent_events("stellar_action_settled").size()
			Special.settle_stellar(w,session,a,{"id":hit.rt.attack,"program":w.Realtime.Program.native_recipe(w,"TERABLAST")},hit)
			check(motor==state_before and w.recent_events("stellar_action_settled").size()==event_count,"reject duplicate real terminal receipt")
	check(receipts.size()==2 and proofs.size()==2,"two distinct successful native blasts")
	if proofs.size()==2:
		check(Special.validate_stellar(w,w.events),"valid native history")
		var corrupt:Array=w.events.duplicate(true)
		corrupt.append({"kind":"stellar_action_settled","uid":uid,"minute":w.minute,"data":proofs[1].duplicate(true)})
		check(not Special.validate_stellar(w,corrupt),"duplicate historical receipt rejected")
		var malformed:Array=w.events.duplicate(true)
		for e in malformed:
			if e.kind=="stellar_action_settled" and e.uid==uid and e.data.serial==proofs[1].serial:e.data.move="TACKLE"
		check(not Special.validate_stellar(w,malformed),"mismatching base move receipt rejected")
		w.Realtime.Command.bind_direct(w,"")
		check(g.apply_snapshot(g.snapshot()),"formal snapshot accepts actual Stellar evidence")
		w=g.ecology
		check(Special.used_types(w,w.animals[uid]).has("STELLAR"),"spent Stellar type restored")
	result()
