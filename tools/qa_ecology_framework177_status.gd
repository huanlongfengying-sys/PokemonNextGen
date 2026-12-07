extends "res://tools/qa_ecology_framework140_world_components.gd"
func run()->void:
	var inputs:=prep(20261205); var w:Model=inputs[0]; var a:Dictionary=inputs[1]; var b:Dictionary=inputs[2]
	var u=w.individual.unit(a); u.learn_move("STUNSPORE",0); a.merge(u.state,true)
	var p:=recipe([{"kind":"status","technique":"POISONPOWDER","share":40},{"kind":"status","technique":"POISONPOWDER","share":10,"when":{"op":"gte","metric":"material_toxicity","value":20}},{"kind":"status","technique":"STUNSPORE","share":50}],2,8,{"GRASS":50,"POISON":50})
	check(not P.compile(p).is_empty() and P.knows(w,a,P.compile(p)),"two different learned status techniques plus conditional duplicate")
	var v:=collect(w,a,b,p)
	check(not v.is_empty(),"actual paid status-only world field")
	if v.is_empty(): quit(1); return
	var first:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_status_attempts"))
	var later:Array=v.pulses.filter(func(e):return e.data.has("effects") and e.data.effects.has("payload_status_attempts"))
	check(first.size()==1 and later.size()==1,"both native contacts dispatch both status techniques")
	if first.size()!=1 or later.size()!=1: quit(1); return
	var x:Dictionary=first[0].data.rt; var y:Dictionary=later[0].data.effects
	for q in [x,y]:
		var rows:Array=q.payload_status_attempts
		print("STATUS ",rows)
		check(rows.size()==2 and rows[0].technique=="POISONPOWDER" and rows[1].technique=="STUNSPORE" and rows[0].chance==12 and rows[1].chance==12,"separate rolls use conserved matching shares")
		check(rows[1].before==(rows[0].status if rows[0].applied else rows[0].before) and rows.filter(func(e):return e.applied).size()<=1,"native single status owner cannot be duplicated")
	check(v.replay and v.restore,"multiple status exact world replay")
	var bad:=w.snapshot()
	for e in bad.events:
		if e.kind=="world_field_pulse" and e.data.id==v.id and e.data.has("effects"):
			e.data.effects.payload_status_attempts[1].chance+=1; break
	check(not Model.new().restore(bad),"forged second status attempt rejected")
	var applied:=false
	for seed in range(20261206,20261226):
		inputs=prep(seed); w=inputs[0]; a=inputs[1]; b=inputs[2]
		u=w.individual.unit(a); u.learn_move("STUNSPORE",0); a.merge(u.state,true)
		v=collect(w,a,b,p)
		if v.is_empty(): continue
		if b.status in ["POISON","PARALYSIS"] and v.replay and v.restore: applied=true; print("ACTUAL STATUS ",b.status," seed=",seed); break
	check(applied,"one actual native status applied by combined attempts and restored")
	print("FRAMEWORK177_STATUS_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
