extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const F=preload("res://runtime/ecology/ecology_skill_world_fields.gd")
func prep(seed:int)->Array:
	var w:=fixture(); w.rng.seed=seed
	var actors:=pair(w,0.0,0.0)
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("POISONPOWDER"); u.learn_move("RECOVER",0); a.merge(u.state,true)
	u=w.individual.unit(b); u.learn_move("SHADOWBALL"); b.merge(u.state,true)
	
	P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]})
	return [w,a,b]
func recipe(rows:Array,count:int=2,interval:int=8,mix:Dictionary={"NORMAL":50,"POISON":50})->Dictionary:
	return {"base":"SHADOWBALL","carrier":"ball","mix":mix,"vm":[{"op":"wait","ticks":6},{"op":"anchor"}],"payload":rows,"delivery":{"mode":"pulse","start":7,"interval":interval,"count":count,"detach":true,"world":true},"multi":true}
func collect(w:Model,a:Dictionary,b:Dictionary,p:Dictionary)->Dictionary:
	if not P.configure(w,a,p): return {}
	var s:=start(w,a,b)
	if s.is_empty(): return {}
	# Isolated injured starting state after genuine spar admission.
	if p.payload.any(func(x):return x.kind=="heal"): a.hp=floori(RT.Vitals.maximum(a)*0.65); a.hp_residual=0.0
	var id:=""
	var copy:Model=null
	for i in range(300):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if id=="":
			for k in w.world_fields:
				if w.world_fields[k].field.owner==a.uid:
					id=k; copy=clone(w); break
		if id!="" and not w.world_fields.has(id): break
	if id=="": return {}
	var pulses:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.id==id)
	var restored:=clone(w)
	return {"id":id,"pulses":pulses,"replay":copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"restore":restored!=null}
func run()->void:
	var inputs:=prep(20261205)
	var w:Model=inputs[0]; var a:Dictionary=inputs[1]; var b:Dictionary=inputs[2]
	var p:=recipe([{"kind":"damage","share":50},{"kind":"status","share":20,"technique":"POISONPOWDER","when":{"op":"gte","metric":"age","value":8}},{"kind":"heal","share":30,"technique":"RECOVER","when":{"op":"gte","metric":"age","value":8}}])
	check(not P.compile(p).is_empty() and P.knows(w,a,P.compile(p)),"canonical learned multi-effect world recipe")
	var v:=collect(w,a,b,p)
	check(not v.is_empty(),"real release and world component")
	if not v.is_empty():
		print("WORLD_COMPONENTS ",v.pulses)
		var actual:Array=v.pulses.filter(func(e):return e.data.has("effects"))
		check(actual.size()==1 and actual[0].data.effects.payload_budget.rows.size()==3 and actual[0].data.effects.has("payload_heal") and actual[0].data.effects.has("payload_status"),"actual later pulse uses all three shared conditional components")
		check(v.replay and v.restore,"actual combined effects exact restore")
		if not actual.is_empty():
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="world_field_pulse" and e.data.id==v.id and e.data.has("effects") and e.data.effects.has("payload_status"):
					e.data.effects.payload_status.chance+=1; break
			check(not Model.new().restore(bad),"forged component probability rejected")
	var applied:=false
	for seed in range(20261205,20261215):
		inputs=prep(seed); w=inputs[0]; a=inputs[1]; b=inputs[2]
		p=recipe([{"kind":"status","share":100,"technique":"POISONPOWDER","when":{"op":"gte","metric":"age","value":8}}],2,8,{"POISON":100})
		v=collect(w,a,b,p)
		if not v.is_empty() and v.pulses.any(func(e):return e.data.get("effects",{}).get("payload_status",{}).get("applied",false)):
			applied=b.status=="POISON" and v.replay and v.restore
			if applied: break
	check(applied,"actual later native poison and exact reload")
	inputs=prep(20261205); w=inputs[0]; a=inputs[1]; b=inputs[2]
	p=recipe([{"kind":"damage","share":100}],6,8,{"NORMAL":100})
	check(not P.compile(p).is_empty(),"six pulse source permitted by energy budget")
	var too_many:=p.duplicate(true); too_many.delivery.count=101
	check(P.compile(too_many).is_empty(),"reject zero-share pulse partition")
	v=collect(w,a,b,p)
	check(not v.is_empty() and v.pulses.size()==5,"actual five remaining slots executed without four-slot limit")
	if not v.is_empty():
		var total:=F.share({"paid":{"program":p}},0)
		for e in v.pulses: total+=int(e.data.share)
		check(total==100 and v.replay and v.restore,"all six slots conserve share and reload")
	print("FRAMEWORK140_WORLD_COMPONENTS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
