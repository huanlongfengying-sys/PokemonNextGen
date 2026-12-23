extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	var legacy:bool="--base-generator" in OS.get_cmdline_user_args()
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	for v in [a,b]:
		v.moves=[]; v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.nature="JOLLY"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var rng:=RandomNumberGenerator.new(); rng.seed=242
	var linked:=0; var body_linked:=0; var ranged_linked:=0
	var compounds:=0; var dependencies:=0; var modes:Dictionary={}; var reflections:=0
	for i in range(240):
		var candidate:=P.GrammarResearch.build_any(rng,w,a,P,16,[])
		if candidate.is_empty(): continue
		if candidate.carrier=="compound":
			compounds+=1
			for lane in candidate.split:
				if lane.has("delivery"): modes[lane.delivery.mode]=int(modes.get(lane.delivery.mode,0))+1
				if P.VM.Flow.operations(lane.get("vm",[])).any(func(x):return x.op=="reflect"): reflections+=1
			if candidate.split.any(func(x):return x.has("after")): dependencies+=1
			if not P.valid_program(candidate) or not P.knows(w,a,candidate): check(false,"invalid generated compound")
		var ops:=P.VM.Flow.operations(candidate.get("vm",[]))
		if ops.any(func(x):return x.op=="remember" and x.slot=="r6"):
			linked+=1
			if ops.any(func(x):return x.op=="actuate"): body_linked+=1
			if ops.any(func(x):return x.op=="aim"): ranged_linked+=1
			if not P.valid_program(candidate) or not P.knows(w,a,candidate): check(false,"invalid generated link")
	check(linked>0 and body_linked>0 and ranged_linked>0,"autonomous grammar generates both linked anatomical and ranged programs")
	print("LINKED ",linked," body=",body_linked," ranged=",ranged_linked)
	check(compounds>0 and dependencies>0,"autonomous grammar generates independent and event-dependent actuators")
	print("COMPOUND_GENERATED ",compounds," dependencies=",dependencies," modes=",modes," reflections=",reflections)
	if not legacy:check(["pulse","attach","pierce","sequence"].all(func(x):return modes.has(x)) and reflections>0,"all new compound delivery modes and reflection generated")
	var raw:Dictionary={"carrier":"part_contact","part":"mouth","mix":{"ELECTRIC":100},"vm":[{"op":"contact_off"},{"op":"remember","slot":"r0","value":{"op":"min","left":{"metric":"self_hp"},"right":{"metric":"material_conductivity"}}},{"op":"wait","ticks":2},{"op":"if","when":{"op":"gte","metric":"r0","value":50},"then":[{"op":"actuate","part":"tail"},{"op":"motion","param":"extension","value":{"metric":"r0"}},{"op":"contact_on"}],"else":[{"op":"anchor"}]}],"payload":[{"kind":"damage","share":75,"when":{"op":"eq","metric":"body_part","value":5}},{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":25,"when":{"op":"gte","metric":"r0","value":50}}]}
	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p) and P.same_recipe(P.invention_graph(raw),p),"one paid program can switch anatomical actuator")
	if p.is_empty(): quit(1); return
	var tr:Dictionary={"targets":[[32,0],[32,0],[32,0]],"bounces":[],"sensors":[{"self_hp":100.0},{"self_hp":100.0},{"self_hp":100.0}]}
	var before:=P.BodySkill.program_state(a,p,Vector2.ZERO,Vector2.RIGHT,2,tr)
	var after:=P.BodySkill.program_state(a,p,Vector2.ZERO,Vector2.RIGHT,3,tr)
	check(before.part=="mouth" and not before.contact_enabled and after.part=="tail" and after.contact_enabled,"observation selects actual second body part and contact window")
	check(after.sweep_from.distance_to(P.BodySkill.point(a,Cap.part_id("tail"),Vector2.ZERO,Vector2.RIGHT,0))<0.001 and after.sweep_from.distance_to(before.point)>0.001,"switch starts from new limb rest, no cross-limb phantom sweep")
	var wrong:=raw.duplicate(true); wrong.vm[3].then[0].part="wing"
	check(not P.knows(w,a,P.compile(wrong)),"undeclared wing refused in nested program")
	wrong=raw.duplicate(true); wrong.erase("part"); wrong.carrier="line"
	check(P.compile(wrong).is_empty(),"remote carrier cannot use anatomical actuator")
	check(P.configure(w,a,raw) and P.configure(w,b,{"carrier":"line","mix":{"ELECTRIC":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"real no-slot multi-actuator recipes")
	var s:=start(w,a,b); check(not s.is_empty(),"real spar accepted")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var receipt:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.motors[a.uid].phase=="dash":
			attempted=true; copy=clone(w)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==p.base and e.data.rt.reason=="contact")
		if not found.is_empty(): receipt=found[0].data; break
	check(not receipt.is_empty() and receipt.damage>0 and receipt.rt.body.part=="tail" and receipt.rt.has("payload_bind"),"real tail contact drives damage and charge binding from mouth-root invention")
	if not receipt.is_empty():
		check(Stamina.valid_cost(receipt,p.base) and copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"one native SP charge, exact multi-part replay")
		if not legacy:
			var performance:Dictionary=P.records(a).get(P.recipe_key(p),{}).get("performance",{})
			check(not performance.is_empty() and performance.serial==receipt.serial and performance.damage==receipt.damage and performance.cost==receipt.stamina_cost,"actual paid damage retained as research observation")
			if not performance.is_empty():
				var forged:=w.snapshot()
				forged.animals[a.uid].skill_research.performance.damage+=1
				check(not new_model().restore(forged),"forged retained performance rejected")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.uid==a.uid and e.kind=="battle_action" and e.data.get("move")==p.base and e.data.rt.reason=="contact":
				e.data.rt.body.part="mouth"; break
		check(not new_model().restore(bad),"forged original body part receipt rejected")
	print("SCOPE2_GENERATOR_QA " if legacy else "SCOPE234_GENERATOR_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
