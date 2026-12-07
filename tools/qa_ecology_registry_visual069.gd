extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/showdown_generated_recipes.json"))
	for move in data:
		await visual(move,data[move])
	print("REGISTRY_VISUAL069_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
func visual(move:String,src:Dictionary)->void:
	var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
	for v in actors:
		v.contest.smart=255; v.iv.DEFENSE=31; v.ev.DEFENSE=252; v.iv.SPECIAL_DEFENSE=31; v.ev.SPECIAL_DEFENSE=252; v.sleep_pressure=0
	b.nature="TIMID"
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	var unit=w.individual.unit(a); unit.learn_move(move); a.merge(unit.state,true)
	check(P.configure(w,a,{"base":move,"carrier":src.carrier,"mix":{row.type:100}}),move+" configured")
	var scene=load("res://runtime/ecology/caterpie_lab.tscn").instantiate()
	scene.world=w; scene.save_enabled=false; scene.simulation_enabled=false; scene.player_cell=w.pos(a.cell)+Vector2i.DOWN
	root.add_child(scene); await process_frame
	var s:=start(w,a,b)
	check(not s.is_empty(),move+" active spar")
	var seen:=false; var saved:=false
	if not s.is_empty():
		for i in range(1200):
			w.advance_realtime(Motor.DT); scene.sync_realtime_actors(); scene.animate_actors(Motor.DT)
			if scene.actors.has(a.uid):
				var node:Node2D=scene.actors[a.uid]
				var fx:Sprite2D=node.get_node("SkillGlow" if src.carrier=="part_contact" else "SkillNet")
				var actual:bool=node.has_meta("rt_body_offset") if src.carrier=="part_contact" else not node.get_meta("rt_carrier_offsets",[]).is_empty()
				if fx.visible and fx.texture!=null and actual and node.get_meta("rt_phase","")=="dash":
					seen=true
					await process_frame; await RenderingServer.frame_post_draw
					saved=root.get_texture().get_image().save_png("res://.motion-unification/skill069-"+move+".png")==OK
					break
			if not w.duels.has(s.id): break
	check(seen,move+" actual visible carrier or body animation")
	check(saved,move+" GPU frame captured")
	scene.free(); await process_frame
