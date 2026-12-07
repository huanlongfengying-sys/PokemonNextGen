extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=preload("res://runtime/ecology/ecology_skill_carrier.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.0,0.0); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for actor in actors:
		var u=w.individual.unit(actor); u.learn_move("SHADOWBALL"); u.learn_move("STRINGSHOT"); u.learn_move("POISONPOWDER"); actor.merge(u.state,true)
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"POISON":100},"payload":[{"kind":"status","share":100,"technique":"POISONPOWDER"}],"split":[{"angle":-45,"share":40,"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]},{"angle":0,"share":60,"vm":[{"op":"velocity","percent":50},{"op":"accelerate","rate":300,"percent":100},{"op":"distance","pixels":6},{"op":"shape","form":"net"}],"payload":[{"kind":"damage","share":50},{"kind":"bind","share":50,"technique":"STRINGSHOT"}]}]}
	check(P.compile(P.graph_for(p))==p and P.knows(w,a,p),"mixed branch graph compiler and knowledge")
	check(P.VM.compile([{"op":"distance","pixels":193}]).is_empty() and P.VM.compile([{"op":"accelerate","rate":500,"percent":100}]).is_empty(),"distance and acceleration bounds")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	ed.set_recipe(p); ed.open_payload()
	check(ed.payload_dialog.visible and norm(JSON.parse_string(ed.payload_text.text))==norm(p.payload),"common payload editor")
	ed.payload_target.select(2); ed.load_payload_target()
	check(norm(JSON.parse_string(ed.payload_text.text))==norm(p.split[1].payload),"branch payload editor")
	ed.payload_text.text=JSON.stringify([{"kind":"damage","share":150}]); ed.refresh_payload()
	check(ed.payload_dialog.get_ok_button().disabled,"invalid payload disabled")
	ed.payload_text.text=JSON.stringify(p.split[1].payload); ed.refresh_payload(); ed.payload_dialog.confirmed.emit(); ed.payload_dialog.hide()
	check(ed.draft()==p and not ed.get_ok_button().disabled,"full branch VM and payload round trip")
	ed.submit(); ed.hide()
	check(a.get("skill_research",{}).get("recipe",{})==p,"real mixed research submission")
	check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]}),"opponent recipe")
	var s:=start(w,a,b); check(not s.is_empty(),"actual spar")
	if s.is_empty(): scene.free(); quit(1); return
	var copy:Model=null; var changed:=false; var accelerated:=false; var visual:=false; var saved:=false
	for i in range(1100):
		w.advance_realtime(Motor.DT)
		if copy!=null: copy.advance_realtime(Motor.DT)
		scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		if not w.duels.has(s.id): break
		var m:Dictionary=s.rt.motors[a.uid]
		if m.phase=="dash" and m.attack.get("program",{}).has("split"):
			var child:=C.branch_attack(m.attack,1)
			var o:=Motor.unpack3(child.origin)
			var state:=P.VM.sample(C.code_of(child),"ball",Vector2(o.x,o.y),Motor.unpack(m.heading),int(m.age))
			if state.speed>0.5 and state.speed<1.0: accelerated=true
			if state.shape=="net" and state.travel>=6.0: changed=true
			if copy==null: copy=clone(w)
			if changed:
				var node:Node2D=scene.actors[a.uid]; var sprite:Sprite2D=node.get_node("SkillNetB")
				visual=visual or sprite.visible and sprite.texture!=null
				if DisplayServer.get_name()!="headless" and visual and not saved:
					await process_frame; await RenderingServer.frame_post_draw
					saved=root.get_texture().get_image().save_png("res://.motion-unification/skill086/live.png")==OK
		if results(w).any(func(e):return e.uid==a.uid and e.data.rt.has("payload_budget")): break
	check(accelerated,"acceleration in actual live carrier")
	check(changed,"actual distance-triggered shape transformation")
	check(visual,"actual native sprite for transformed branch")
	var rows:=results(w).filter(func(e):return e.uid==a.uid and e.data.rt.has("payload_budget"))
	check(not rows.is_empty(),"actual independent payload contact")
	if not rows.is_empty():
		var d:Dictionary=rows[0].data
		check(d.rt.carrier.branch==1 and d.rt.carrier.share==60 and d.damage>0 and d.rt.payload_bind.duration==36 and not d.rt.has("payload_status"),"only selected branch effects with conserved budget")
		check(d.hp_before-d.hp_after==d.damage,"single authoritative HP settlement")
		check(copy!=null and norm(copy.snapshot())==norm(w.snapshot()),"deterministic mid-trajectory reload")
		var restored:=clone(w); check(restored!=null,"completed mixed receipt reload")
		if restored!=null:
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="battle_action" and e.uid==a.uid and e.data.rt.has("payload_budget"):
					e.data.rt.payload_budget.share=100; break
			check(not restored.restore(bad),"forged branch energy rejected")
	if DisplayServer.get_name()!="headless": check(saved,"GPU snapshot saved")
	scene.free(); print("SKILL086_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
