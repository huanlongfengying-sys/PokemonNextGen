extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		var unit=w.individual.unit(v); unit.learn_move("SHADOWBALL"); unit.learn_move("STRINGSHOT"); unit.learn_move("GUST"); v.merge(unit.state,true)
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"split":[{"angle":-30,"share":40,"vm":[{"op":"shape","form":"line"},{"op":"turn","degrees":-15},{"op":"wait","ticks":5},{"op":"turn","degrees":15}]},{"angle":0,"share":60,"vm":[{"op":"anchor"},{"op":"wait","ticks":4},{"op":"resume"},{"op":"shape","form":"net"}]}]}
	check(P.compile(P.graph_for(p))==p and P.knows(w,a,p),"independent child programs compile")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible,"actual recipe editor")
	if not is_instance_valid(ed): scene.free(); quit(1); return
	ed.set_recipe(p); ed.open_vm(); ed.vm_target.select(2); ed.load_vm_target()
	check(ed.vm_dialog.visible and norm(JSON.parse_string(ed.vm_text.text))==norm(p.split[1].vm),"branch editor loads distinct stream")
	ed.vm_text.text=JSON.stringify([{"op":"velocity","percent":500}]); ed.refresh_vm()
	check(ed.vm_dialog.get_ok_button().disabled,"invalid velocity disabled")
	ed.vm_text.text=JSON.stringify(p.split[1].vm); ed.refresh_vm(); ed.vm_dialog.confirmed.emit(); ed.vm_dialog.hide()
	check(ed.draft()==p and not ed.get_ok_button().disabled,"independent branch programs persist in draft")
	ed.submit(); ed.hide()
	check(a.get("skill_research",{}).get("recipe",{})==p,"actual research submission")
	var hold:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}
	check(P.configure(w,b,hold),"stationary opposing carrier fixture")
	var s:=start(w,a,b); check(not s.is_empty(),"real battle")
	if s.is_empty(): scene.free(); quit(1); return
	var visual:=false; var independent:=false; var saved:=false; var attempted:=false; var copy:Model=null
	for i in range(1100):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).has("split"):
			var shapes:=C.visual_shapes(m); var pts:=C.visual_points(m)
			if shapes==["line","ball"] and pts.size()==2 and pts[0].distance_to(pts[1])>1:
				independent=true
				var node:Node2D=scene.actors[a.uid]
				var n:Sprite2D=node.get_node("SkillNet"); var o:Sprite2D=node.get_node("SkillNetB")
				visual=visual or n.visible and o.visible and n.texture!=null and o.texture!=null and n.position.distance_to(o.position)>1
				if not attempted: attempted=true; copy=clone(w)
				if DisplayServer.get_name()!="headless" and visual and not saved:
					await process_frame; await RenderingServer.frame_post_draw
					saved=root.get_texture().get_image().save_png("res://.motion-unification/skill084/branch-live.png")==OK
		if results(w).any(func(e):return e.uid==a.uid and e.data.damage>0 and e.data.get("program",{}).has("split")): break
	check(independent,"actual separate branch trajectories and shapes")
	check(visual,"actual two different branch sprites")
	if DisplayServer.get_name()!="headless": check(saved,"actual GPU frame")
	var hits_a:=results(w).filter(func(e):return e.uid==a.uid and e.data.damage>0 and e.data.get("program",{}).has("split"))
	check(not hits_a.is_empty(),"real branch hits")
	if not hits_a.is_empty():
		var receipt:Dictionary=hits_a[0].data
		check(receipt.rt.carrier.share==p.split[int(receipt.rt.carrier.branch)].share and C.branch_matches(receipt.rt.carrier,p),"conserved independent branch share")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"exact mid-branch replay")
		var restored:=clone(w); check(restored!=null,"actual hit save")
		if restored!=null:
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.get("program",{}).has("split") and e.data.damage>0:
					e.data.rt.carrier.vm[0]={"op":"velocity","percent":100}; break
			check(not restored.restore(bad),"forged branch program refused")
	scene.free(); print("BRANCH084_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
