extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(2,0),0.0);actors.append(c)
	for actor in actors:
		for other in actors:
			if actor.uid!=other.uid:actor.relationships[other.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		if actor.uid==a.uid:
			var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");actor.merge(u.state,true)
	var p:=P.compile({"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"perception","technique":"CAPABILITY_MISIDENTIFY","share":100}]})
	check(not p.is_empty() and P.compile(P.graph_for(p))==p,"identity effect canonical graph")
	check(P.configure(w,a,p),"native sensory recipe")
	for actor in [b,c]:
		check(RT.supported(actor),"native opponent")
	check(Combat.start_group(w,[a.uid,b.uid,c.uid]),"actual three-body group")
	var id:=w.duel_of(a.uid)
	if id=="":quit(1);return
	var s:Dictionary=w.duels[id];var rows:Array=[]
	for i in range(350):
		if not w.duels.has(id):break
		w.advance_realtime(Motor.DT)
		rows=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_perception"))
		if not rows.is_empty():break
	check(not rows.is_empty(),"actual paid identity contact")
	if rows.is_empty():
		print("DIAG ",JSON.stringify(releases(w)), " results=",JSON.stringify(results(w)), " motors=",JSON.stringify(s.rt.motors))
		quit(1);return
	var victim:Dictionary=w.animals[rows[0].data.target]
	var alias:Dictionary=c if victim.uid==b.uid else b
	var options:Array=[a.uid,alias.uid]
	check(rows[0].data.rt.payload_perception.identity==100 and Stamina.valid_cost(rows[0].data,p.base),"paid bounded identity strength")
	var before:=norm(w.snapshot())
	RT.face(victim,Motor.point(alias)-Motor.point(victim))
	check(RT.Cognition.perceived_identity(w,s,victim,alias,options)==a.uid and RT.Cognition.perceived_identity(w,s,victim,a,options)==alias.uid,"observer sees swapped real identities")
	check(RT.Cognition.perceived_identity(w,s,a,alias,[victim.uid,alias.uid])==alias.uid,"unaffected observer retains identity")
	check(RT.Group.opposing(s,a.uid,victim.uid) and a.species_id==victim.species_id,"canonical entities unchanged")
	var copy:=clone(w);check(copy!=null,"active identity restore")
	var changed:=false
	for i in range(180):
		if not w.duels.has(id):break
		w.advance_realtime(Motor.DT)
		if s.rt.motors[victim.uid].opponent==alias.uid and s.rt.motors[victim.uid].phase in ["windup","dash"]:changed=true;break
	check(changed,"native group AI locks alternate physical body")
	check(clone(w)!=null,"group active state restores after retarget")
	var bad:=w.snapshot()
	if bad.duels.has(id):
		bad.duels[id].rt.motors[victim.uid].perception.identity=99
		check(not Model.new().restore(bad),"forged identity strength denied")
	if w.duels.has(id):Combat.finish(w,id,"interrupted")
	check(clone(w)!=null,"history restores after identity expires")
	test_hostile()
	print("IDENTITY_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
func rest_for_bout(w:Model,a:Dictionary,b:Dictionary)->void:
	w.minute=maxi(int(a.get("spar_retry",0)),int(b.get("spar_retry",0)))+5
	for actor in [a,b]:
		actor.activity="rest";actor.energy=98.0;actor.hunger=5.0;actor.thirst=5.0;actor.sleep_pressure=0.0;actor.stress=0.0
		actor.hp=RT.Vitals.maximum(actor);actor.hp_residual=0.0
		for k in ["rt_position","rt_walk","skill_clock","wound","bleeding"]:actor.erase(k)
	a.cell=w.xy(point(w));b.cell=w.xy(point(w)+Vector2i.RIGHT)
func test_hostile()->void:
	var w:=fixture();w.continuous_ground_enabled=true
	var duo:=pair(w,0.0,0.0);var a:Dictionary=duo[0];var b:Dictionary=duo[1]
	var u=w.individual.unit(a);u.learn_move("SHADOWBALL");a.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"GHOST":100},"payload":[{"kind":"perception","technique":"CAPABILITY_MISIDENTIFY","share":100}]}
	check(P.configure(w,a,recipe),"hostile precursor config")
	for round in range(4):
		if a.skill_research.hits>=P.MASTERY_HITS:break
		if round>0:rest_for_bout(w,a,b)
		var spar:=start(w,a,b)
		check(not spar.is_empty(),"actual practice session")
		if spar.is_empty():break
		for i in range(1200):
			if not w.duels.has(spar.id) or a.skill_research.hits>=P.MASTERY_HITS:break
			w.advance_realtime(Motor.DT)
		if w.duels.has(spar.id):Combat.finish(w,spar.id,"interrupted")
	check(a.skill_research.hits>=P.MASTERY_HITS and P.equip(w,a,true),"actual paid mastery enables hostile use")
	if not a.skill_research.equipped:return
	rest_for_bout(w,a,b)
	var c:=add_actor(w,point(w)+Vector2i.DOWN,0.0)
	check(w.hit(b,a,1,false,{"hostile":true}) and w.hit(c,a,1,false,{"hostile":true}),"actual hostile graph evidence")
	check(RT.Group.start_hostile(w,[a.uid,b.uid,c.uid]),"actual hostile three-body session")
	var id:=w.duel_of(a.uid)
	if id=="":return
	var s:Dictionary=w.duels[id]
	check(not RT.Group.opposing(s,b.uid,c.uid),"allies have no real hostility edge")
	var paid:=false;var saved:=false;var restored:Model=null;var misfire:Dictionary={};var diagnosed:=false
	for i in range(1000):
		if not w.duels.has(id):break
		w.advance_realtime(Motor.DT)
		if restored!=null:restored.advance_realtime(Motor.DT)
		if not paid and releases(w).any(func(e):return e.data.session==id and e.data.has("redirect")):
			paid=true;restored=clone(w);saved=restored!=null
		if restored!=null and not diagnosed and norm(restored.snapshot())!=norm(w.snapshot()):
			diagnosed=true
			var x:Dictionary=w.snapshot();var y:Dictionary=restored.snapshot()
			for key in x:
				if norm(x[key])==norm(y.get(key)):continue
				if x[key] is Dictionary and y.get(key) is Dictionary:
					for k in x[key]:
						if norm(x[key][k])!=norm(y[key].get(k)):print("REPLAY_DIFF ",i," ",key,"/",k," actual=",norm(x[key][k]).left(5000)," restored=",norm(y[key].get(k)).left(5000))
				else:print("REPLAY_DIFF ",i," ",key," actual=",norm(x[key]).right(2000)," restored=",norm(y.get(key)).right(2000))
		var rows:=hits(w).filter(func(e):return e.data.session==id and e.data.get("rt",{}).has("redirect"))
		if not rows.is_empty():misfire=rows[0];break
	check(paid,"misidentified ally attack actually pays")
	check(saved,"paid mistaken strike restores midflight")
	check(not misfire.is_empty(),"actual ally HP reduced by physical contact")
	if not misfire.is_empty():
		check(not RT.Group.opposing(s,misfire.data.attacker,misfire.uid) and misfire.data.hp_after<misfire.data.hp_before,"real ally damage without rewriting hostility")
		check(restored!=null and norm(restored.snapshot())==norm(w.snapshot()),"deterministic mistaken contact replay")
		check(clone(w)!=null,"ally hit receipt restores")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="hit" and e.data.get("rt",{}).has("redirect"):e.data.rt.redirect.target=a.uid;break
		var invalid:=Model.new();invalid.spatial_motion_enabled=true;invalid.realtime_combat_enabled=true;invalid.continuous_ground_enabled=true
		check(not invalid.restore(bad),"forged friendly-fire witness rejected")
	else:
		print("HOSTILE_DIAG ",JSON.stringify(w.events.filter(func(e):return e.data.get("session","")==id and (e.kind=="combat_identity_redirect" or e.kind=="rt_move_released" or e.kind=="battle_action"))))
	if w.duels.has(id):Combat.finish(w,id,"interrupted")
	check(clone(w)!=null,"hostile history restores after session")
