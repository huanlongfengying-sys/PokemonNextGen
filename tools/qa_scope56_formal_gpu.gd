extends SceneTree
## Supervisor-owned acceptance: actual default scene, no active player save reads/writes.
var failures:Array[String]=[]
func _initialize()->void:
	call_deferred("run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func counts(w)->Dictionary:
	var out:Dictionary={}
	for a in w.animals.values():
		var k:String=str(a.species_id)+":"+str(a.gender)
		out[k]=int(out.get(k,0))+1
	return out
func run()->void:
	var expected:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_founder_plan.json"))
	if not expected is Dictionary or expected.get("founders",[]).size()!=316:
		push_error("missing exact founder contract"); quit(1); return
	var wanted:Dictionary={}
	for a in expected.founders:
		var k:String=str(a.species)+":"+str(a.gender)
		wanted[k]=int(wanted.get(k,0))+1
	var main:String=str(ProjectSettings.get_setting("application/run/main_scene"))
	check(main=="res://runtime/formal_ecology.tscn","existing default formal entry retained")
	var game=load(main).instantiate()
	game.autosave_enabled=false
	game.ecology_clock_enabled=false
	game.input_enabled=false
	root.add_child(game)
	await process_frame
	if game.ecology==null or not game.ecology.initialized:
		check(false,"formal world initialized"); quit(1); return
	var w=game.ecology
	check(w.map_width==192 and w.map_height==144,"formal world bounds 192x144")
	check(w.animals.size()==316 and counts(w)==wanted,"79 exact roots x4 with expected legal gender composition")
	var identities:Dictionary={}
	var valid:=true
	for uid in w.animals:
		var a:Dictionary=w.animals[uid]
		if uid!=a.uid or a.is_egg or not a.alive or not w.inside(w.pos(a.cell)): valid=false
		identities[uid]=[a.species_id,a.gender,a.personal_id,a.iv.duplicate(true),a.cell.duplicate(true)]
	check(valid and identities.size()==316,"316 living unique identities inside world")
	if DisplayServer.get_name()!="headless":
		await process_frame; await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		check(img!=null and img.get_width()>0 and img.save_png("res://.motion-unification/scope56-20261205/formal-kanto-gpu.png")==OK,"actual default scene GPU capture")
	var saved:Dictionary=game.snapshot()
	check(game.apply_snapshot(saved),"formal snapshot restore succeeds")
	var restored=game.ecology
	var same:bool=restored.animals.size()==identities.size() and restored.minute==w.minute
	for uid in identities:
		if not restored.animals.has(uid):
			same=false; continue
		var a:Dictionary=restored.animals[uid]
		if identities[uid]!=[a.species_id,a.gender,a.personal_id,a.iv,a.cell]: same=false
	check(same and counts(restored)==wanted,"formal reload does not reseed or mutate founders")
	root.remove_child(game); game.free()
	print("KANTO_SUPERVISOR_FORMAL failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
