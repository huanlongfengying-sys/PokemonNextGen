extends "res://tools/qa_ecology_unified_motion.gd"
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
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
	check(not a.is_empty() and not b.is_empty(),"actual aerial fixture")
	if a.is_empty() or b.is_empty(): quit(1); return
	var recipe:Dictionary={"base":"GUST","carrier":"line","mix":{"NORMAL":100},"payload":[{"kind":"guard","share":100,"technique":"PROTECT"}]}
	var incoming:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"delay":20}
	for v in [a,b]:
		var unit=w.individual.unit(v); var j:=0
		for move in ["GUST","PROTECT"]:
			if not unit.state.moves.any(func(m):return m.id==move): unit.learn_move(move,-1 if unit.state.moves.size()<4 else j)
			j+=1
		v.merge(unit.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0; v.contest.smart=255
		check(P.configure(w,v,recipe if v.uid==a.uid else incoming),"learned actual air guard/incoming recipe")
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"actual takeoff")
	a.direction=6; b.direction=4; b.nature="TIMID"
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"legal air spar")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]
	var m:Dictionary=s.rt.motors[a.uid]
	check(RT.air_arm(w,s,a,b,m),"guard preparation")
	check(RT.air_arm(w,s,b,a,s.rt.motors[b.uid]),"incoming preparation")
	var hp:int=a.hp
	var copy:Model=null; var grant:Dictionary={}; var intercept:Dictionary={}
	for i in range(900):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if grant.is_empty() and m.has("guard_field"):
			grant=m.guard_field.duplicate(true); copy=clone(w)
			check(copy!=null and grant.capacity==840 and grant.radius==36,"paid 3D shield restores")
		var records:=w.events.filter(func(e):return e.kind=="skill_guard_intercepted" and e.uid==a.uid)
		if not records.is_empty(): intercept=records[0].data; break
	check(not intercept.is_empty(),"actual aerial projectile interception")
	if not intercept.is_empty():
		print("AIR_GUARD ",intercept)
		check(intercept.center.size()==3 and intercept.center[2]>0 and intercept.at[2]>0,"real spatial interception above ground")
		check(intercept.before==840 and intercept.energy==840 and intercept.after==0 and a.hp==hp,"finite shield budget blocks HP damage")
		check(Motor.unpack3(intercept.center).distance_to(Motor.unpack3(intercept.at))>RT.BodySkill.Body.collision_volume(a).x+float(RT.Carrier.spec("line").width),"intercept outside body volume")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact 3D guard replay")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_guard_intercepted": e.data.at[2]+=50; break
		check(not Model.new().restore(bad),"forged altitude rejected")
	print("SKILL106_AIR_GUARD_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
