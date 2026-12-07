extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var copied:=false
	for seed in range(1,17):
		if attempt(seed): copied=true; break
	check(copied,"actual observed native move borrowed and released in one duel")
	print("COPY059_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func attempt(seed:int)->bool:
	var w:=fixture(); w.rng.seed=seed
	var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors:
		p.contest.smart=255; p.sleep_pressure=0.0
		p.iv.DEFENSE=31; p.ev.DEFENSE=252
	var u=w.individual.unit(a); u.learn_move("MIMIC"); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("BITE"); b.merge(u.state,true)
	var base_moves:=norm(a.moves)
	if not P.configure(w,a,{"base":"MIMIC","carrier":"copy","mix":{"NORMAL":100}}) or not P.configure(w,b,{"base":"BITE","carrier":"part_contact","mix":{"DARK":100}}): return false
	var s:=start(w,a,b)
	if s.is_empty(): return false
	var id:String=s.id
	var initial:=RT.CopySkill.offer(w,s,a).is_empty()
	var mid:Model=null; var grant:Dictionary={}; var continued:=true
	for i in range(1500):
		w.advance_realtime(Motor.DT)
		if mid!=null: mid.advance_realtime(Motor.DT)
		elif grant.is_empty() and w.duels.has(id):
			var m:Dictionary=s.rt.motors[a.uid]
			if m.has("copied"):
				grant=m.copied.duplicate(true)
				mid=clone(w)
				if mid==null: diagnose(w)
		if not w.duels.has(id): break
	var uses:=results(w).filter(func(e):return e.uid==a.uid and e.data.has("copy_origin") and e.data.effect=="damage")
	if uses.is_empty(): return false
	check(initial,"no copy before observed paid technique")
	check(not grant.is_empty() and grant.recipe.base=="BITE","native copy derived from actual opponent BITE")
	check(mid!=null and norm(mid.snapshot())==norm(w.snapshot()),"mid-copy resume deterministic")
	check(norm(a.moves)==base_moves and not RT.pp_entry(a,"BITE").has("id"),"no permanent slot or PP created")
	check(uses[0].data.copy_origin==grant and Stamina.valid_cost(uses[0].data,"BITE"),"borrowed attack pays own original SP")
	check(a.skill_research.recipe.base=="MIMIC" and a.skill_research.hits==1,"only actual mimic grants research credit")
	check(not w.duels.has(id) and clone(w)!=null,"copy ends with duel and historical proof restores")
	if clone(w)==null: diagnose(w)
	var tail:=w.snapshot()
	for i in range(tail.events.size()):
		if tail.events[i].kind=="rt_move_released" and tail.events[i].data.has("copy_origin"):
			tail.events=tail.events.slice(i); break
	check(RT.CopySkill.valid_history(w,tail.duels,tail.events,tail.animals),"completed copy survives bounded history eviction")
	var altered:Dictionary=tail.duplicate(true)
	for e in altered.events:
		if e.kind=="battle_action" and e.data.has("copy_origin"): e.data.copy_origin.serial+=1; break
	check(not RT.CopySkill.valid_history(w,altered.duels,altered.events,altered.animals),"retained copied release and impact must agree")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="battle_action" and e.data.has("copy_origin"): e.data.copy_origin.serial+=100; break
	var verify:=clone(w)
	check(verify!=null and not verify.restore(bad),"forged demonstration denied by compatible restore")
	return true
func diagnose(w:Model)->void:
	var snap:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	print("COPY_DIAG combat=",Combat.valid(w,snap.duels,snap.animals,int(snap.minute),int(snap.next_duel))," receipts=",Combat.valid_receipts(w,snap.events,snap.animals,snap.totals,int(snap.minute))," research=",P.valid_research_receipts(snap.animals,snap.events)," copy=",RT.CopySkill.valid_history(w,snap.duels,snap.events,snap.animals))
	for e in snap.events:
		if e.kind=="battle_action" and (e.data.has("copy_origin") or e.data.move=="MIMIC"):
			print("COPY_DIAG ",e)
