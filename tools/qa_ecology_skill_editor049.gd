extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]
	for actor in actors:
		var unit=w.individual.unit(actor); unit.learn_move("SHADOWBALL"); unit.learn_move("STRINGSHOT"); actor.merge(unit.state,true)
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible,"actual in-game editor opens")
	if not is_instance_valid(ed): scene.free(); quit(1); return
	var p:Dictionary={"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"split":[{"angle":-10,"share":40},{"angle":0,"share":60}],"delay":12,"condition":"unbound"}
	ed.set_recipe(p); ed.refresh()
	check(ed.draft()==p and P.compile(P.graph_for(p))==p and not ed.get_ok_button().disabled,"editor preserves arbitrary archived shares and conditional typed program")
	ed.shares[0].value=95; ed.refresh(); check(ed.get_ok_button().disabled,"invalid energy budget disabled")
	ed.shares[0].value=100; ed.refresh(); ed.submit(); ed.hide()
	check(a.get("skill_research",{}).get("recipe",{})==p and not a.skill_research.equipped,"real submit starts research without free mastery")
	check(P.configure(w,actors[1],p),"second sparring participant learns recipe")
	var s:=start(w,a,actors[1]); check(not s.is_empty(),"real spar starts")
	var seen_fan:=false; var image_ok:=false
	if not s.is_empty():
		for i in range(1000):
			w.advance_realtime(Motor.DT); scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
			for uid in scene.actors:
				var n:Node2D=scene.actors[uid]
				var x:Sprite2D=n.get_node("SkillNet"); var y:Sprite2D=n.get_node("SkillNetB")
				if x.visible and y.visible and x.position.distance_to(y.position)>1:
					seen_fan=true
					if DisplayServer.get_name()!="headless" and not image_ok:
						await process_frame; await RenderingServer.frame_post_draw
						image_ok=root.get_texture().get_image().save_png("res://.motion-unification/skill049-fan.png")==OK
			if results(w).any(func(e):return e.data.get("program",{}).has("condition") and e.data.damage>0): break
	check(seen_fan,"two actual paid branch sprites visible")
	check(results(w).any(func(e):return e.data.get("program",{}).has("condition") and e.data.damage>0),"conditional real contact")
	check(clone(w)!=null,"conditional skill restores")
	if DisplayServer.get_name()!="headless": check(image_ok,"GPU fan image saved")
	scene.free(); print("EDITOR049_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
