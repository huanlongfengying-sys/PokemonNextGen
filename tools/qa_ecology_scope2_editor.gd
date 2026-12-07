extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var w:=fixture(); var actors:=pair(w,0.5,0.5); var a:Dictionary=actors[0]
	for actor in actors:
		actor.moves=[]
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN; root.add_child(scene)
	await process_frame
	scene.selected=a.uid; scene.request_research_editor(scene.player_cell)
	var ed=scene.skill_editor
	check(is_instance_valid(ed) and ed.visible and ed.material_toggle.is_inside_tree(),"material control visible in actual skill editor")
	var p:Dictionary={"base":"CAPABILITY_PART_MOUTH","carrier":"part_contact","mix":{"BUG":100},"materialize":true,"condition":{"op":"all","items":[{"op":"eq","metric":"visible","value":1},{"op":"lte","metric":"target_distance","value":64}]},"vm":[{"op":"if","when":{"op":"gte","metric":"material_conductivity","value":75},"then":[{"op":"wait","ticks":2},{"op":"track","rate":10}],"else":[{"op":"anchor"}]}],"payload":[{"kind":"damage","share":40},{"kind":"bind","share":60,"technique":"CAPABILITY_BIND_FIBER","when":{"op":"gte","metric":"material_cohesion","value":75}}]}
	ed.set_recipe(p); ed.refresh()
	check(ed.material_toggle.button_pressed and P.same_recipe(ed.draft(),p),"editor preserves combined body material recipe")
	var expected:=P.compile({"carrier":"compound","mix":{"BUG":100},"split":[{"carrier":"part_contact","part":"mouth","angle":0,"share":50},{"carrier":"part_contact","part":"body","angle":0,"share":50,"after":{"lane":0,"delay":1,"inherit":true,"origin":"caster"}}]})
	ed.set_recipe(expected); ed.refresh()
	ed.open_fan()
	check(not expected.is_empty() and P.same_recipe(ed.draft(),expected) and ed.fan_dialog.visible,"editor preserves compound dependency and separate actuators"); ed.fan_dialog.hide()
	ed.submit()
	check(P.same_recipe(a.get("skill_research",{}).get("recipe",{}),expected) and not a.skill_research.equipped and a.moves.is_empty(),"editor saves unmastered native combined research")
	scene.free(); print("SCOPE2_EDITOR_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
