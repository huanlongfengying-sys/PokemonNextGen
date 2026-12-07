extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for p in actors:
		var u=w.individual.unit(p); u.learn_move("SHADOWBALL"); u.learn_move("GUST"); p.merge(u.state,true)
	var recipe:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"vm":[{"op":"wait","ticks":6},{"op":"anchor"}],"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}],"split":[{"angle":0,"share":50,"delivery":{"mode":"pulse","start":7,"interval":48,"count":4,"detach":true}},{"angle":5,"share":50,"vm":[{"op":"wait","ticks":2},{"op":"track","rate":10}]}],"multi":true}
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}],"payload":[{"kind":"damage","share":100}],"delivery":{"mode":"pulse","start":7,"interval":50,"count":4,"detach":true},"multi":true}
	check(P.configure(w,a,recipe),"valid mixed detached and ordinary branches")
	check(P.same_recipe(P.compile(P.graph_for(recipe)),recipe),"mixed graph roundtrip")
	check(P.configure(w,b,hold),"opposing actual long field")
	var bad_recipe:=recipe.duplicate(true); bad_recipe.vm.append({"op":"resume"})
	check(P.compile(bad_recipe).is_empty(),"nonstationary detached recipe rejected")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.UP; root.add_child(scene)
	await process_frame
	var s:=start(w,a,b); check(not s.is_empty(),"actual accepted spar")
	if s.is_empty(): quit(1); return
	var copy:Model=null; var field_id:=0; var detached_tick:=0; var terminal:Dictionary={}; var released_again:=false; var free:=false; var attempted:=false; var visual:=false; var saved:=false; var first_pos:=Vector2.INF; var position_stable:=true
	for i in range(900):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		if not w.duels.has(s.id): break
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		var motor:Dictionary=s.rt.motors[a.uid]
		for f in s.rt.get("fields",{}).values():
			if f.owner!=a.uid: continue
			if not attempted:
				attempted=true; field_id=int(f.attack.id); detached_tick=int(s.rt.ticks)
				copy=clone(w); check(copy!=null,"detached field exact live save")
				check(int(f.attack.spent_children)&2==2 and detached_tick-int(f.attack.start)==60,"short branch retired before field detachment")
				if copy!=null:
					var bad:=w.snapshot(); bad.duels[s.id].rt.fields[str(field_id)].attack.origin[0]+=100
					check(not copy.restore(bad),"forged detached origin rejected")
					bad=w.snapshot(); bad.duels[s.id].rt.fields[str(field_id)].attack.spent_children=0
					check(not copy.restore(bad),"forged revival of short branch rejected")
			if int(f.attack.id)==field_id:
				var key:String=s.id+":"+str(field_id)+":0"
				if scene.field_views.has(key):
					var sprite:Sprite2D=scene.field_views[key]
					visual=visual or sprite.visible and sprite.texture!=null
					if first_pos==Vector2.INF: first_pos=sprite.position
					else: position_stable=position_stable and sprite.position.distance_to(first_pos)<0.001
					if DisplayServer.get_name()!="headless" and not saved and int(s.rt.ticks)-int(f.attack.start)>60:
						await process_frame; await RenderingServer.frame_post_draw
						saved=root.get_texture().get_image().save_png("res://.motion-unification/skill124/mixed-live.png")==OK
				free=free or motor.phase in ["ready","windup","recovery"] or (not motor.attack.is_empty() and int(motor.attack.id)!=field_id)
				released_again=released_again or releases(w).any(func(e):return e.uid==a.uid and int(e.data.attack)!=field_id)
		var found:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.attack==field_id and e.data.rt.has("branch_rows"))
		if not found.is_empty(): terminal=found[0].data; break
	check(attempted and free and released_again,"caster physical motor freed and releases another attack while field alive")
	check(visual and position_stable,"detached native sprite stays at fixed world position")
	check(not terminal.is_empty(),"original field terminates once")
	if not terminal.is_empty():
		var part:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.attack==field_id and e.data.rt.get("branch_partial",false))
		print("DETACHED_FIELD ",terminal," PARTS ",part)
		check(part.size()>=2 and part.any(func(e):return e.data.rt.get("detached",false) and int(e.data.rt.carrier.age)>60),"actual independent pulse after original 60 frame lifetime")
		check(part.any(func(e):return e.data.rt.carrier.branch==1 and e.data.rt.carrier.age<=60) and part.filter(func(e):return e.data.rt.carrier.age>60).all(func(e):return e.data.rt.carrier.branch==0),"actual short hit plus late field hits")
		var total:=0
		for e in part: total+=int(e.data.rt.payload_budget.share)
		check(total<=100 and part.size()>=4,"paid budget across both lifecycle types")
		check(releases(w).filter(func(e):return e.uid==a.uid and int(e.data.attack)==field_id).size()==1,"original field paid exactly once")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"detached field deterministic continuation")
		print("RELEASED_AGAIN ",released_again," detached tick ",detached_tick)
	if DisplayServer.get_name()!="headless": check(saved,"late detached field GPU capture")
	scene.free()
	print("SKILL124_MIXED_FIELD_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
