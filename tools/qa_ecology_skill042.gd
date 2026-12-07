extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func recipe()->Dictionary:
	return {"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":60,"BUG":40}}
func run()->void:
	var w:=fixture(); var actors:=pair(w,1.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	var program:=recipe()
	check(P.compile(program)==program,"canonical mixed contact recipe")
	var graph:=P.graph_for(program)
	check(P.compile(graph)==program,"typed graph compiles into the same executable plan")
	var bad_graph:=graph.duplicate(true); bad_graph.nodes.insert(1,{"op":"repeat","count":999999})
	check(P.compile(bad_graph).is_empty(),"unbounded or unsupported instruction rejected")
	bad_graph=graph.duplicate(true); bad_graph.nodes[-1].kind="instant_kill"
	check(P.compile(bad_graph).is_empty(),"unimplemented effect cannot compile")
	var bad:=recipe(); bad.mix.BUG=45
	check(P.compile(bad).is_empty(),"energy budget cannot exceed 100")
	bad=recipe(); bad.carrier="net"
	check(P.compile(bad).is_empty(),"unimplemented carrier rejected")
	bad=recipe(); bad.mix={"NORMAL":60,"FIRE":40}
	check(not P.configure(w,a,bad),"unlearned fire energy cannot be invented")
	var unit=w.individual.unit(a); unit.learn_move("STRINGSHOT",0); a.merge(unit.state,true)
	check(P.candidates(w,a).any(func(p):return P.same_recipe(p,program)),"candidate generator discovers learned native energy")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false
	scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid
	check(scene.request_research(scene.player_cell) and P.same_recipe(a.skill_research.recipe,program),"actual observation UI suggests graph-based training")
	check(not scene.request_research(scene.player_cell) and a.skill_research.trials==0,"repeated UI input grants no mastery")
	check(not P.equip(w,a,true),"unpracticed variant cannot be equipped")
	var unit_b=w.individual.unit(b); unit_b.learn_move("STRINGSHOT",0); b.merge(unit_b.state,true)
	check(P.configure(w,b,program),"second actor researches through same native permission")
	check(is_equal_approx(P.weighted_multiplier(w,a,b,program),0.6*w.Combat.effectiveness(w,a,b,"NORMAL")+0.4*1.5*w.Combat.effectiveness(w,a,b,"BUG")),"weighted type contribution, no double full damage")
	a.iv.SPEED=31; b.iv.SPEED=0
	var s:=start(w,a,b)
	check(not s.is_empty(),"real accepted spar enters existing fixed step executor")
	if s.is_empty(): quit(1); return
	var uid:String=a.uid; var victim:String=b.uid
	var loaded:Model=null
	var paid:=false; var saw_glow:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		for id in scene.actors:
			if scene.actors[id].get_node("SkillGlow").visible: saw_glow=true
		if not paid:
			for e in releases(w):
				if e.uid==uid and e.data.has("program"):
					paid=true
					if DisplayServer.get_name()!="headless":
						await process_frame; await RenderingServer.frame_post_draw
						check(root.get_texture().get_image().save_png("res://.motion-unification/skill042-paid-glow.png")==OK,"actual GPU paid frame")
					check(e.data.program==program and Stamina.valid_cost(e.data,"TACKLE"),"actual release freezes recipe and debits existing SP once")
					loaded=clone(w)
					check(loaded!=null and norm(loaded.snapshot())==norm(w.snapshot()),"inflight mixed attack save exact")
					if loaded!=null:
						var forged:=w.snapshot(); forged.duels[s.id].rt.motors[uid].attack.program.mix.BUG=90
						var prior:=norm(loaded.snapshot())
						check(not loaded.restore(forged) and norm(loaded.snapshot())==prior,"forged in-flight recipe rejected transactionally")
					break
		elif loaded!=null:
			loaded.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.has("program") and e.data.damage>0): break
	check(paid,"research actually released")
	check(saw_glow,"paid actual dash rendered with reusable type-colored original effect")
	var outcomes:=results(w).filter(func(e):return e.data.has("program") and e.data.damage>0)
	check(not outcomes.is_empty(),"real contact executor settles recipe")
	if not outcomes.is_empty():
		var d:Dictionary=outcomes[0].data
		check(d.program==program and d.damage>0 and d.rt.reason=="contact" and d.hp_before-d.hp_after==d.damage,"single authoritative damage and mixed program receipt")
		var winner:Dictionary=w.animals[outcomes[0].uid]
		var settled:=results(w).filter(func(e):return e.uid==winner.uid and e.data.has("program"))
		check(winner.skill_research.trials==settled.size() and winner.skill_research.hits==1 and winner.skill_research.last_serial==d.serial,"mastery counts actual paid contact only")
		check(not P.equip(w,a,true),"one hit insufficient for mastery")
		if loaded!=null: check(norm(loaded.snapshot())==norm(w.snapshot()),"deterministic replay from paid mixed release")
		var saved:=clone(w)
		check(saved!=null,"post contact research save valid")
		if saved!=null:
			var forged:=w.snapshot(); forged.animals[winner.uid].skill_research.hits=3; forged.animals[winner.uid].skill_research.trials=3; forged.animals[winner.uid].skill_research.equipped=true
			check(not saved.restore(forged),"forged mastery refused")
	scene.free()
	print("SKILL042_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)