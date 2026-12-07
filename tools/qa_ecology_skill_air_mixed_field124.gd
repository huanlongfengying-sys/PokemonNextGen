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
	var recipe:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"multi":true,"vm":[{"op":"wait","ticks":18},{"op":"anchor"}],"split":[{"angle":0,"share":50,"delivery":{"mode":"pulse","start":19,"interval":48,"count":3,"detach":true}},{"angle":5,"share":50,"vm":[{"op":"wait","ticks":2},{"op":"track","rate":10}]}],"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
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
	var saved:=false; var copy:Model=null; var found:Dictionary={}; var active_again:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and s.rt.get("fields",{}).values().any(func(f):return f.owner==a.uid):
			saved=true; copy=clone(w)
			var f:Dictionary=s.rt.fields.values().filter(func(x):return x.owner==a.uid)[0]
			check(int(f.attack.spent_children)&2==2 and int(s.rt.ticks)-int(f.attack.start)==60,"short aerial branch retired before detachment")
		active_again=active_again or (s.rt.get("fields",{}).values().any(func(f):return f.owner==a.uid) and m.phase in ["ready","windup"])
		var hits:=w.events.filter(func(e):return e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("branch_rows") and e.data.effect=="branch_multi")
		if not hits.is_empty(): found=hits[0].data; break
		if not w.duels.has(s.id): break
	check(not found.is_empty(),"actual 3D composite contact")
	if not found.is_empty():
		print("AIR_RECEIPT ",found)
		check(found.rt.branch_rows.size()==4 and found.rt.branch_rows.all(func(r):return r.effect=="speed") and found.rt.source_z>0,"three aerial pulses and one tracking contact")
		var parts:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.rt.get("branch_partial",false) and e.data.rt.attack==found.rt.attack)
		check(parts.size()>=2 and parts.any(func(e):return e.data.rt.get("detached",false) and e.data.rt.air_contact.age>60) and active_again,"actual late 3D field and caster free")
		check(parts.any(func(e):return e.data.rt.air_contact.branch==1 and e.data.rt.air_contact.age<=60) and parts.filter(func(e):return e.data.rt.air_contact.age>60).all(func(e):return e.data.rt.air_contact.branch==0),"actual mixed aerial lifetimes")
		var total:=0
		for e in parts: total+=int(e.data.rt.payload_budget.share)
		check(total==100 and releases_for(w,a,found).size()==1,"conserved aerial budget")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"aerial composite exact resume")
		var restored:=clone(w)
		if restored!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.data.rt.get("branch_partial",false): e.data.rt.air_contact.to[2]+=100; break
			check(not restored.restore(forged),"forged 3D impact rejected")
	print("SKILL124_AIR_MIXED_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)

func releases_for(w:Model,a:Dictionary,d:Dictionary)->Array:
	return w.events.filter(func(e):return e.kind=="rt_move_released" and e.uid==a.uid and int(e.data.attack)==int(d.rt.attack))
