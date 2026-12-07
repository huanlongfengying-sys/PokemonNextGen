extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	for mode in ["guard","water"]: test_interaction(mode)
	print("SKILL126_RELAUNCH_INTERACTION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_interaction(mode:String)->void:
	var w:=Model.new(); w.environment_enabled=mode=="water"; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var c:=add_actor(w,w.pos(a.cell)+Vector2i(3 if mode=="water" else 2,0),0.0); actors.append(c)
	var ids:Array=[]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball" if mode=="water" else "line","mix":{"FIRE":100} if mode=="water" else {"NORMAL":100},"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":8},{"op":"relaunch","turn":0},{"op":"attach","interval":5}]},"multi":true}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"damage","share":100}],"split":[{"angle":0,"share":50},{"angle":5,"share":50}],"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	var safe_hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}],"delivery":{"mode":"attach","interval":8,"count":2}}
	var guard:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"multi":true,"payload":[{"kind":"guard","share":100,"technique":"PROTECT"}],"delivery":{"mode":"pulse","start":7,"interval":32,"count":2},"vm":[{"op":"wait","ticks":6},{"op":"anchor"}]}
	for p in actors:
		ids.append(p.uid)
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL")
		u.learn_move("EMBER" if mode=="water" and p.uid==a.uid else "PROTECT" if mode=="guard" and p.uid==c.uid else "GUST"); p.merge(u.state,true)
		for x in actors:
			if p.uid!=x.uid: p.relationships[x.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}
		print("ACTOR ",p.uid," moves=",p.moves," eligible=",P.knows(w,p,recipe if p.uid==a.uid else guard if mode=="guard" and p.uid==c.uid else safe_hold if mode=="guard" and p.uid==b.uid else hold)); check(P.configure(w,p,recipe if p.uid==a.uid else guard if mode=="guard" and p.uid==c.uid else safe_hold if mode=="guard" and p.uid==b.uid else hold),mode+" learned composite")
	var water_before:=0
	if mode=="water":
		var cell:=w.pos(a.cell)+Vector2i(2,0)
		var old_id:=w.resource_at(cell)
		if old_id!="": w.resources.erase(old_id)
		w.soil.erase(w.key(cell)); w.water_cells[w.key(cell)]=w.xy(cell)
		var pond:Dictionary=w.resources["water:pond"]
		pond.environment.area=w.water_cells.size(); pond.capacity=w.Entities.capacity(pond)
		water_before=pond.stock; w._rebuild_geometry()
	check(Combat.start_group(w,ids),mode+" actual group")
	var id:=w.duel_of(a.uid)
	if id=="": return
	var s:Dictionary=w.duels[id]
	for p in actors:
		var target:Dictionary=w.animals[s.rt.motors[p.uid].opponent]
		RT.face(p,Motor.point(target)-Motor.point(p)); check(RT.arm(w,s,p,target),mode+" actual preparation")
	var terminal:Dictionary={}; var reaction:Dictionary={}; var copy:Model=null; var attempted:=false
	for i in range(1200):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.attack.get("branch_rows",[]).size()==2:
			attempted=true
			copy=Model.new(); copy.environment_enabled=w.environment_enabled; copy.spatial_motion_enabled=true; copy.realtime_combat_enabled=true
			if not copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))): copy=null
			check(copy!=null,mode+" actual attached save")
		var events:=w.events.filter(func(e):return (e.kind=="skill_material_contact" and e.uid==a.uid if mode=="water" else e.kind=="skill_guard_intercepted" and e.data.get("source")==a.uid) and e.data.get("sweep",{}).has("resume"))
		if not events.is_empty(): reaction=events[0].data
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	if reaction.is_empty(): print("DIAG ",mode," ",w.events.filter(func(e):return e.kind in ["battle_action","skill_guard_intercepted","skill_material_contact"]))
	check(not reaction.is_empty(),mode+" actual restarted flight blocked")
	check(not terminal.is_empty(),mode+" terminal")
	if not reaction.is_empty() and not terminal.is_empty():
		print("RELAUNCH_REACTION ",mode," ",reaction)
		check(terminal.rt.branch_rows.size()==2 and reaction.energy==600 and (reaction.share==50 and reaction.spent_slots==2 if mode=="water" else reaction.spent==2),"only remaining paid half is consumed")
		if mode=="water": check(reaction.kind=="quench" and reaction.after==0 and w.resources["water:pond"].stock==water_before,"quench conserves water")
		else: check(reaction.before-reaction.after==600 and reaction.after>=0,"guard consumes exact incoming remainder")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),mode+" exact deterministic replay")
		var verifier:=Model.new(); verifier.environment_enabled=w.environment_enabled; verifier.spatial_motion_enabled=true; verifier.realtime_combat_enabled=true
		check(verifier.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),mode+" actual final restore")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind in ["skill_material_contact","skill_guard_intercepted"] and e.data.get("sweep",{}).has("resume"):
				e.data.sweep.resume.origin[0]+=50; break
		check(not verifier.restore(bad),mode+" forged reflight origin refused")
