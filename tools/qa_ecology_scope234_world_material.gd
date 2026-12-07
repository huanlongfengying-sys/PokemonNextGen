extends "res://tools/qa_ecology_scope2_world_drift.gd"
func clone(w:Model)->Model:
	var c:=Model.new(); c.environment_enabled=true; c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run()->void:
	var w:=Model.new(); w.environment_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true
	# Rebuild the original environment with native resource ownership.
	w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.minute=420
	for r in w.resources.values(): r.occupants.clear()
	var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); u.learn_move("ICEBEAM",0); p.merge(u.state,true)
	var raw:=recipe(); raw.mix={"ICE":100}; raw.materialize=true
	raw.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":100}]
	raw.delivery.interval=80; raw.delivery.count=4
	print("MATERIAL_RAW ",raw," compiled ",P.compile(raw)," known ",a.moves); check(P.configure(w,a,raw),"paid materialized drifting source admitted")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"opposing hold")
	var s:=start(w,a,b); check(not s.is_empty(),"actual practice")
	if s.is_empty(): quit(1); return
	var id:=await_field(w,a,s); check(id!="","native world ownership promotion")
	if id=="": quit(1); return
	Combat.finish(w,s.id,"interrupted")
	var desc:Dictionary=w.world_fields[id].field; check(clone(w)!=null,"before fixture water placement restores")
	var pos:=w.pos(a.cell)+Vector2i(3,0)
	var old_id:=w.resource_at(pos)
	if old_id!="": w.resources.erase(old_id)
	w.soil.erase(w.key(pos)); w.water_cells[w.key(pos)]=w.xy(pos)
	var pond:Dictionary=w.resources["water:pond"]
	pond.environment.area=w.water_cells.size(); pond.capacity=w.Entities.capacity(pond)
	w._rebuild_geometry()
	var stock:int=pond.stock
	var copy:=clone(w); check(copy!=null,"world field before water collision restores")
	if copy==null: quit(1); return
	for i in range(120):
		if not w.world_fields.has(id): break
		w.advance_realtime(Motor.DT); copy.advance_realtime(Motor.DT)
	var events:=w.events.filter(func(e):return e.kind=="world_field_ended" and e.data.id==id and e.data.get("reason")=="material")
	check(events.size()==1 and not w.world_fields.has(id),"actual detached world carrier reacts and terminates")
	if not events.is_empty():
		var d:Dictionary=events[0].data.material
		check(d.kind=="freeze_water" and d.cell==w.xy(pos) and w.Entities.frozen_at(w,pos),"native water frozen by independent paid carrier")
		check(d.share==75 and d.energy==floori(float(desc.paid.stamina_cost)*0.75),"only remaining allocation enters world reaction")
		check(pond.stock==stock and releases(w).filter(func(e):return e.uid==a.uid).size()==1,"water stock unchanged and original release paid once")
		var bad:=w.snapshot()
		for e in bad.events:
			if e.kind=="world_field_ended" and e.data.has("material"): e.data.material.energy+=1; break
		check(not Model.new().restore(bad),"forged world reaction energy refused")
	check(norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"world reaction deterministic save replay")
	print("SCOPE234_WORLD_MATERIAL ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
