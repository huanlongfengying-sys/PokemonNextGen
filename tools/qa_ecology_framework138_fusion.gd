extends "res://tools/qa_ecology_framework134_world.gd"
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); v.merge(u.state,true)
	var p:=recipe(); p.delivery.count=2; p.delivery.interval=7200
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}
	check(P.configure(w,a,p) and P.configure(w,b,hold),"learned persistent source recipe")
	var s:=start(w,a,b); check(not s.is_empty(),"first real session")
	if s.is_empty(): quit(1); return
	var id1:=await_field(w,a,s); check(id1!="","first actual paid entity")
	if id1=="": quit(1); return
	var first:Dictionary=w.world_fields[id1].field
	var runner:Variant=w.field_runners.get(id1)
	check(runner!=null and runner.ticks>0,"original cast has one upstream runner")
	Combat.finish(w,s.id,"interrupted")
	# Isolated readiness/clock fixture, identical to established training
	# QA: the old paid source remains authoritative, never spawned manually.
	train(w,a,b)
	s=start(w,a,b); check(not s.is_empty(),"second genuine battle after cooldown")
	if s.is_empty(): quit(1); return
	var id2:=""
	for i in range(800):
		w.advance_realtime(Motor.DT)
		for id in w.world_fields:
			if id!=id1 and w.world_fields[id].field.owner==a.uid: id2=id; break
		if id2!="": break
		if not w.duels.has(s.id): break
	check(id2!="" and w.world_fields.has(id1),"second independently paid release overlaps lifetime")
	if id2=="" or not w.world_fields.has(id1): quit(1); return
	var second:Dictionary=w.world_fields[id2].field
	print("FUSION_POINTS ",first.center," ",second.center," ",F.entity_groups(w))
	check(F.entity_groups(w)==[[id1,id2]],"actual converged descriptors form one dynamic entity")
	check(w.field_runners.has(id1) and is_same(w.field_runners[id1],runner) and not w.field_runners.has(id2),"one persistent upstream entity instance owns both source components")
	check(F.entity_budget(w,[id1,id2])==int(first.paid.stamina_cost)/2+int(second.paid.stamina_cost)/2,"sum of actual remaining paid SP")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.UP; root.add_child(scene)
	await process_frame
	scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
	check(scene.field_views.has("world:"+id1) and not scene.field_views.has("world:"+id2),"one real sprite for converged entity")
	var copy:=clone(w); check(copy!=null,"two paid source components restore")
	if copy==null: scene.free(); quit(1); return
	check(F.entity_groups(copy)==[[id1,id2]],"entity graph reconstructs from paid ledger")
	Combat.finish(w,s.id,"interrupted"); Combat.finish(copy,s.id,"interrupted")
	# Jump the test clock close to the genuine due frame, with no
	# fake contacts or changed source schedules.
	var due:=F.due_frame(first,1)
	for model in [w,copy]:
		model.minute=floori(float(due)/48.0)*5; model.rt_subtick=int(due)%48
		model.advance_realtime(Motor.DT)
		model.advance_realtime(Motor.DT)
	check(not w.world_fields.has(id1) and w.world_fields.has(id2),"one source expires, surviving source remains")
	check(w.field_runners.has(id2) and is_same(w.field_runners[id2],runner),"same upstream instance transfers to surviving source")
	check(F.entity_budget(w,[id2])==int(second.paid.stamina_cost)/2,"no duplicate or resurrected source budget")
	check(norm(w.snapshot())==norm(copy.snapshot()) and clone(w)!=null,"deterministic graph collapse and restore")
	check(releases(w).filter(func(e):return F.id_for(e.data) in [id1,id2]).size()==2,"exactly two original SP payments")
	check(not w.events.any(func(e):return e.kind=="hit" and e.data.get("world_field",{}).get("id") in [id1,id2]),"fusion cannot confer hostile permission")
	scene.free()
	print("FRAMEWORK138_FUSION_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
