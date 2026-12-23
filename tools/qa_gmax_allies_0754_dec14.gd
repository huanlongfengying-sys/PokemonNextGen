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



	var pair:=actors(w,cells,"MACHAMP",owner,"CHANSEY")
	check(pair.size()==2,"native pair")
	if pair.size()!=2:result();return
	var uid:String=pair[0];var foe:String=pair[1]
	var a:Dictionary=w.animals[uid];var b:Dictionary=w.animals[foe]
	var helper:=""
	for at:Vector2i in cells:
		if w.distance(at,w.pos(a.cell))<3 or w.distance(at,w.pos(a.cell))>5 or w.distance(at,w.pos(b.cell))>5:continue
		helper=w.spawn("PIKACHU",at,"FEMALE")
		if helper!="":break
	check(helper!="","real allied body")
	if helper=="":result();return
	var ally:Dictionary=w.animals[helper]
	ally.activity="rest";ally.sleep_pressure=0;ally.hunger=5;ally.thirst=5;ally.energy=100;ally.stress=0
	w.Trainer.bind(w,ally,owner,"POKEBALL",false)
	ally.relationships[owner]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}
	w.individual.update_level(b,95);b.hp=w.Vitals.maximum(b);b.hp_residual=0.0
	var move:="FOCUSBLAST"
	var unit=w.individual.unit(a);unit.learn_move(move,0 if a.moves.size()>=4 else -1);a.merge(unit.state,true)
	var bag=w.Trainer.bag(w,owner);bag.add("DYNAMAXBANDS");bag.add("MAXSOUP");w.trainers[owner].bag=bag.snapshot()
	check(Special.max_soup(w,owner,uid).ok,"paid soup")
	var edges:Array=[{"source":uid,"target":foe,"intent":owner},{"source":helper,"target":foe,"intent":owner}]
	for edge in edges:w.event("field_engagement_intent",edge.source,{"edge":edge.duplicate(true)})
	check(w.Realtime.Group.start(w,[uid,foe,helper],true,edges),"native actual 2v1 encounter")
	var sid:String=w.duel_of(uid)
	if not w.duels.has(sid):result();return
	w.Realtime.Command.bind_direct(w,foe)
	var ss:Dictionary=w.duels[sid]
	var started:Dictionary=g.trainer_battle_action("dynamax","","","always",uid)
	check(started.ok and a.get("special_form_id","")=="MACHAMP_900","native Gmax player activation")
	if not started.ok:print(started);result();return
	check(g.trainer_battle_action("move",move,foe,"always",uid).ok,"actual order")
	var receipt:Dictionary={};var effect:Dictionary={}
	for tick in range(900):
		if not w.duels.has(sid):break
		w.advance_realtime(w.Motor.DT)
		for e in w.events:
			if e.uid==uid and e.kind=="battle_action" and e.data.get("session")==sid and e.data.get("max_conversion",{}).get("move")=="GMAXCHISTRIKE" and e.data.get("move")==move:receipt=e.data
			if e.uid==uid and e.kind=="dynamax_effect_applied" and e.data.get("session")==sid and e.data.get("move")=="GMAXCHISTRIKE":effect=e.data
		if not receipt.is_empty() and not effect.is_empty():break
	check(int(receipt.get("damage",0))>0,"real paid converted contact")
	check(not effect.is_empty() and Special.valid_max_effect(effect),"valid original effect receipt")
	print("MULTI_GMAX ",effect)
	if not effect.is_empty() and w.duels.has(sid):
		var env=w.Realtime.Program.EnvironmentSkill
		var left:Dictionary=env.active(ss,env.key("self","chi_strike",uid))
		var right:Dictionary=env.active(ss,env.key("self","chi_strike",helper))
		check(not left.is_empty() and not right.is_empty() and left.source==uid and right.source==helper,"each ally owns a real condition")
		check(env.active(ss,env.key("self","chi_strike",foe)).is_empty(),"no hostile critical boost")
		check(env.critical_rate(ss,a,0,w)==13 and env.critical_rate(ss,ally,0,w)==13,"real critical rate increases for both")
		var before:Dictionary=ss.rt.conditions.duplicate(true)
		var count:int=w.events.filter(func(e):return e.kind=="dynamax_effect_applied" and e.uid==uid and e.data.session==sid).size()
		# Negative replay: the legitimate native receipt already settled.
		Special.apply_max_effect(w,uid,receipt)
		check(ss.rt.conditions==before and w.events.filter(func(e):return e.kind=="dynamax_effect_applied" and e.uid==uid and e.data.session==sid).size()==count,"duplicate native receipt cannot increase layers")
		w.Realtime.Command.bind_direct(w,"")
		check(g.apply_snapshot(g.snapshot()),"active group conditions reload")
		w=g.ecology
		if w.duels.has(sid):
			ss=w.duels[sid]
			check(env.active(ss,env.key("self","chi_strike",helper))==right,"ally critical stage persisted")
	result()
