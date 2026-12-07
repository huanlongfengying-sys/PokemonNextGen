extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func check_visual(move:String,technique:String,mix:Dictionary,form:String)->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5)
	var recipe={"base":move,"carrier":form,"mix":mix}
	for a in actors:
		var unit=w.individual.unit(a); unit.learn_move(move); unit.learn_move(technique); a.merge(unit.state,true)
		check(P.configure(w,a,recipe),"configure "+move)
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(actors[0].cell)+Vector2i.DOWN
	root.add_child(scene); await process_frame
	var s:=start(w,actors[0],actors[1])
	check(not s.is_empty(),"real visible "+move)
	var seen:=false; var saved:=false
	if not s.is_empty():
		for i in range(1000):
			w.advance_realtime(Motor.DT); scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
			for uid in scene.actors:
				var node:Node2D=scene.actors[uid]; var glow:Sprite2D=node.get_node("SkillGlow")
				if not glow.visible: continue
				var actual:bool=node.has_meta("rt_body_offset") if form=="part_contact" else not node.get_meta("rt_boost_program",{}).is_empty()
				if not actual: continue
				seen=true
				if DisplayServer.get_name()!="headless" and not saved:
					await process_frame; await RenderingServer.frame_post_draw
					saved=root.get_texture().get_image().save_png("res://.motion-unification/skill050-"+move+".png")==OK
			if seen: break
	check(seen,"live "+form+" uses actual local attack or active boost")
	if DisplayServer.get_name()!="headless": check(saved,"GPU "+move+" frame")
	scene.free(); await process_frame
func run()->void:
	await check_visual("BITE","STRINGSHOT",{"DARK":60,"BUG":40},"part_contact")
	await check_visual("HARDEN","THUNDERSHOCK",{"NORMAL":60,"ELECTRIC":40},"self_boost")
	print("BODY_VISUAL050_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
