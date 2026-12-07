extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	for part in ["","mouth"]:
		exercise(part)
	print("SCOPE2_REGISTER_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func exercise(part:String)->void:
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	for v in [a,b]:
		v.moves=[]; v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.nature="JOLLY"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var id:String=Cap.ID if part=="" else Cap.part_id(part)
	var raw:Dictionary={"carrier":"line" if part=="" else "part_contact","mix":{"ELECTRIC":100},"vm":[{"op":"remember","slot":"r0","value":{"op":"min","left":{"metric":"self_hp"},"right":{"metric":"material_conductivity"}}},{"op":"motion","param":"velocity","value":{"metric":"r0"}},{"op":"if","when":{"op":"gte","left":{"metric":"r0"},"right":{"const":50}},"then":[{"op":"remember","slot":"r1","value":{"op":"sub","left":{"metric":"r0"},"right":{"const":50}}}],"else":[{"op":"contact_off"}]}],"payload":[{"kind":"damage","share":50,"when":{"op":"gte","left":{"metric":"r1"},"right":{"const":25}}},{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":25,"when":{"op":"gte","metric":"r1","value":25}},{"kind":"damage","share":25,"when":{"op":"not","item":{"op":"eq","metric":"r7","value":0}}}]}
	if part!="":
		raw.part=part
		raw.vm.insert(2,{"op":"motion","param":"extension","value":{"metric":"r0"}})
	var recipe:=P.compile(raw)
	check(not recipe.is_empty() and P.knows(w,a,recipe) and P.same_recipe(P.invention_graph(raw),recipe),id+" register-to-effect public graph")
	if recipe.is_empty(): return
	var code:=P.Delivery.code(recipe,0)
	var trace:Dictionary={"targets":[[32,0]],"bounces":[],"sensors":[{"self_hp":80.0}]}
	var sample:=P.BodySkill.program_state(a,recipe,Vector2.ZERO,Vector2.RIGHT,1,trace) if part!="" else P.VM.sample(code,"line",Vector2.ZERO,Vector2.RIGHT,1,trace)
	check(sample.registers.get("r0")==80.0 and sample.registers.get("r1")==30.0 and absf(sample.speed-0.8)<0.001,id+" shared material/sensor memory drives motion")
	if part!="":
		var full:=recipe.duplicate(true)
		full.vm=full.vm.filter(func(x):return x.get("param")!="extension")
		var fixed:=P.BodySkill.program_state(a,full,Vector2.ZERO,Vector2.RIGHT,1,trace)
		check(sample.extension==0.8 and sample.point.length()<fixed.point.length(),id+" actual shorter measured anatomical sweep")
		var invalid:=raw.duplicate(true); invalid.erase("part"); invalid.carrier="line"
		check(P.compile(invalid).is_empty(),"projectiles cannot borrow anatomical extension")
	check(P.configure(w,a,raw) and P.configure(w,b,{"carrier":"line","mix":{"ELECTRIC":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),id+" two no-slot recipes")
	var s:=start(w,a,b); check(not s.is_empty(),id+" real spar")
	if s.is_empty(): return
	var copy:Model=null; var receipt:Dictionary={}; var attempted:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.motors[a.uid].phase=="dash":
			attempted=true; copy=clone(w); check(copy!=null,id+" paid in-flight restore")
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==id and e.data.rt.reason=="contact")
		if not found.is_empty(): receipt=found[0].data; break
	check(not receipt.is_empty() and receipt.damage>0 and receipt.rt.has("payload_bind"),id+" actual register-gated damage and binding")
	if receipt.is_empty(): return
	var rows:Array=receipt.rt.payload_budget.rows
	check(rows.size()==2 and P.Payload.aggregate_row(rows,"damage").share==50 and P.Payload.aggregate_row(rows,"bind").share==25,id+" unknown register cannot grant effect, allocated 25 expires")
	check(Stamina.valid_cost(receipt,id) and copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,id+" exact native replay")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.uid!=a.uid or e.kind!="battle_action" or e.data.move!=id: continue
		var c:Dictionary=e.data.rt.get("body",e.data.rt.get("carrier",{}))
		if c.has("trace"):
			for row in c.trace.sensors: row.self_hp=1.0
		break
	check(not new_model().restore(bad),id+" changed sensor trace cannot prove old effect")
