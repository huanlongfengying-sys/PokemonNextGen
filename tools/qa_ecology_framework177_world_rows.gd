extends "res://tools/qa_ecology_framework140_world_components.gd"
func run()->void:
	var inputs:=prep(20261205)
	var w:Model=inputs[0]; var a:Dictionary=inputs[1]; var b:Dictionary=inputs[2]
	var single:bool="--single-row" in OS.get_cmdline_user_args()
	var p:=recipe([{"kind":"damage","share":40},{"kind":"damage","share":60,"when":{"op":"all","items":[{"op":"gte","metric":"target_hp","value":96},{"op":"gte","metric":"material_cohesion","value":20}]}}],2,8,{"NORMAL":100})
	if single:
		p.payload.remove_at(0);p.payload[0].share=100
	check(not P.compile(p).is_empty() and P.knows(w,a,P.compile(p)),"field declares both actual recipient HP and material threshold")
	var v:=collect(w,a,b,p)
	check(not v.is_empty(),"actual field release")
	if v.is_empty(): quit(1); return
	var first:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_sensors"))
	var later:Array=v.pulses.filter(func(e):return e.data.has("effects"))
	print("INITIAL ",first.map(func(e):return [e.data.rt.payload_sensors,e.data.damage]))
	print("LATER ",later.map(func(e):return [e.data.effects.payload_sensors,e.data.damage,e.data.effects.payload_budget]))
	check(first.size()==1 and first[0].data.damage>0 and first[0].data.rt.payload_sensors.target_hp>=96,"first paid pulse damages actual target")
	if single:check(later.size()==1 and later[0].data.effects.payload_sensors.target_hp<96 and later[0].data.damage==0 and later[0].data.effects.payload_budget.rows.is_empty(),"later pulse observes HP drop and withholds damage")
	else:check(later.size()==1 and later[0].data.effects.payload_sensors.target_hp<96 and later[0].data.damage==1 and later[0].data.effects.payload_budget.rows.size()==1 and later[0].data.effects.payload_budget.rows[0].share==40,"later pulse observes HP drop and removes only conditional share")
	check(v.replay and v.restore,"persistent world conditional effect exact reload")
	if not later.is_empty():
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="world_field_pulse" and e.data.id==v.id and e.data.has("effects"): e.data.effects.payload_sensors.target_hp=100; break
		check(not Model.new().restore(bad),"forged field observation contradicts recorded effects")
	print("FRAMEWORK173_WORLD_SENSOR_QA " if single else "FRAMEWORK177_WORLD_ROWS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
