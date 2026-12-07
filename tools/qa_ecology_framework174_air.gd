extends "res://tools/qa_ecology_unified_motion.gd"
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
func run()->void:
	for move in ["GUST","PECK","WINGATTACK"]: test_move(move)
	print("FRAMEWORK174_AIR_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_move(move:String)->void:
	var w:=fixture(); w.minute=420
	var a:Dictionary={}; var b:Dictionary={}
	for y in range(30,43):
		for x in range(6,26):
			var p:=Vector2i(x,y); var q:=p+Vector2i(2,0)
			var probe:Dictionary={"uid":"probe","species_id":"PIDGEY","is_egg":false,"size_value":0.5,"attached":""}
			if not Space.landing_clear(w,probe,p) or not Space.landing_clear(w,probe,q): continue
			if not Space.permits(w,probe,Vector3(p.x*32,p.y*32,0),Vector3(p.x*32,p.y*32,36)) or not Space.permits(w,probe,Vector3(q.x*32,q.y*32,0),Vector3(q.x*32,q.y*32,36)): continue
			a=add(w,"PIDGEY",p); b=add(w,"PIDGEY",q)
			if not a.is_empty() and not b.is_empty(): break
			if not a.is_empty(): w.animals.erase(a.uid); a={}
			if not b.is_empty(): w.animals.erase(b.uid); b={}
		if not a.is_empty() and not b.is_empty(): break
	check(not a.is_empty() and not b.is_empty(),"legal bird air fixture")
	if a.is_empty() or b.is_empty(): quit(1); return
	for v in [a,b]:
		var unit=w.individual.unit(v); unit.learn_move("TACKLE",0); v.merge(unit.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0
		v.contest.smart=255
		var learner=w.individual.unit(v); learner.learn_move(move); v.merge(learner.state,true)
		var row:Dictionary=w.individual.catalog.get_record("moves",move)
		var plan:Dictionary={"base":move,"carrier":RT.Program.FORMS[move],"mix":{row.type:100},"materialize":true,"vm":[{"op":"contact_off"},{"op":"wait","ticks":2},{"op":"if","when":{"op":"all","items":[{"op":"gte","metric":"self_energy","value":15},{"op":"gte","metric":"material_heat","value":10}]},"then":[{"op":"contact_on"},{"op":"track","rate":5}],"else":[{"op":"anchor"}]}],"payload":[{"kind":"damage","share":100,"when":{"op":"gte","metric":"self_energy","value":10}}]}
		check(RT.Program.configure(w,v,plan),move+" live/material recipe")
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"actual takeoff")
	a.direction=6; b.direction=4; b.nature="TIMID"
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"actual air spar accepted")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]; var m:Dictionary=s.rt.motors[a.uid]
	if not RT.Program.melee(move): check(RT.air_arm(w,s,a,b,m),"actual 3D attack preparation")
	var copy:Model=null; var saved:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and w.events.any(func(e):return e.kind=="rt_move_released" and e.data.move==move):
			saved=true; copy=clone(w)
		if not w.duels.has(s.id): break
	var found:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.move==move and e.data.effect in ["damage","defense","debuff"])
	check(not found.is_empty(),move+" actual 3D effect")
	if not found.is_empty():
		var d:Dictionary=found[0].data; var c:Dictionary=d.rt.air_contact
		check(c.age>=3 and c.trace.sensors.size()==c.age and c.trace.sensors.back().self_energy>=15 and d.rt.payload_sensors.self_energy>=10,move+" actual 3D sensor-selected contact window")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.data.move==move and e.data.rt.has("air_contact") and e.data.rt.air_contact.has("trace"):
				e.data.rt.air_contact.trace.sensors.pop_back(); break
		check(not preload("res://runtime/ecology/caterpie_world.gd").new().restore(bad),move+" reject missing live observation")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,move+" exact resume")