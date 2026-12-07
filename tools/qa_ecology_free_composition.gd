extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	test_parallel()
	for part in ["","mouth"]: exercise(part)
	print("FREE_COMPOSITION ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func test_parallel()->void:
	var raw:Array=[{"op":"parallel","lanes":[[{"op":"wait","ticks":3},{"op":"velocity","percent":25}],[{"op":"wait","ticks":1},{"op":"contact_off"}]]},{"op":"contact_on"}]
	var code:=P.VM.compile(raw)
	check(not code.is_empty(),"parallel independent waits compile")
	var state:=P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,2)
	check(not state.contact_enabled and is_equal_approx(state.speed,1.0),"short lane completes while longer lane waits")
	state=P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,4)
	check(state.contact_enabled and is_equal_approx(state.speed,0.25),"parent resumes only after all lanes finish")
	check(P.VM.compile([{"op":"parallel","lanes":[[{"op":"wait","ticks":1}],[]]}]).is_empty(),"empty lane rejected")
	var nested:Array=[{"op":"parallel","lanes":[[{"op":"parallel","lanes":[[{"op":"wait","ticks":2},{"op":"velocity","percent":25}],[{"op":"wait","ticks":1},{"op":"contact_off"}]]},{"op":"velocity","percent":50}],[{"op":"wait","ticks":4}]]},{"op":"contact_on"}]
	code=P.VM.compile(nested)
	check(not code.is_empty() and not P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,3).contact_enabled and is_equal_approx(P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,3).speed,0.5),"nested join does not block sibling lane")
	check(P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,5).contact_enabled,"nested parallel outer join")
func exercise(part:String)->void:
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	for actor in [a,b]:
		actor.size_value=0.5; actor.energy=98.0; actor.hunger=5.0; actor.thirst=5.0; actor.activity="rest"; actor.stress=0.0; actor.sleep_pressure=0.0; actor.entertainment=25.0; actor.social=25.0; actor.nature="JOLLY"
		actor.moves=actor.moves.filter(func(m):return not P.ranged(m.id) and not P.melee(m.id))
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var moves:=norm(a.moves)
	var raw:Dictionary={"carrier":"line" if part=="" else "part_contact","mix":{"ELECTRIC":100},"vm":[{"op":"remember","slot":"r0","value":{"op":"min","left":{"metric":"self_hp"},"right":{"metric":"material_conductivity"}}},{"op":"motion","param":"velocity","value":{"metric":"r0"}},{"op":"if","when":{"op":"gte","left":{"metric":"r0"},"right":{"const":50}},"then":[{"op":"contact_on"}],"else":[{"op":"contact_off"}]}],"payload":[{"kind":"damage","share":100,"when":{"op":"gte","left":{"op":"add","left":{"metric":"material_conductivity"},"right":{"metric":"self_hp"}},"right":{"const":150}}}]}
	if part!="": raw.part=part
	var ops:Array=raw.vm
	raw.vm=[{"op":"parallel","lanes":[[ops[0],ops[1],{"op":"wait","ticks":2}],[ops[2],{"op":"wait","ticks":1}]]}]
	var recipe:=P.compile(raw); var id:String=Cap.ID if part=="" else Cap.part_id(part)
	check(not recipe.is_empty() and recipe.base==id and not raw.has("base") and P.knows(w,a,recipe),id+" no original move required")
	if recipe.is_empty(): return
	check(P.same_recipe(P.graph_for(raw),recipe),id+" legacy graph compatibility")
	var code:=P.Delivery.code(recipe,0)
	var tr:Dictionary={"targets":[[32,0]],"bounces":[],"sensors":[{"self_hp":80.0}]}
	var state:=P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,1,tr)
	check(absf(state.speed-0.8)<0.001 and state.contact_enabled,id+" arithmetic controls actual motion parameter")
	tr.sensors[0].self_hp=30.0
	state=P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,1,tr)
	check(absf(state.speed-0.3)<0.001 and not state.contact_enabled,id+" same program changes contact and velocity from live input")
	check(P.configure(w,a,raw) and norm(a.moves)==moves,id+" native research selection")
	check(P.configure(w,b,{"carrier":"line","mix":{"ELECTRIC":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),id+" opposing native skill")
	var s:=start(w,a,b); check(not s.is_empty(),id+" real sparring admitted")
	if s.is_empty(): return
	var copy:Model=null; var receipt:Dictionary={}; var attempted:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.motors[a.uid].phase=="dash":
			attempted=true; copy=clone(w)
			check(copy!=null,id+" in-flight restore")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==id and e.data.damage>0)
		if not found.is_empty(): receipt=found[0].data; break
	check(not receipt.is_empty(),id+" actual native damage")
	if not receipt.is_empty():
		check(Stamina.valid_cost(receipt,id) and norm(a.moves)==moves,id+" paid original owner and no added learned slot")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,id+" exact replay and final restore")
	var rng:=RandomNumberGenerator.new(); rng.seed=158
	var generated:=0
	var parallel_generated:=0
	for i in range(40):
		var next:=P.GrammarResearch.expression_variant(rng,w,a,P,recipe)
		if not P.same_recipe(next,recipe) and P.knows(w,a,next):
			generated+=1
			if P.VM.Flow.operations(next.vm).filter(func(x):return x.op=="parallel").size()>1: parallel_generated+=1
	check(generated>0,id+" grammar can invent numerical motion programs")
	check(parallel_generated>0,id+" grammar can invent additional concurrent lanes")
