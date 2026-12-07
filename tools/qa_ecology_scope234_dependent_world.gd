extends "res://tools/qa_ecology_skill_capability112.gd"
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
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
	var raw:Dictionary={"carrier":"compound","mix":{"ELECTRIC":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":30,"vm":[{"op":"remember","slot":"r0","value":{"metric":"self_hp"}}]},{"carrier":"line","angle":0,"share":10,"vm":[{"op":"track","rate":10}],"delivery":{"mode":"attach","interval":5,"count":2},"payload":[{"kind":"bind","technique":"CAPABILITY_BIND_CHARGE","share":100}]},{"carrier":"line","angle":0,"share":60,"after":{"lane":0,"delay":1,"inherit":true,"origin":"contact"},"vm":[{"op":"anchor"}],"delivery":{"mode":"pulse","start":2,"interval":5,"count":2,"detach":true,"world":true},"payload":[{"kind":"damage","share":100,"when":{"op":"gte","metric":"r0","value":50}}]}]}
	var p:=P.compile(raw); check(not p.is_empty() and P.knows(w,a,p),"body, attached lane, dependent world lane compile together")
	if p.is_empty(): quit(1); return
	check(P.same_recipe(P.invention_graph(raw),p),"mixed delivery graph roundtrip")
	check(P.configure(w,a,raw) and P.configure(w,b,{"carrier":"line","mix":{"ELECTRIC":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"native configurations")
	var s:=start(w,a,b); check(not s.is_empty(),"ordinary native spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var promoted:Dictionary={}; var finished:=false
	for i in range(400):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if promoted.is_empty():
			var ev:=w.events.filter(func(e):return e.kind=="world_field_promoted" and e.uid==a.uid and e.data.has("lane"))
			if not ev.is_empty():
				promoted=ev[0].data
				check(promoted.lane==2 and promoted.activation.registers.r0>50 and F.allocation(promoted)==60,"world lane inherits measured body memory and original share")
				check(promoted.prior.rt.carrier.branch==0 and promoted.prior.damage>0,"prerequisite is an actual native body hit")
				copy=clone(w); check(copy!=null,"active dependent field restores")
		if not promoted.is_empty() and not w.world_fields.has(promoted.id):
			finished=true
			var active:Dictionary=w.duels.get(s.id,{}).get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{})
			if int(active.get("id",-1))!=int(promoted.parent.attack): break
	check(finished,"independent lane executes remaining pulse clock")
	var pulses:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.uid==a.uid and e.data.id==promoted.get("id"))
	print("PULSE_TRACE ",pulses.map(func(e):return {"slot":e.data.slot,"target":e.data.target,"potential":e.data.potential,"damage":e.data.damage,"effects":e.data.get("effects",{})}))
	check(pulses.size()==1 and pulses.all(func(e):return e.data.share==30),"remaining 30 percent allocation")
	check(pulses.any(func(e):return e.data.damage>0),"positive native HP damage after world ownership")
	var native_contacts:=results(w).filter(func(e):return e.uid==a.uid and e.data.get("rt",{}).get("branch_partial",false) and e.data.get("rt",{}).get("attack",-1)==promoted.parent.attack)
	print("NATIVE_LANE_TRACE ",native_contacts.map(func(e):return {"branch":e.data.rt.carrier.get("branch",-1),"slot":e.data.rt.carrier.get("life_slot",-1),"effect":e.data.effect,"damage":e.data.damage}))
	check(native_contacts.any(func(e):return e.data.rt.carrier.get("branch",-1)==1 and e.data.rt.carrier.get("life_slot",-1)==0 and e.data.effect=="speed"),"attachment branch commits real native bind in mixed cast")
	check(native_contacts.any(func(e):return e.data.rt.carrier.get("branch",-1)==1 and e.data.rt.carrier.get("life_slot",-1)==1),"attached follow-up executes alongside world-owned lane")
	check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==promoted.get("parent",{}).get("attack")).size()==1,"one original debit")
	check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact completed replay")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="world_field_promoted" and e.uid==a.uid: e.data.activation.registers.r0=1; break
	check(finished and not new_model().restore(bad),"forged activation memory refused")
	print("SCOPE234_DEPENDENT_WORLD ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
