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
	var p:Dictionary={"base":"SHADOWBALL","carrier":"line","mix":{"NORMAL":100},"coalesce":true,"couple":true,"vm":[{"op":"turn","degrees":60}],"after_fusion":[{"op":"track","rate":10}],"payload":[{"kind":"damage","share":100}]}
	ed.set_recipe(p); ed.refresh()
	check(P.same_recipe(ed.draft(),p) and P.same_recipe(P.compile(P.graph_for(p)),p),"editor and tree preserve actual fusion continuation")
	ed.open_vm()
	check(ed.vm_target.item_count==2 and ed.vm_target.get_item_metadata(1).field=="after_fusion","single source has actual fusion continuation editor target")
	ed.vm_target.select(1); ed.load_vm_target()
	check(P.VM.compile(JSON.parse_string(ed.vm_text.text))==p.after_fusion,"continuation editor reads saved native code")
	ed.vm_text.text=JSON.stringify([{"op":"turn","degrees":-45},{"op":"track","rate":10}])
	ed.vm_dialog.confirmed.emit(); ed.vm_dialog.hide()
	var expected:=p.duplicate(true); expected.after_fusion=[{"op":"turn","degrees":-45},{"op":"track","rate":10}]
	check(P.same_recipe(ed.draft(),expected),"editing fusion continuation preserves original trajectory")
	ed.set_recipe(p); ed.refresh(); ed.submit()
	check(P.same_recipe(a.get("skill_research",{}).get("recipe",{}),p) and not a.skill_research.equipped,"actual editor submit records learned research without mastery")
	scene.free(); print("FRAMEWORK152_EDITOR_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
