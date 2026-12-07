extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const V=preload("res://runtime/ecology/ecology_skill_vm.gd")
func run()->void:
	var code:Array=[{"op":"while","limit":8,"when":{"op":"gte","metric":"target_distance","value":24},"body":[{"op":"velocity","percent":50},{"op":"wait","ticks":1}]},{"op":"if","when":{"op":"lte","metric":"target_distance","value":24},"then":[{"op":"shape","form":"net"}],"else":[{"op":"shape","form":"line"}]}]
	var compiled:=V.compile(code)
	check(not compiled.is_empty() and V.canonical(compiled) and V.reactive(compiled),"canonical bounded dynamic loop")
	var near:Dictionary={"targets":[],"bounces":[]}; var far:Dictionary={"targets":[],"bounces":[]}
	for i in range(20): near.targets.append([32,0]); far.targets.append([400,0])
	var early:=V.sample(compiled,"ball",Vector2.ZERO,Vector2.RIGHT,8,near)
	var later:=V.sample(compiled,"ball",Vector2.ZERO,Vector2.RIGHT,10,far)
	check(early.shape=="net" and later.shape=="line" and early.pc<later.pc,"same program exits early on measured distance or reaches limit")
	var condition:Dictionary={"op":"gte","metric":"age","value":0}
	var inner:Dictionary={"op":"while","limit":8,"when":condition,"body":[{"op":"anchor"}]}
	check(V.compile([{"op":"while","limit":8,"when":condition,"body":[inner]}]).is_empty(),"nested worst-case work exceeds shared budget")
	var instant:=V.compile([{"op":"while","limit":8,"when":condition,"body":[{"op":"turn","degrees":5}]},{"op":"anchor"}])
	var stopped:=V.sample(instant,"ball",Vector2.ZERO,Vector2.RIGHT,1)
	check(stopped.anchored and stopped.pc==18 and absf(stopped.heading.angle()-deg_to_rad(40))<0.001,"zero-wait loop ends at bound")
	var w:=fixture(); var duo:=pair(w,1.0,0.0); var a:Dictionary=duo[0]; var b:Dictionary=duo[1]
	for actor in duo:
		var u=w.individual.unit(actor); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); u.learn_move("GUST"); actor.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":code}
	check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe) and P.configure(w,a,recipe),"known dynamic loop graph")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual waiting opponent")
	var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var hit:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.phase=="dash" and int(m.age)>=2:
			attempted=true; copy=clone(w); check(copy!=null,"actual live loop continuation restores")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.damage>0 and e.data.get("rt",{}).get("carrier",{}).has("vm"))
		if not found.is_empty(): hit=found[0].data; break
	check(not hit.is_empty(),"real loop driven contact")
	if not hit.is_empty():
		print("LOOP_RECEIPT ",hit)
		check(hit.rt.carrier.shape=="net" and Stamina.valid_cost(hit,hit.move),"dynamic early termination selects net and canonical HP")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact live loop replay")
		var forged:=w.snapshot()
		for e in forged.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.get("rt",{}).get("carrier",{}).has("vm"):
				e.data.rt.carrier.vm[0].limit=99; break
		check(not Model.new().restore(forged),"forged loop limit refused")
	print("SKILL111_LOOP_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
