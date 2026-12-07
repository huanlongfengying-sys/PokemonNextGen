extends "res://tools/qa_ecology_unified_motion.gd"
const RT=preload("res://runtime/ecology/ecology_realtime_combat.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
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
	check(not a.is_empty() and not b.is_empty(),"legal air fixture")
	if a.is_empty() or b.is_empty(): quit(1); return
	var recipe:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"multi":true,"delivery":{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":5},{"op":"relaunch","turn":180,"return":true,"vm":[{"op":"wait","ticks":5},{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"track","rate":10}]},{"op":"attach","interval":5}]},"payload":[{"kind":"damage","share":100}]}
	for v in [a,b]:
		var unit=w.individual.unit(v); var j:=0
		for move in ["GUST","STRINGSHOT"]:
			if not unit.state.moves.any(func(m):return m.id==move): unit.learn_move(move,-1 if unit.state.moves.size()<4 else j)
			j+=1
		v.merge(unit.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0; v.contest.smart=255
		check(RT.Program.configure(w,v,recipe if v.uid==a.uid else {"base":"GUST","carrier":"line","mix":{"FLYING":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"learned independent air payload")
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"actual takeoff")
	a.direction=6; b.direction=4; b.nature="TIMID"
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"legal aerial spar")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]; var m:Dictionary=s.rt.motors[a.uid]
	check(RT.air_arm(w,s,a,b,m),"actual paid aerial preparation")
	check(RT.air_arm(w,s,b,a,s.rt.motors[b.uid]),"actual opponent preparation")
	var saved:=false; var copy:Model=null; var found:Dictionary={}; var clear:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and m.attack.get("branch_rows",[]).size()==2:
			var seed:=RT.Program.Delivery.resume_for(w,m,0)
			if seed.has("trace"):
				var pos:Vector3=RT.Program.Delivery.resume_state(seed,recipe.carrier,int(m.age)).point
				if RT.AirSkill.fraction(pos,pos,Motor.point3(w,b),RT.AirSkill.extent(b,recipe.carrier))<0:
					clear=true; saved=true; copy=clone(w); check(copy!=null,"live 3D resumed path saves")
		var hits:=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("branch_rows") and e.data.effect=="branch_multi")
		if not hits.is_empty(): found=hits[0].data; break
		if not w.duels.has(s.id): break
	check(clear,"actual clearance in 3D")
	check(not found.is_empty(),"actual 3D composite contact")
	if not found.is_empty():
		print("AIR_RECEIPT ",found)
		check(found.rt.branch_rows.size()==4 and found.rt.branch_rows.all(func(r):return r.effect not in ["miss","immune"]) and found.rt.source_z>0,"four actual effects including return")
		var parts:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.rt.get("branch_partial",false) and e.data.rt.attack==found.rt.attack)
		check(parts.size()==4 and parts[1].data.rt.air_contact.has("attachment") and parts[2].data.rt.air_contact.has("resume") and parts[3].data.rt.air_contact.has("attachment"),"real 3D attachment and re-entry")
		if parts.size()==4:
			var proof:Dictionary=parts[2].data.rt.air_contact; var seed:Dictionary=proof.resume
			check(seed.origin.size()==3 and seed.trace.uid==b.uid and seed.origin==parts[1].data.rt.air_contact.attachment.center and proof.age>seed.age+5,"measured 3D resumed origin and homing")
			var total:=0
			for e in parts: total+=int(e.data.rt.payload_budget.share)
			check(total==100,"conserved four effects")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"aerial composite exact resume")
		var restored:=clone(w)
		if restored!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.data.rt.get("branch_partial",false): e.data.rt.air_contact.to[2]+=100; break
			check(not restored.restore(forged),"forged 3D impact rejected")
	print("SKILL128_AIR_RETURN_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
