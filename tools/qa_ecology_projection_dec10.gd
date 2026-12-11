extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	var raw:Dictionary={"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":30,"replicas":1}}
	var p:=P.compile(raw)
	check(not p.is_empty() and P.compile(P.invention_graph(p))==p,"generic projected body graph")
	check(P.recipe_key(p)!=P.recipe_key(P.compile({"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":30,"replicas":2}})),"different allocation has different recipe key")
	check(P.configure(w,a,p),"actual native projection configuration")
	var s:=start(w,a,b);check(not s.is_empty(),"actual practice bout")
	if s.is_empty():quit(1);return
	for i in range(350):
		w.advance_realtime(Motor.DT)
		if a.has("body_shape"):break
	check(a.has("body_shape") and a.body_shape.has("projected"),"actual paid materialization")
	if not a.has("body_shape") or not a.body_shape.has("projected"):quit(1);return
	var id:String=a.body_shape.projected[0];var body:Dictionary=w.animals[id]
	check(body.uid!=a.uid and body.species_id==a.species_id and body.moves==a.moves and body.iv==a.iv,"real native actor, copied body and native abilities")
	check(Stamina.units(body)==2100 and releases(w).any(func(e):return e.uid==a.uid and Stamina.valid_cost(e.data,p.base) and e.data.stamina_cost>=2100),"actual funded energy, no separate SP system")
	check(not w.Profiles.prey_for(b,body) and not w.PopulationLimit.wild(body),"projection is neither food nor biological founder")
	check(w.Realtime.supported(body) and w.SpatialMotion.collision_count(w,body,Motor.point3(w,body),true)==0,"native combat readiness and real collision")
	check(w.Entities.physical(w,id).point==Motor.point3(w,body) and w.Entities.physical(w,id).owner==a.uid,"shared physical entity address")
	check(w.Trainer.capture_reason(w,"",w.pos(body.cell),body)=="temporary_energy_body","no capture of temporary energy body")
	var restored:=clone(w);check(restored!=null,"active projection restore")
	if restored!=null:
		var bad:=w.snapshot();bad.animals[id].projection.units=6000
		check(not restored.restore(bad),"forged funded body rejected")
		bad=w.snapshot();bad.animals[id].projection.target=b.uid
		check(not restored.restore(bad),"forged target rejected")
	Combat.finish(w,s.id,"interrupted")
	# Use a real direct native group engagement for the isolated battle
	# fixture; no hit, technique receipt or memory is manufactured.
	b.energy=98.0;b.hp=RT.Vitals.maximum(b);b.hp_residual=0.0
	b.erase("rt_position");b.cell=w.xy(w.pos(body.cell)+Vector2i.RIGHT)
	if b.cell==a.cell:b.cell=w.xy(w.pos(body.cell)+Vector2i.DOWN)
	var edge:Dictionary={"source":id,"target":b.uid,"self_intent":true}
	w.event("actor_engagement_intent",id,{"edge":edge})
	check(RT.Group.start(w,[id,b.uid],true,[edge]),"projected native actor enters actual combat")
	var sid:=w.duel_of(id)
	check(sid!="","native AI session")
	for i in range(350):
		if sid=="" or not w.duels.has(sid) or not body.alive:break
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.uid==id):break
	check(releases(w).any(func(e):return e.uid==id and Stamina.valid_cost(e.data,e.data.move)),"independent native AI spends allocated SP")
	check(results(w).any(func(e):return e.uid==id),"independent native AI resolves actual attack")
	if w.duels.has(sid):Combat.finish(w,sid,"interrupted")
	var old_deaths:int=w.totals.deaths
	w.minute=maxi(w.minute,int(body.projection.until))
	RT.Morph.tick(w)
	check(not body.alive and not w.visible_body(body) and not body.has("meat") and w.totals.deaths==old_deaths,"finite projection dissipates without creating corpse or biological death")
	check(a.memories.any(func(e):return e.kind=="projection_observation" and e.data.body==id),"actual observed action returns to owner memory")
	var n:int=a.memories.size();RT.Morph.tick(w)
	check(a.memories.size()==n,"observation returns once")
	var snapshot:=w.snapshot()
	print("MORPH_VALID ",RT.Morph.valid_history(snapshot.animals,snapshot.events,w.minute))
	check(clone(w)!=null,"expired native projection and actual returned memory restore")
	check(w.Entities.physical(w,id).is_empty(),"dissolved physical body no longer resolves")
	test_automatic()
	print("PROJECTION_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func test_automatic()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var duo:=pair(w,0.0,0.0);var a:Dictionary=duo[0];var b:Dictionary=duo[1]
	var u=w.individual.unit(a);u.learn_move("MINIMIZE");a.merge(u.state,true)
	var p:=P.compile({"carrier":"self_morph","mix":{"NORMAL":100},"morph":{"factor":100,"duration":30,"replicas":1}})
	check(P.configure(w,a,p),"automatic combat recipe")
	for round in range(4):
		if round>0:
			w.minute=maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0)))+35
			RT.Morph.tick(w)
			for actor in [a,b]:
				actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.sleep_pressure=0.0;actor.stress=0.0
				actor.hp=RT.Vitals.maximum(actor);actor.hp_residual=0.0
				for k in ["rt_position","rt_walk","skill_clock","wound","bleeding"]:actor.erase(k)
			a.cell=w.xy(point(w));b.cell=w.xy(point(w)+Vector2i.RIGHT)
		if a.skill_research.hits>=P.MASTERY_HITS:break
		var s:=start(w,a,b)
		if s.is_empty():break
		for i in range(450):
			w.advance_realtime(Motor.DT)
			if not w.duels.has(s.id) or a.has("body_shape"):break
		if w.duels.has(s.id):Combat.finish(w,s.id,"interrupted")
	check(a.skill_research.hits>=P.MASTERY_HITS and P.equip(w,a,true),"earned mastery from paid projections")
	if not a.skill_research.equipped:return
	w.minute=maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0)))+35;RT.Morph.tick(w)
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.sleep_pressure=0.0;actor.stress=0.0;actor.hp=RT.Vitals.maximum(actor);actor.hp_residual=0.0
		for k in ["rt_position","rt_walk","skill_clock","wound","bleeding"]:actor.erase(k)
	a.cell=w.xy(point(w));b.cell=w.xy(point(w)+Vector2i.RIGHT)
	var edge:Dictionary={"source":a.uid,"target":b.uid,"self_intent":true};w.event("actor_engagement_intent",a.uid,{"edge":edge})
	check(RT.Group.start(w,[a.uid,b.uid],true,[edge]),"hostile native encounter")
	var id:String="";var joined:=false;var struck:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if id=="" and a.get("body_shape",{}).has("projected"):id=a.body_shape.projected[0]
		if id=="":continue
		var sid:=w.duel_of(id)
		if sid!="" and RT.Group.opposing(w.duels[sid],id,b.uid):joined=true
		if joined and results(w).any(func(e):return e.uid==id):struck=true;break
	check(id!="","actual hostile projection")
	check(joined,"projection automatically enters original hostile graph")
	if not struck and id!="":print("AUTO_DIAG ",JSON.stringify(w.animals[id])," events=",JSON.stringify(w.events.filter(func(e):return e.uid==id or e.kind=="group_conflict_started")))
	check(struck,"autonomous projection actually resolves attack")
	check(clone(w)!=null,"automatic projection history restores")
