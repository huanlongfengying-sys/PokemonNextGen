extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]
	for actor in actors:
		var unit=w.individual.unit(actor); unit.learn_move("SHADOWBALL"); unit.learn_move("STRINGSHOT"); unit.learn_move("GUST"); actor.merge(unit.state,true)
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible and ed.couple_toggle.is_inside_tree(),"collision fusion control visible in actual skill editor")
	var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"coalesce":true,"couple":true,"split":[{"angle":-15,"share":50,"vm":[{"op":"wait","ticks":1}],"after_fusion":[{"op":"turn","degrees":45}]},{"angle":15,"share":50,"vm":[{"op":"wait","ticks":1}],"after_fusion":[{"op":"track","rate":10}]}],"multi":true,"payload":[{"kind":"damage","share":100}]}
	ed.set_recipe(p); ed.refresh()
	check(P.same_recipe(ed.draft(),p) and P.same_recipe(P.compile(P.graph_for(p)),p),"editor and tree preserve actual fusion continuation")
	ed.coalesce_toggle.button_pressed=false
	check(not ed.couple_toggle.button_pressed and ed.fork_after.editable,"disable dynamic topology clears fusion and restores legacy controls")
	ed.couple_toggle.button_pressed=true
	check(ed.coalesce_toggle.button_pressed and not ed.fork_after.editable and not ed.merge_after.editable,"fusion enables dynamic topology without preset phases")
	ed.set_recipe(p); ed.refresh(); ed.submit()
	check(P.same_recipe(a.get("skill_research",{}).get("recipe",{}),p) and not a.skill_research.equipped,"actual editor submit records learned research without mastery")
	scene.free(); print("FRAMEWORK151_EDITOR_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
