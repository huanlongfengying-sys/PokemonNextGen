extends "res://tools/qa_ecology_skill_capability112.gd"
func run()->void:
	var mode:="base"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="):mode=arg.trim_prefix("--case=")
	if mode not in ["base","delivery","return","transition","reverse"]:quit(2);return
	var transition:bool=mode in ["transition","reverse"]
	var w:=new_model(); w.setup(20261203); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
	for r in w.resources.values(): r.occupants.clear()
	w.minute=420
	var pos:=point(w)
	var a:Dictionary=w.animals[w.spawn("PIKACHU",pos,"FEMALE",false,[],true)]
	var b:Dictionary=w.animals[w.spawn("PIKACHU",pos+Vector2i.RIGHT,"FEMALE",false,[],true)]
	for v in [a,b]:
		v.moves=[]; v.size_value=0.5; v.energy=98.0; v.hunger=5.0; v.thirst=5.0; v.activity="rest"; v.stress=0.0; v.sleep_pressure=0.0; v.entertainment=25.0; v.social=25.0; v.nature="JOLLY"
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute}; b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var raw:Dictionary={"carrier":"compound","mix":{"ELECTRIC":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":35,"vm":[{"op":"remember","slot":"r0","value":{"metric":"self_hp"}}]},{"carrier":"part_contact","part":"tail","angle":0,"share":35,"vm":[{"op":"remember","slot":"r0","value":{"metric":"material_conductivity"}},{"op":"motion","param":"extension","value":{"metric":"r0"}}]},{"carrier":"line","angle":0,"share":30,"vm":[{"op":"remember","slot":"r0","value":{"metric":"self_hp"}}],"payload":[{"kind":"damage","share":100,"when":{"op":"gte","metric":"r0","value":50}}]}]}
	if mode in ["delivery","return"]:
		raw.split[1]={"carrier":"line","angle":0,"share":35,"vm":[{"op":"track","rate":10}],"delivery":{"mode":"attach","interval":5,"count":2},"payload":[{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":100}]}
		raw.split[2]={"carrier":"line","angle":0,"share":30,"vm":[{"op":"wait","ticks":7},{"op":"anchor"}],"delivery":{"mode":"pulse","start":7,"interval":4,"count":2},"payload":[{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":100}]}
		if mode=="return":raw.split[1].delivery={"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":5},{"op":"relaunch","turn":180,"return":true,"vm":[{"op":"inherit"},{"op":"wait","ticks":5},{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"track","rate":10}]}]}
	elif transition:
		raw.split[1].after={"lane":0,"delay":1,"inherit":true,"origin":"caster"}
		raw.split[1].vm=[{"op":"motion","param":"extension","value":{"metric":"r0"}}]
		raw.split[2].after={"lane":1,"delay":1,"inherit":true,"origin":"contact"}
		raw.split[2].vm=[{"op":"motion","param":"velocity","value":{"metric":"r0"}}]
		if mode=="reverse":raw.split[0].carrier="line";raw.split[0].erase("part")
	var p:=P.compile(raw)
	check(not p.is_empty() and P.knows(w,a,p),"independent three-lane recipe")
	if p.is_empty(): quit(1); return
	check(P.same_recipe(P.invention_graph(raw),p),"compound graph roundtrip")
	var bad:=raw.duplicate(true); bad.split[0].share=40
	check(P.compile(bad).is_empty(),"reject overallocated energy")
	bad=raw.duplicate(true); bad.split[1 if mode=="reverse" else 0].part="wing"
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
	if mode=="reverse":
		var contacts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false)); check(contacts.size()==3 and contacts[0].data.rt.carrier.shape=="line" and contacts[1].data.rt.carrier.native.part=="tail" and contacts[2].data.rt.carrier.shape=="line" and contacts[1].data.rt.carrier.activation.registers.r0==100.0,"ranged contact triggers real tail action then ranged continuation")
	else:print("RESULTS ",results(w))
	var expected:int=5 if mode=="delivery" else 6 if mode=="return" else 3
	check(not receipt.is_empty() and receipt.rt.branch_rows.size()==expected,"actual native lane contacts %d"%expected)
	if not receipt.is_empty():
		check(Stamina.valid_cost(receipt,p.base) and releases(w).filter(func(e):return e.uid==a.uid).size()==1,"exactly one SP debit")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact active and completed save replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.uid==a.uid and e.kind=="battle_action" and e.data.rt.get("branch_partial",false):
				if transition:
					if e.data.rt.carrier.has("activation"):e.data.rt.carrier.activation.registers.r0=1;break
				else:e.data.rt.carrier.share=95;break
		check(not new_model().restore(bad),"forged inherited lane register refused" if transition else "forged lane share refused")
	print("SCOPE2_COMPOUND ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
