extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const Carrier=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5)
	var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var recipe={"base":"ELECTROWEB","carrier":"net","mix":{"BUG":100}}
	check(P.compile(P.graph_for(recipe))==recipe,"same net geometry supports bug energy")
	check(not P.configure(w,a,recipe),"unlearned net cannot be invented")
	for actor in actors:
		var unit=w.individual.unit(actor)
		unit.learn_move("ELECTROWEB"); unit.learn_move("STRINGSHOT"); actor.merge(unit.state,true)
		check(P.configure(w,actor,recipe),"learned net and bug energy authorize variant")
	var s:=start(w,a,b)
	check(not s.is_empty(),"real accepted spar")
	if s.is_empty(): quit(1); return
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	var paid:=false; var saved:Model=null; var visible_net:=false
	var took_picture:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		for uid in scene.actors:
			var node:Node2D=scene.actors[uid]; var net:Sprite2D=node.get_node("SkillNet")
			if net.visible and node.has_meta("rt_carrier_offset") and node.get_meta("rt_carrier_offset").length()>4:
				visible_net=true
				if DisplayServer.get_name()!="headless" and not took_picture:
					await process_frame; await RenderingServer.frame_post_draw
					took_picture=root.get_texture().get_image().save_png("res://.motion-unification/skill043-net-flight.png")==OK
		if not paid and releases(w).any(func(e):return e.data.move=="ELECTROWEB"):
			paid=true; saved=clone(w)
			check(saved!=null and norm(saved.snapshot())==norm(w.snapshot()),"paid net midflight restores exactly")
		elif saved!=null: saved.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.move=="ELECTROWEB" and e.data.damage>0): break
	check(paid,"actual paid net release")
	check(visible_net,"actual live net sprite follows independent carrier")
	if DisplayServer.get_name()!="headless": check(took_picture,"actual GPU flight frame")
	var actual:=results(w).filter(func(e):return e.data.move=="ELECTROWEB" and e.data.damage>0)
	check(not actual.is_empty(),"actual net contacts target")
	if not actual.is_empty():
		var d:Dictionary=actual[0].data
		check(d.program.mix.BUG==100 and Stamina.valid_cost(d,"ELECTROWEB") and d.hp_before-d.hp_after==d.damage,"one native HP/SP settlement")
		check(Carrier.valid_contact(w.animals[d.target],d.rt.carrier,Motor.unpack(d.rt.target)),"actual finite swept carrier")
		check(w.animals[actual[0].uid].skill_research.hits==1,"real net mastery")
		check(s.rt.motors[d.target].get("net_until",0)>s.rt.ticks and RT.slow(s,s.rt.motors[d.target])<1,"actual bounded movement slow")
		check(saved!=null and norm(saved.snapshot())==norm(w.snapshot()),"deterministic net replay")
		check(clone(w)!=null,"impact save")
		if saved!=null:
			var forged:=w.snapshot()
			for e in forged.events:
				if e.kind=="battle_action" and e.data.move=="ELECTROWEB" and e.data.damage>0:
					e.data.rt.carrier.to[0]+=100; break
			check(not saved.restore(forged),"forged carrier collision rejected")
	scene.free()
	var blocked:=false
	for r in w.resources.values():
		if r.kind=="tree":
			var center:=Vector2(w.pos(r.cell))*32.0
			blocked=not Carrier.terrain_clear(w,center-Vector2(1,0),center+Vector2(1,0))
			if blocked: break
	check(blocked,"actual tree trunk blocks even short swept step")
	print("NET043_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)