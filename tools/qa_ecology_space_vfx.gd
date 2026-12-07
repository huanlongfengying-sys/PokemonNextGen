extends "res://tools/qa_ecology_space_operations.gd"
func run()->void:
	var duo:=setup_pair("GASTLY"); var w:Model=duo[0]; var a:Dictionary=duo[1]; var b:Dictionary=duo[2]
	var p:=P.compile({"carrier":"self_space","mix":{"GHOST":100},"space":{"direction":"away","distance":64,"phase":24}})
	var hold:Dictionary=Cap.candidates(b).filter(func(x):return x.carrier in Cap.FORMS)[0].duplicate(true)
	hold.vm=[{"op":"anchor"},{"op":"wait","ticks":50},{"op":"resume"}]
	check(P.configure(w,a,p) and P.configure(w,b,hold),"real phase recipe")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=point(w)+Vector2i.DOWN*3; root.add_child(scene)
	await process_frame
	var editor=load("res://runtime/ecology/ecology_skill_editor.gd").new(); root.add_child(editor)
	editor.open_for(w,a); editor.set_recipe(p)
	check(P.same_recipe(editor.draft(),p),"actual editor roundtrip")
	editor.hide(); editor.queue_free()
	scene.hud_canvas.visible=false
	var s:=start(w,a,b); check(not s.is_empty(),"actual scene spar")
	var phase:=false; var arrival:=false; var shots:=false
	for i in range(180):
		w.advance_realtime(Motor.DT)
		scene.sync_actors(false); scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
		await process_frame
		var node:Node2D=scene.actors.get(a.uid)
		if node==null: continue
		if Shift.phased(w,a) and not phase:
			phase=node.get_node("Sprite").modulate.a<0.1
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://.motion-unification/space-20261206/phase.png")==OK,"GPU phase captured")
		if phase and not Shift.phased(w,a) and results(w).any(func(e):return e.uid==a.uid and e.data.effect=="space"):
			arrival=node.get_node("Sprite").modulate.a>0.9
			var portals:=0
			for child in scene.actor_layer.get_children():
				if child.get_meta("receipt_vfx",false) and child.has_node("BattleVFX"): portals+=1
			shots=portals>=2
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png("res://.motion-unification/space-20261206/arrival.png")==OK,"GPU arrival captured")
			break
	check(phase and arrival and shots,"actual disappearance, reappearance and both spatial particles")
	scene.free(); await process_frame
	print("SPACE_VFX ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
