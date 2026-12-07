extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]
	for actor in actors:
		var unit=w.individual.unit(actor); unit.learn_move("BUGBITE",0); unit.learn_move("STRINGSHOT"); unit.learn_move("WATERGUN"); unit.learn_move("THUNDERSHOCK",1); actor.merge(unit.state,true)
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible and ed.material_toggle.is_inside_tree(),"material control visible in actual skill editor")
	var p:Dictionary={"base":"BUGBITE","carrier":"part_contact","mix":{"BUG":40,"WATER":40,"ELECTRIC":20},"materialize":true,"condition":{"op":"all","items":[{"op":"eq","metric":"visible","value":1},{"op":"lte","metric":"target_distance","value":64}]},"vm":[{"op":"if","when":{"op":"gte","metric":"material_conductivity","value":75},"then":[{"op":"wait","ticks":2},{"op":"track","rate":10}],"else":[{"op":"anchor"}]}],"payload":[{"kind":"damage","share":40},{"kind":"bind","share":60,"technique":"STRINGSHOT","when":{"op":"gte","metric":"material_cohesion","value":75}}]}
	ed.set_recipe(p); ed.refresh()
	check(ed.material_toggle.button_pressed and P.same_recipe(ed.draft(),p),"editor preserves combined body material recipe")
	var expected:=p.duplicate(true); expected.condition.items[1].value=48
	ed.release_guard_text.text=JSON.stringify(expected.condition)
	ed.release_guard_dialog.confirmed.emit()
	print("GUARD ",ed.release_guard_value()," valid=",P.release_guard_valid(JSON.parse_string(ed.release_guard_text.text))," draft=",ed.draft()," expected=",expected); check(P.same_recipe(ed.draft(),expected),"editor applies nested sensor condition without losing body VM")
	ed.submit()
	check(P.same_recipe(a.get("skill_research",{}).get("recipe",{}),expected) and not a.skill_research.equipped,"editor saves unmastered native combined research")
	scene.free(); print("FRAMEWORK170_EDITOR_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
