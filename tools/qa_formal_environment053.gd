extends "res://tools/qa_formal_environment047.gd"
func run()->void:
	var original:=Store.new("user://nextgen_overworld_v1.json")
	var candidates:=original.candidates()
	if not candidates.is_empty():
		var isolated:=Store.new(path)
		check(isolated.commit(candidates[0].state),"copy formal journal into isolated QA journal")
	start(); await process_frame
	var w=game.ecology
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/environment053_manifest.json"))
	for kind in w.Entities.Next.KINDS:
		var r:Dictionary={}
		for candidate in w.resources.values():
			if candidate.kind==kind: r=candidate; break
		check(not r.is_empty(),kind+" formal owner resource")
		if r.is_empty(): continue
		var p:Vector2i=w.pos(r.cell)
		var observer:=Vector2i(-1,-1)
		for d in w.DIRS:
			if w.walkable(p+d) and w.SpatialMotion.player_clear(w,p+d,p+d):
				observer=p+d; break
		check(observer.x>=0 and game.load_map(Model.region_id(observer),observer,2),kind+" actual map")
		if observer.x<0: continue
		await process_frame
		var lab=game.ecology_view
		var s:Sprite2D=lab.plants.get(r.id)
		var key:String="env17_"+kind
		var source:String="res://runtime/ecology/data/"+key+".png"
		var image:Image=w.Entities.cover_image(r)
		check(s!=null and s.texture==lab.texture(key) and s.visible,kind+" visible sprite node")
		check(image!=null and not image.is_empty() and image.get_width()==int(manifest[key].width) and image.get_height()==int(manifest[key].height) and FileAccess.get_sha256(source).to_upper()==str(manifest[key].sha256).to_upper(),kind+" sourced sprite SHA and dimensions")
		check(lab.inspect_at(p) and lab.interaction_notice.contains(w.Entities.Next.LABEL[kind]),kind+" Chinese inspection")
	var n:int=w.resources.size()
	check(not game.autosave_suspended and game._commit_autosave() and game.save_queue.drain(),"isolated formal save")
	stop(); start(); await process_frame
	check(not game.autosave_suspended and game.ecology.resources.size()==n,"formal restart retains identities")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ENV053 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
