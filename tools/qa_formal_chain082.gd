extends "res://tools/qa_formal_realtime_tackle.gd"
const Program=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	start(); await process_frame
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact(),"original route entrance to formal skill editor")
	var w:Model=game.ecology; var ids:=setup_pair(w); var v=game.ecology_view
	check(ids.size()==2,"real legal controlled cohort")
	if ids.size()!=2: stop(); quit(1); return
	var a:Dictionary=w.animals[ids[0]]
	if w.distance(game.cell,w.pos(a.cell))>4:
		check(follow(route_to(func(p):return w.distance(p,w.pos(a.cell))<=4 and w.distance(p,w.pos(a.cell))>=2)),"player walks into research range")
	var unit=w.individual.unit(a); unit.learn_move("EMBER"); unit.learn_move("STRINGSHOT"); a.merge(unit.state,true)
	v.sync_actors(false); v.selected=a.uid; v.request_research_editor(game.cell)
	var ed=v.skill_editor
	check(is_instance_valid(ed) and ed.visible,"embedded editor is actual scene UI")
	if not is_instance_valid(ed): stop(); quit(1); return
	var net:=Program.native_recipe(w,"STRINGSHOT"); var fire:=Program.native_recipe(w,"EMBER")
	var plan:Dictionary={"mode":"sequence","steps":[{"when":"always","recipe":net},{"when":"always","recipe":fire}]}
	ed.chain_mode.select(0); ed.chain_length.value=2; ed.select_meta(ed.chain_recipes[0],net); ed.select_meta(ed.chain_recipes[1],fire); ed.refresh_chain()
	check(ed.chain_draft()==plan and not ed.chain_submit.disabled,"formal editor creates real paid technique sequence")
	ed.chain_submit.pressed.emit(); ed.hide()
	check(a.get("skill_chain",{})==plan,"formal chain entered authoritative actor")
	check(game.save_queue.drain(),"embedded signal commits through sole journal")
	var before:Dictionary=game.snapshot(); stop(); start(); await process_frame
	check(norm(game.snapshot())==norm(before),"formal main reload retains exact skill chain")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_CHAIN082_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
