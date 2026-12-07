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
	var raw:Dictionary={"carrier":"compound","mix":{"ELECTRIC":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":35,"vm":[{"op":"remember","slot":"r0","value":{"metric":"self_hp"}}]},{"carrier":"line","angle":0,"share":35,"vm":[{"op":"track","rate":10}],"delivery":{"mode":"attach","interval":5,"count":2},"payload":[{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":100}]},{"carrier":"line","angle":0,"share":30,"vm":[{"op":"wait","ticks":6},{"op":"anchor"}],"delivery":{"mode":"pulse","start":7,"interval":48,"count":4,"detach":true},"payload":[{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":100}]}]}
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
	var copy:Model=null; var attempted:=false; var receipt:Dictionary={}; var detached:=false; var original:=0; var late:=false; var free:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		if not attempted and s.rt.get("fields",{}).values().any(func(f):return f.owner==a.uid):
			attempted=true; copy=clone(w); detached=true; original=int(s.rt.get("fields",{}).values().filter(func(f):return f.owner==a.uid)[0].attack.id)
		if detached:
			free=free or releases(w).any(func(e):return e.uid==a.uid and int(e.data.attack)!=original)
			late=late or results(w).any(func(e):return e.uid==a.uid and int(e.data.rt.attack)==original and e.data.rt.get("detached",false) and e.data.rt.get("carrier",{}).get("age",0)>60)
		var found:=results(w).filter(func(e):return e.uid==a.uid and int(e.data.rt.attack)==original and e.data.rt.has("branch_rows"))
		if not found.is_empty(): receipt=found[0].data; break
	print("RESULTS ",results(w))
	check(detached and late and free and not receipt.is_empty(),"independent late pulse and new paid release")
	if not receipt.is_empty():
		check(Stamina.valid_cost(receipt,p.base) and releases(w).filter(func(e):return e.uid==a.uid and int(e.data.attack)==original).size()==1,"exactly one SP debit")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact active and completed save replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.uid==a.uid and e.kind=="battle_action" and e.data.rt.get("branch_partial",false):
				e.data.rt.carrier.share=95; break
		check(not new_model().restore(bad),"forged lane share refused")
	print("SCOPE234_COMPOUND_DETACH ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)


