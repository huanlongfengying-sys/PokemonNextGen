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




	var baseline:Dictionary=g.snapshot()
	for kind in ["ordinary","dynamax","z_move"]:
		if not g.apply_snapshot(baseline):check(false,"baseline");break
		w=g.ecology
		var pair:=actors(w,cells,"RATTATA",owner,"MRMIME")
		check(pair.size()==2,"native pair "+kind)
		if pair.size()!=2:continue
		var uid:String=pair[0];var foe:String=pair[1]
		var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
		for entry in [[a,"QUICKATTACK"],[b,"PSYCHICTERRAIN"]]:
			var actor:Dictionary=entry[0];var move:String=entry[1]
			if not actor.moves.any(func(x):return x.id==move):
				var unit=w.individual.unit(actor);unit.learn_move(move,0 if actor.moves.size()>=4 else -1);actor.merge(unit.state,true)
		var bag=w.Trainer.bag(w,owner);bag.add("DYNAMAXBANDS");bag.add("ZRING");bag.add("NORMALIUMZ");w.trainers[owner].bag=bag.snapshot()
		var edge:Dictionary={"source":uid,"target":foe,"intent":owner}
		w.event("field_engagement_intent",uid,{"edge":edge.duplicate(true)})
		check(w.Realtime.Group.start(w,[uid,foe],true,[edge]),"native battle "+kind)
		var sid:String=w.duel_of(uid)
		if not w.duels.has(sid):continue
		var session:Dictionary=w.duels[sid]
		check(w.Realtime.Command.bind_direct(w,foe),"native opposing control")
		check(g.trainer_battle_action("tactic","defend","","always",uid).ok,"defensive waiting command")
		if kind=="dynamax":
			check(g.trainer_battle_action("dynamax","","","always",uid).ok,"actual Max activation")
		var order:Dictionary=w.Realtime.Command.issue_direct(w,foe,"move","PSYCHICTERRAIN",uid)
		check(order.ok,"real terrain command "+kind)
		if not order.ok:print(order);continue
		var terrain:Dictionary={}
		for i in range(360):
			w.advance_realtime(w.Motor.DT)
			terrain=w.Realtime.Program.EnvironmentSkill.active(session,"terrain")
			if terrain.get("kind")=="psychic":break
		check(terrain.get("kind")=="psychic","paid Psychic Terrain "+kind)
		if terrain.get("kind")!="psychic":continue
		var begin:int=session.rt.ticks
		var strike:Dictionary=g.trainer_battle_action("z_move" if kind=="z_move" else "move","QUICKATTACK",foe,"always",uid)
		check(strike.ok,"player ordered Quick Attack "+kind)
		if not strike.ok:print(strike);continue
		var receipt:Dictionary={}
		for i in range(299):
			if not w.duels.has(sid):break
			w.advance_realtime(w.Motor.DT)
			for e in w.events:
				if e.uid==uid and e.kind=="battle_action" and e.data.get("session")==sid and e.data.get("move")=="QUICKATTACK" and e.data.rt.tick>=begin:
					receipt=e.data;break
			if not receipt.is_empty():break
		print("PRIORITY_TERMINAL ",kind," ",receipt)
		check(not receipt.is_empty() and receipt.get("rt",{}).get("tick",999999)<terrain.until,"contact during live field "+kind)
		if kind=="ordinary":
			check(receipt.get("rt",{}).get("reason")=="guard_blocked" and receipt.get("damage",-1)==0 and receipt.get("rt",{}).get("field_block",{}).get("kind")=="psychic","ordinary priority blocked")
		else:
			var conv:Dictionary=receipt.get("max_conversion",receipt.get("z_conversion",{}))
			check(conv.get("move","")==("MAXSTRIKE" if kind=="dynamax" else "BREAKNECKBLITZ") and int(receipt.get("damage",0))>0 and not receipt.get("rt",{}).has("field_block"),"converted attack not priority-blocked "+kind)
		w.Realtime.Command.bind_direct(w,"")
		check(g.apply_snapshot(g.snapshot()),"native receipt snapshot "+kind)
	result()
