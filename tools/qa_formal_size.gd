extends "res://tools/qa_formal_ecology.gd"
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Audit=preload("res://tools/qa_ecology_render_occlusion.gd")
var requested_size:=true
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path; game.input_enabled=false; game.ecology_clock_enabled=false
	game.ecology_spatial_enabled=true; game.ecology_size_enabled=requested_size; root.add_child(game)
func hashes()->Dictionary:
	var result:Dictionary={}
	for suffix in [".a",".b"]:
		if FileAccess.file_exists(path+suffix): result[suffix]=FileAccess.get_sha256(path+suffix)
	return result
func run()->void:
	start(); await process_frame
	var w=game.ecology
	check(w.initialized and w.size_variation_enabled and w.animals.size()==8,"formal new world has persistent size enabled in isolated candidate")
	if not w.initialized: stop(); quit(1); return
	check(game.load_map(game.ROAD_ID,game.ROAD_GATE,6) and game.interact() and game.ecology_view!=null,"real route gate enters the shared ecology")
	if game.ecology_view==null: stop(); quit(1); return
	var v=game.ecology_view
	var ids:Array[String]=[]
	for q in [0.0,1.0]:
		var uid:=""
		for dy in range(-5,6):
			for dx in range(-5,6):
				var p:Vector2i=game.cell+Vector2i(dx,dy)
				if p.x<1 or p.y<1 or p.x>29 or p.y>45: continue
				var probe:Dictionary={"uid":"qa_probe","species_id":"BUTTERFREE","size_value":q,"is_egg":false}
				if not Space.landing_clear(w,probe,p): continue
				uid=w.spawn("BUTTERFREE",p,"FEMALE")
				if uid=="": continue
				w.animals[uid].size_value=q; w.animals[uid].activity="rest"; break
			if uid!="": break
		if uid=="": check(false,"legal extreme body placement"); stop(); quit(1); return
		ids.append(uid)
	v.sync_actors(false); v.animate_actors(0.1); await process_frame
	var small:Sprite2D=v.actors[ids[0]].get_node("Sprite"); var big:Sprite2D=v.actors[ids[1]].get_node("Sprite")
	check(big.scale.x>small.scale.x*2.3,"actual formal map renderer scales extreme bodies")
	v.hud_canvas.hide()
	await capture("size_016_formal_extremes")
	var audit=Audit.new(); var violations:=0; var samples:=0; var worst:=0.0
	game.ecology_clock_enabled=true
	var begin:int=w.minute
	while w.minute-begin<60:
		await create_timer(0.16).timeout
		var sprites:Array=[]
		for node in v.actors.values(): sprites.append(node.get_node("Sprite"))
		var result:Dictionary=audit.audit(sprites); violations+=int(result.violations); worst=maxf(worst,float(result.worst)); samples+=1
	game.ecology_clock_enabled=false
	print("FORMAL_SIZE_ALPHA samples=",samples," violations=",violations," worst=",worst)
	check(samples>0 and violations==0,"real map body pixel samples retain half visibility")
	await capture("size_016_formal_life")
	check(game._commit_autosave() and game.save_queue.drain(),"isolated unified asynchronous save drains")
	var before:Dictionary=game.snapshot()
	stop(); start(); await process_frame
	check(game.ecology.size_variation_enabled and norm(game.snapshot())==norm(before),"formal unified save reload preserves body and world")
	var bytes:=hashes(); stop(); requested_size=false; start(); await process_frame
	check(game.autosave_suspended and not game._commit_autosave() and hashes()==bytes,"size-only rollback refuses newest version and preserves both journal files")
	stop(); requested_size=true; start(); await process_frame
	check(not game.autosave_suspended and norm(game.snapshot())==norm(before),"re-enable size restores exactly without rewinding")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_SIZE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
