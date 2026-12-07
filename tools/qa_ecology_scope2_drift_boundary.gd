extends "res://tools/qa_ecology_scope2_world_drift.gd"
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); p.merge(u.state,true)
	var raw:=recipe(); raw.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":100}]; raw.delivery.interval=200; raw.delivery.count=5
	check(P.configure(w,a,raw),"long-lifetime drifting field admitted")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"opposing ordinary recipe")
	var s:=start(w,a,b); check(not s.is_empty(),"actual long field cast")
	if s.is_empty(): quit(1); return
	var id:=await_field(w,a,s); check(id!="","actual paid promotion")
	if id=="": quit(1); return
	Combat.finish(w,s.id,"interrupted")
	var desc:Dictionary=w.world_fields[id].field; var copy:=clone(w); var gap:=clone(w)
	check(copy!=null and gap!=null,"independent field initial restore")
	if copy==null or gap==null: quit(1); return
	gap.minute+=5
	gap.advance_realtime(Motor.DT)
	check(not gap.world_fields.has(id) and gap.events.any(func(e):return e.kind=="world_field_ended" and e.data.id==id and e.data.get("reason")=="clock_gap"),"unobserved clock gap expires instead of teleporting")
	check(clone(gap)!=null,"clock gap receipt restores")
	var long_motion:=false
	for i in range(900):
		if not w.world_fields.has(id): break
		w.advance_realtime(Motor.DT); copy.advance_realtime(Motor.DT)
		if w.world_fields.has(id) and F.frame(w)-int(desc.start)>60:
			long_motion=F.visible_state(w.world_fields[id]).point.distance_to(F.state(desc.paid,60).point)>0.01
	check(long_motion,"real detached field moves beyond VM horizon")
	check(not w.world_fields.has(id) and w.events.any(func(e):return e.kind=="world_field_ended" and e.data.id==id and e.data.get("reason")=="obstacle"),"actual swept terrain or map boundary terminates field")
	check(norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"boundary termination replay and receipt restore")
	print("SCOPE2_DRIFT_BOUNDARY ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
