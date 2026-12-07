extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var u=w.individual.unit(v); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); v.merge(u.state,true)
	var branches:Array=[]
	for i in range(6):
		branches.append({"angle":-40+i*15,"share":20 if i in [2,3] else 15,"vm":[{"op":"anchor"},{"op":"wait","ticks":3+i},{"op":"resume"},{"op":"track","rate":10},{"op":"shape","form":"net"}]})
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"NORMAL":100},"split":branches,"multi":true,"payload":[{"kind":"bind","share":100,"technique":"STRINGSHOT"}]}
	check(P.same_recipe(P.compile(P.graph_for(p)),p) and P.configure(w,a,p),"six independent canonical programs")
	var bad:=p.duplicate(true); bad.split.append({"angle":45,"share":10})
	check(P.compile(bad).is_empty(),"branch limit prevents oversized recipe")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"real opposing hold")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate(); scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible,"actual editor opened")
	if not is_instance_valid(ed): scene.free(); quit(1); return
	ed.set_recipe(p); ed.open_vm()
	check(ed.vm_target.item_count==7 and P.same_recipe(ed.draft(),p),"all six editable and preserved")
	ed.vm_dialog.hide(); ed.hide()
	var s:=start(w,a,b); check(not s.is_empty(),"actual accepted spar")
	if s.is_empty(): scene.free(); quit(1); return
	var copy:Model=null; var terminal:Dictionary={}; var visible:=false; var saved:=false
	for i in range(1600):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).get("split",[]).size()==6 and C.visual_points(m).size()==6 and scene.actors.has(a.uid):
			var node:Node2D=scene.actors[a.uid]
			visible=true
			for name in ["SkillNet","SkillNetB","SkillNetC","SkillNetD","SkillNetE","SkillNetF"]:
				visible=visible and node.has_node(name) and node.get_node(name).visible and node.get_node(name).texture!=null
			if visible and DisplayServer.get_name()!="headless" and not saved:
				await process_frame; await RenderingServer.frame_post_draw
				saved=root.get_texture().get_image().save_png("res://.motion-unification/skill117/six-branch-live.png")==OK
		if copy==null and m.attack.get("branch_rows",[]).size()>=1 and m.attack.branch_rows.size()<6:
			copy=clone(w); check(copy!=null,"pending six-way cast restores")
			if copy!=null:
				bad=w.snapshot(); bad.duels[s.id].rt.motors[a.uid].attack.vm_traces["6"]={"targets":[],"bounces":[]}
				check(not copy.restore(bad),"out-of-range trace rejected")
		var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("branch_rows"))
		if not rows.is_empty(): terminal=rows[0].data; break
	check(visible,"all six real carrier sprite nodes visible")
	if DisplayServer.get_name()!="headless": check(saved,"real GPU frame captured")
	check(not terminal.is_empty(),"single terminal cast")
	if not terminal.is_empty():
		print("FAN_RECEIPT ",terminal)
		var partial:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.get("branch_partial",false) and e.data.rt.attack==terminal.rt.attack)
		var allocated:=0
		for e in partial: allocated+=int(e.data.rt.payload_budget.share)
		check(partial.size()==6 and allocated==100 and terminal.rt.branch_rows.size()==6 and terminal.rt.branch_rows.all(func(x):return x.effect=="speed"),"six actual bind contacts conserve total share")
		check(releases(w).filter(func(e):return e.uid==a.uid and e.data.attack==terminal.rt.attack).size()==1 and Stamina.valid_cost(terminal,p.base),"one release and one debit")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()) and clone(w)!=null,"exact pending and final replay")
		bad=w.snapshot()
		for e in bad.events:
			if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("branch_rows"):
				e.data.rt.branch_rows[-1].index=6; break
		check(not Model.new().restore(bad),"out-of-range branch receipt rejected")
	scene.free()
	print("SKILL117_FAN_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
