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
	var D=RT.EntityRuntime.Dynamic
	for v in [a,b]:
		var unit=w.individual.unit(v); var j:=0
		for move in ["GUST","STRINGSHOT"]:
			if not unit.state.moves.any(func(m):return m.id==move): unit.learn_move(move,-1 if unit.state.moves.size()<4 else j)
			j+=1
		v.merge(unit.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0; v.contest.smart=255
		var rows:Array=[]
		for k in range(2):
			var after:Array=[{"op":"wait","ticks":3},{"op":"resume"},{"op":"velocity","percent":100}]
			if v.uid==b.uid: after.append_array([{"op":"turn","degrees":90},{"op":"turn","degrees":90}])
			after.append({"op":"track","rate":10})
			rows.append({"angle":k*5,"share":50,"vm":[{"op":"wait","ticks":1}],"after_fusion":after})
		var recipe:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"coalesce":true,"couple":true,"split":rows,"multi":true,"payload":[{"kind":"damage","share":100}]}
		check(RT.Program.configure(w,v,recipe),"learned independent air payload")
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"actual takeoff")
	a.direction=6; b.direction=4
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"legal aerial spar")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]
	check(RT.air_arm(w,s,a,b,s.rt.motors[a.uid]) and RT.air_arm(w,s,b,a,s.rt.motors[b.uid]),"both independently paid preparations")
	var copy:Model=null; var fused:=false; var separated:=false; var actual:=false
	var hp0:int=int(a.hp)+int(b.hp)
	for i in range(160):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		var ev:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused")
		if not fused and not ev.is_empty():
			fused=true
			var d:Dictionary=ev[0].data; print("AIR_COLLISION ",d.solution)
			check(d.sources.size()==4 and d.solution.center[2]>0 and Motor.unpack3(d.solution.velocity).length()<0.01,"four actual airborne sources cancel opposing motion at altitude")
			copy=clone(w); check(copy!=null,"actual fused aerial reload")
		if fused:
			separated=separated or w.events.any(func(e):return e.kind=="skill_carrier_separated" and e.data.sources.all(func(x):return x.has("resume")))
			actual=actual or w.events.any(func(e):return e.kind=="hit" and e.data.get("rt",{}).get("air_contact",{}).get("resume",{}).get("fusion",false))
		if w.events.filter(func(e):return e.kind=="battle_action" and e.data.rt.has("branch_rows") and e.data.effect=="branch_multi").size()>=2: break
		if not w.duels.has(s.id): break
	check(fused and separated,"actual airborne fusion and re-separation")
	check(actual and int(a.hp)+int(b.hp)<hp0,"post-fusion 3D native HP changes")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact airborne collision continuation")
	if fused:
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="skill_carrier_collision_fused": e.data.solution.center[2]+=10; break
		check(not Model.new().restore(bad),"forged altitude rejected")
	print("FRAMEWORK149_AIR_COLLISION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
