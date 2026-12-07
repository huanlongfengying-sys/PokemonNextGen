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
	check(not a.is_empty() and not b.is_empty(),"legal bird air fixture")
	if a.is_empty() or b.is_empty(): quit(1); return
	for v in [a,b]:
		var unit=w.individual.unit(v); unit.learn_move("TACKLE",0); v.merge(unit.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0
		v.contest.smart=255
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"actual takeoff")
	a.direction=6; b.direction=4; b.nature="TIMID"
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"actual air spar accepted")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]; var m:Dictionary=s.rt.motors[a.uid]
	check(RT.air_arm(w,s,a,b,m),"actual 3D attack preparation")
	var legal:=true; var saved:=false; var same:=true; var copy:Model=null
	var initial:=Motor.point3(w,b); var travel:=0.0
	for i in range(160):
		var old:=Motor.point3(w,b)
		w.advance_realtime(Motor.DT)
		var delta:=old.distance_to(Motor.point3(w,b)); travel+=delta
		if delta>Motor.COMBAT_MAX_PX*Motor.DT+0.01:
			if legal: print("AIR_STEP_FAIL tick=",i," delta=",delta," old=",old," new=",Motor.point3(w,b))
			legal=false
		if copy!=null:
			copy.advance_realtime(Motor.DT)
			var equal:=norm(copy.snapshot())==norm(w.snapshot())
			if same and not equal:
				var ws:=w.snapshot(); var cs:=copy.snapshot()
				for key in ws:
					if norm(ws[key])!=norm(cs.get(key)): print("AIR_RESTORE_DIFF tick=",i," key=",key, " original=",ws[key] if key=="duels" else "", " clone=",cs.get(key) if key=="duels" else "")
				for uid in ws.animals:
					for key in ws.animals[uid]:
						if norm(ws.animals[uid][key])!=norm(cs.animals[uid].get(key)): print("AIR_ACTOR_DIFF ",uid," ",key," ",ws.animals[uid][key]," vs ",cs.animals[uid].get(key))
			same=same and equal
		if not saved and w.events.any(func(e):return e.kind=="rt_evade_started" and e.uid==b.uid):
			saved=true; copy=clone(w); check(copy!=null,"air evade mid-flight restores")
		if w.events.any(func(e):return e.kind=="battle_action" and e.uid==a.uid): break
	var debit:=w.events.filter(func(e):return e.kind=="rt_evade_started" and e.uid==b.uid)
	check(debit.size()==1 and Stamina.valid_cost(debit[0].data,"EVADE"),"one paid air dodge")
	check(saved and same and legal and travel>1.0 and Motor.point3(w,b).distance_to(initial)>1.0,"actual bounded 3D response and deterministic resume")
	check(b.get("move_memory",{}).has("TACKLE"),"air encounter teaches actual move")
	check(clone(w)!=null,"air outcome restores")
	print("AIR_COGNITION_QA ",checks," failed=",failures," travelled=",travel)
	quit(0 if failures.is_empty() else 1)
