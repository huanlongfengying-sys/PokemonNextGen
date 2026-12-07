extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const V=preload("res://runtime/ecology/ecology_skill_vm.gd")
func run()->void:
	var cond:Dictionary={"op":"all","items":[{"op":"lte","metric":"target_distance","value":24},{"op":"gte","metric":"travel","value":3}]}
	var nested:Dictionary={"op":"if","when":{"op":"eq","metric":"bounces","value":0},"then":[{"op":"shape","form":"net"}],"else":[{"op":"shape","form":"line"}]}
	var code:Array=[{"op":"await","when":cond,"timeout":12,"then":[nested],"else":[{"op":"shape","form":"cloud"}]}]
	var p:=V.compile(code)
	check(not p.is_empty() and V.canonical(p) and V.reactive(p),"nested event program is canonical and tracks real target")
	var close:Dictionary={"targets":[],"bounces":[]}; var far:Dictionary={"targets":[],"bounces":[]}
	for i in range(20):
		close.targets.append([32,0]); far.targets.append([400,0])
	var near:=V.sample(p,"ball",Vector2.ZERO,Vector2.RIGHT,8,close)
	var timeout:=V.sample(p,"ball",Vector2.ZERO,Vector2.RIGHT,13,far)
	check(near.shape=="net" and timeout.shape=="cloud","same program changes behavior with measured target and timeout")
	var air_code:=V.compile([{"op":"if","when":{"op":"gte","metric":"height","value":30},"then":[{"op":"shape","form":"net"}],"else":[{"op":"shape","form":"ball"}]}])
	check(V.sample3(air_code,"ball",Vector3(0,0,36),Vector3.RIGHT,1).shape=="net" and V.sample3(air_code,"ball",Vector3.ZERO,Vector3.RIGHT,1).shape=="ball","shared three-dimensional height condition")
	var bad:Array=code.duplicate(true); bad[0].timeout=60
	check(V.compile(bad).is_empty(),"unbounded wait rejected")
	bad=code.duplicate(true); bad[0].when={"op":"gte","metric":"fake_hp","value":1}
	check(V.compile(bad).is_empty(),"unknown data source rejected")
	bad=[]
	for i in range(64): bad.append({"op":"anchor"})
	bad.append({"op":"resume"})
	check(V.compile(bad).is_empty(),"shared execution budget enforced")
	var w:=fixture(); var actors:=pair(w,1.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":code}
	for actor in actors:
		var u=w.individual.unit(actor); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); u.learn_move("GUST"); actor.merge(u.state,true)
	var compiled:=P.compile(recipe)
	check(not compiled.is_empty() and P.same_recipe(P.compile(P.graph_for(compiled)),compiled),"native recipe graph roundtrip")
	var probe:=a.duplicate(true); probe.moves=probe.moves.filter(func(slot):return slot.id!="STRINGSHOT" and slot.id!="ELECTROWEB")
	check(not P.knows(w,probe,compiled),"unlearned nested form refused even if branch is not taken")
	# Cloud is not a known form in this fixture. Give the timeout branch the
	# already learned line form; both branch bodies are still real choices.
	recipe.vm[0].else=[{"op":"shape","form":"line"}]
	check(P.configure(w,a,recipe),"known branching recipe")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"known real opposing recipe")
	var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var hit:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if not attempted and m.phase=="dash" and int(m.age)>=2:
			attempted=true; copy=clone(w); check(copy!=null,"event wait continuation saves")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.damage>0 and e.data.get("rt",{}).get("carrier",{}).has("vm"))
		if not found.is_empty(): hit=found[0].data; break
	check(not hit.is_empty(),"actual conditional trajectory strikes HP")
	if not hit.is_empty():
		print("CONTROL_RECEIPT ",hit)
		check(hit.rt.carrier.shape=="net" and hit.rt.carrier.trace.targets.size()>0 and Stamina.valid_cost(hit,hit.move),"real near event selects nested net branch")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact replay of nested continuation")
		var forged:=w.snapshot()
		for e in forged.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.get("rt",{}).get("carrier",{}).has("vm"):
				e.data.rt.carrier.vm[0].when.items[0].value=1; break
		check(not Model.new().restore(forged),"forged nested condition refused")
	print("SKILL109_CONTROL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
