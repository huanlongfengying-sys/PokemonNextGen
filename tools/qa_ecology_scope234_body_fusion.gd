extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	for v in [a,b]:
		v.moves=[]; v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.nature="JOLLY"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var raw:Dictionary={"carrier":"compound","mix":{"ELECTRIC":100},"coalesce":true,"couple":true,"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":20,"vm":[{"op":"remember","slot":"r0","value":{"metric":"self_hp"}}]}]}
	for side in [-1,1]:
		raw.split.append({"carrier":"line","share":40,"angle":side*135,"after":{"lane":0,"delay":1,"inherit":true,"origin":"caster"},"materialize":true,"vm":[{"op":"wait","ticks":14},{"op":"turn","degrees":side*90}],"after_fusion":[{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"velocity","percent":100},{"op":"track","rate":10}]})
	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p),"independent three-lane recipe")
	if p.is_empty(): quit(1); return
	check(P.same_recipe(P.invention_graph(raw),p),"compound graph roundtrip")
	var bad:=raw.duplicate(true); bad.split[0].share=40
	check(P.compile(bad).is_empty(),"reject overallocated energy")
	bad=raw.duplicate(true); bad.split[0].part="wing"
	check(not P.knows(w,a,P.compile(bad)),"reject unavailable anatomy")
	check(P.configure(w,a,raw) and P.configure(w,b,{"carrier":"line","mix":{"ELECTRIC":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"configure no-slot pair")
	var s:=start(w,a,b); check(not s.is_empty(),"accepted ordinary spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var attempted:=false; var receipt:Dictionary={}
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.motors[a.uid].phase=="dash":
			attempted=true; copy=clone(w)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.move==p.base and e.data.rt.has("branch_rows"))
		if not found.is_empty(): receipt=found[0].data; break
	print("RESULTS ",results(w))
	var f:=w.events.filter(func(e):return e.kind=="skill_carrier_collision_fused" and e.uid==a.uid)
	print("FUSION ",f)
	check(not f.is_empty(),"native body-triggered carrier fusion")
	check(not receipt.is_empty(),"terminal receipt")
	if not receipt.is_empty():
		check(Stamina.valid_cost(receipt,p.base) and releases(w).filter(func(e):return e.uid==a.uid).size()==1,"exactly one SP debit")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact active and completed save replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.uid==a.uid and e.kind=="battle_action" and e.data.rt.get("branch_partial",false):
				if e.data.rt.carrier.has("activation"): e.data.rt.carrier.activation.registers.r0=1; break
		check(not new_model().restore(bad),"forged inherited lane register refused")
	print("SCOPE2_TRANSITION ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
