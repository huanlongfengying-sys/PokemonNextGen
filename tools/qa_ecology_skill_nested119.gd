extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func run()->void:
	await nested()
	early_contact()
	print("SKILL119_TREE_FORK_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func known(w,a:Dictionary)->void:
	var u=w.individual.unit(a); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); u.learn_move("GUST"); a.merge(u.state,true)
func recipe()->Dictionary:
	var rows:Array=[]
	for i in range(4):
		var root_angle:=-15 if i<2 else 15
		var child_angle:int=[-15,5,-5,15][i]
		rows.append({"angle":root_angle+child_angle,"share":25,"path":[{"at":2,"angle":root_angle},{"at":4,"angle":child_angle}],"vm":[{"op":"wait","ticks":2},{"op":"track","rate":10},{"op":"shape","form":"net"}]})
	return {"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"fork_after":2,"split":rows,"multi":true,"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
func nested()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors: known(w,v)
	var p:=recipe()
	check(P.same_recipe(P.compile(P.graph_for(p)),p) and P.configure(w,a,p),"canonical two-level tree")
	var bad:=p.duplicate(true); bad.split[1].path[1].at=5
	check(P.compile(bad).is_empty(),"siblings must share split time")
	bad=p.duplicate(true); bad.split[1].path.pop_back(); bad.split[1].angle=-15
	check(P.compile(bad).is_empty(),"leaf cannot also be internal stem")
	bad=p.duplicate(true); bad.split[3].path[0].angle=20; bad.split[3].angle=35
	check(P.compile(bad).is_empty(),"unary disconnected prefix rejected")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"actual opposing hold")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible,"actual editor")
	if not is_instance_valid(ed): scene.free(); return
	ed.set_recipe(p); ed.open_fan(); ed.fan_text.text=JSON.stringify(p.split); ed.refresh_fan()
	check(not ed.fan_dialog.get_ok_button().disabled,"tree JSON editor permits nested recipe")
	ed.fan_dialog.confirmed.emit(); ed.fan_dialog.hide(); check(P.same_recipe(ed.draft(),p),"tree survives editor roundtrip"); ed.hide()
	var s:=start(w,a,b); check(not s.is_empty(),"actual accepted spar")
	if s.is_empty(): scene.free(); return
	var copy:Model=null; var terminal:Dictionary={}; var stage1:=false; var stage2:=false; var stage3:=false; var visible:=false; var saved:=false
	for i in range(1600):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).has("fork_after"):
			var points:=C.visual_points(m)
			if int(m.age)>0 and int(m.age)<=2 and points.size()==1: stage1=true
			if int(m.age)>2 and int(m.age)<=4 and points.size()==2 and points[0].distance_to(points[1])>0.1:
				stage2=true
				if copy==null: copy=clone(w); check(copy!=null,"actual between fork levels saves")
			if int(m.age)>4 and points.size()==4:
				stage3=true
				if scene.actors.has(a.uid):
					var node:Node2D=scene.actors[a.uid]
					visible=node.has_node("SkillNetD") and node.get_node("SkillNetD").visible
					if visible and not saved and DisplayServer.get_name()!="headless":
						await process_frame; await RenderingServer.frame_post_draw
						saved=root.get_texture().get_image().save_png("res://.motion-unification/skill119/nested-fork.png")==OK
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not rows.is_empty(): terminal=rows[0].data; break
	check(stage1 and stage2 and stage3 and visible,"one physical stem becomes two, then four actual carriers")
	if DisplayServer.get_name()!="headless": check(saved,"GPU capture")
	check(not terminal.is_empty(),"one terminal result")
	if not terminal.is_empty():
		var parts:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false) and e.data.rt.attack==terminal.rt.attack)
		var total:=0
		for e in parts: total+=int(e.data.rt.payload_budget.share)
		check(parts.size()==4 and total==100 and parts.all(func(e):return e.data.rt.carrier.age>4 and e.data.effect=="speed"),"four separately armed contacts share one budget")
		check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1 and Stamina.valid_cost(terminal,p.base),"one real SP debit")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact nested replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.get("branch_partial",false):
				e.data.rt.carrier.vm[0].ticks=3; break
		check(not Model.new().restore(bad),"forged ancestor timing rejected")
	scene.free()
func early_contact()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors: known(w,v)
	var p:=recipe(); p.fork_after=20
	for child in p.split:
		child.path[0].at=20; child.path[1].at=24; child.erase("vm")
	check(P.configure(w,a,p),"long inert stem configured")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opponent stays")
	var s:=start(w,a,b)
	check(not s.is_empty(),"actual early-contact spar")
	if s.is_empty(): return
	var terminal:Dictionary={}; var launched:=false
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not rows.is_empty(): terminal=rows[0].data; break
		if not w.duels.has(s.id): break
	check(not terminal.is_empty() and terminal.effect=="miss" and terminal.rt.branch_rows.is_empty(),"early physical contact extinguishes all descendants")
	if not terminal.is_empty():
		var paid:=releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack)
		check(paid.size()==1 and terminal.rt.tick-paid[0].data.tick<20 and Stamina.valid_cost(terminal,p.base),"actual pre-fork abort wastes paid energy")
	check(clone(w)!=null,"early abort restore")
