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
	var rows:Array=[]
	for j in range(3):
		var sign1:int=-1 if j<2 else 1
		var sign2:int=-1 if j==0 else 1
		rows.append({"angle":[-45,0,45][j],"share":[30,30,40][j],"vm":[{"op":"wait","ticks":1},{"op":"turn","degrees":sign1*45},{"op":"velocity","percent":25},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign1*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign1*45},{"op":"wait","ticks":2},{"op":"turn","degrees":sign2*45},{"op":"wait","ticks":4},{"op":"turn","degrees":-sign2*90},{"op":"wait","ticks":4},{"op":"turn","degrees":sign2*45},{"op":"velocity","percent":100}]})
	var phases:Array=[{"at":0,"groups":[[-45,0,45]]},{"at":1,"groups":[[-45,0],[45]]},{"at":9,"groups":[[-45,0,45]]},{"at":11,"groups":[[-45],[0,45]]},{"at":19,"groups":[[-45,0,45]]}]
	var recipe:Dictionary={"base":"GUST","carrier":"line","mix":{"FLYING":100},"topology":phases,"split":rows,"multi":true,"payload":[{"kind":"damage","share":100}]}
	for v in [a,b]:
		var unit=w.individual.unit(v); var j:=0
		for move in ["GUST","STRINGSHOT"]:
			if not unit.state.moves.any(func(m):return m.id==move): unit.learn_move(move,-1 if unit.state.moves.size()<4 else j)
			j+=1
		v.merge(unit.state,true)
		v.energy=98.0; v.stress=0.0; v.sleep_pressure=0.0; v.contest.smart=255
		check(RT.Program.configure(w,v,recipe),"learned independent air payload")
		var p:=w.pos(v.cell)
		Space.step(w,v,p,p,"fly",true,0)
		check(finish(w,v) and Space.airborne(v),"actual takeoff")
	a.direction=6; b.direction=4; b.nature="TIMID"
	a.relationships[b.uid]={"affinity":80,"trust":80,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(w.Combat.start_air(w,a,b,"spar"),"legal aerial spar")
	if w.duel_of(a.uid)=="": quit(1); return
	var s:Dictionary=w.duels[w.duel_of(a.uid)]; var m:Dictionary=s.rt.motors[a.uid]
	check(RT.air_arm(w,s,a,b,m),"actual paid aerial preparation")
	var saved:=false; var copy:Model=null; var found:Dictionary={}; var single:=false; var split_seen:=false; var joined:=false; var joined_copy:Model=null
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if joined_copy!=null: joined_copy.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		elif not saved and w.events.any(func(e):return e.kind=="rt_move_released" and e.data.move=="GUST"):
			saved=true; copy=clone(w)
		if m.phase=="dash" and m.attack.get("program",{}).has("topology"):
			var points:=RT.AirSkill.visual_points(a,m,w)
			single=single or int(m.age)>0 and int(m.age)<=1 and points.size()==1
			split_seen=split_seen or int(m.age)>1 and points.size()==2
			if int(m.attack.get("topology_stage",0))==4 and points.size()==1:
				joined=true
				if joined_copy==null: joined_copy=clone(w)
		var hits:=w.events.filter(func(e):return e.kind=="battle_action" and e.data.rt.has("branch_rows") and e.data.effect=="branch_multi" and e.uid==a.uid)
		if not hits.is_empty(): found=hits[0].data; break
		if not w.duels.has(s.id): break
	check(single and split_seen and joined,"real air stem repeatedly splits and rejoins")
	var transitions:=w.events.filter(func(e):return e.kind=="skill_topology_transition" and e.uid==a.uid and e.data.attack==found.get("rt",{}).get("attack",-1))
	print("AIR_TRANSITIONS ",transitions.map(func(e):return [e.data.attack,e.data.stage,e.data.groups]))
	check(transitions.size()==4 and transitions.all(func(e):return e.data.groups.all(func(g):return g.point.size()==3 and g.point[2]>0)),"actual four 3D topology transitions")
	check(not found.is_empty(),"actual 3D composite contact")
	if not found.is_empty():
		print("AIR_RECEIPT ",found)
		check(found.rt.branch_rows.size()==1 and found.rt.branch_rows.all(func(r):return r.amount>0) and found.rt.source_z>0,"one conserved aerial merged hit")
		var snap:=JSON.parse_string(JSON.stringify(w.snapshot())) as Dictionary
		print("FORK_DIAG replay=",copy!=null and norm(copy.snapshot())==norm(w.snapshot())," clone=",clone(w)!=null," receipts=",w.Combat.valid_receipts(w,snap.events,snap.animals,snap.totals,int(snap.minute))," branch=",RT.Program.Branch.valid_history(snap.duels,snap.events)," research=",RT.Program.valid_research_receipts(snap.animals,snap.events))
		for e in snap.events:
			if e.kind=="battle_action" and e.data.get("program",{}).has("fork_after"):
				var d:Dictionary=e.data
				var source:Dictionary=snap.animals[e.uid]; var target:Dictionary=snap.animals[d.target]
				var c:=RT.Program.Branch.contact(d.rt)
				print("FORK_PROOF ",d.serial," ",d.rt.reason," age=",c.get("age")," proof=",RT.valid_proof(w,d,source,target,d.damage>0)," branch=",RT.Program.Branch.valid_proof(d)," payload=",RT.Program.Payload.valid(w,d,w.individual.species(target).types,d.damage>0,source)," branch_match=",RT.Carrier.branch_matches(c,d.program) if d.rt.has("carrier") else true)
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and joined_copy!=null and norm(joined_copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"aerial merged exact resume")
		var restored:=clone(w)
		if restored!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.data.rt.get("branch_partial",false): e.data.rt.air_contact.to[2]+=100; break
			check(not restored.restore(forged),"forged 3D impact rejected")
	print("FRAMEWORK133_AIR_TOPOLOGY_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
