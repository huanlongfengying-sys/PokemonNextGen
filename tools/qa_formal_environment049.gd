extends "res://tools/qa_formal_environment047.gd"
func run()->void:
	var original:=Store.new("user://nextgen_overworld_v1.json")
	var candidates:=original.candidates()
	if not candidates.is_empty():
		var isolated:=Store.new(path)
		check(isolated.commit(candidates[0].state),"copy actual formal save into isolated journal")
	start(); await process_frame
	var w=game.ecology
	check(not game.autosave_suspended and w.totals.get("habitats049",false),"normal formal startup contains new entities")
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/environment049_manifest.json"))
	for kind in w.Entities.More.KINDS:
		var r:Dictionary={}
		for candidate in w.resources.values():
			if candidate.kind==kind: r=candidate; break
		check(not r.is_empty(),kind+" exists in actual formal world")
		if r.is_empty(): continue
		var p:Vector2i=w.pos(r.cell)
		var observer:=Vector2i(-1,-1)
		for d in w.DIRS:
			if w.walkable(p+d) and w.SpatialMotion.player_clear(w,p+d,p+d):
				observer=p+d; break
		check(observer.x>=0 and game.load_map(Model.region_id(observer),observer,2),kind+" reachable actual region")
		if observer.x<0: continue
		await process_frame
		var lab=game.ecology_view
		var s:Sprite2D=lab.plants.get(r.id)
		var key:String="env9_"+kind
		var source:String="res://runtime/ecology/data/"+key+".png"
		var image:Image=w.Entities.cover_image(r)
		check(s!=null and s.texture==lab.texture(key) and s.hframes==1 and s.vframes==1 and not s.region_enabled and s.visible,kind+" single actual sourced sprite")
		check(image!=null and not image.is_empty() and image.get_width()==int(manifest[key].width) and image.get_height()==int(manifest[key].height) and FileAccess.get_sha256(source).to_upper()==str(manifest[key].sha256).to_upper(),kind+" source manifest SHA and size")
		if s!=null:
			check(absf(s.scale.x-s.scale.y)<0.01 and s.position.y<0,kind+" native aspect and root retained")
		check(lab.inspect_at(p) and lab.interaction_notice.contains(w.Entities.More.LABEL[kind]),kind+" actual Chinese resource observation")
		lab.hud_canvas.visible=false
		await capture("environment049_"+kind)
		lab.hud_canvas.visible=true
	var n:int=w.resources.size()
	check(game._commit_autosave() and game.save_queue.drain(),"formal gameplay saves isolated migrated world")
	stop(); start(); await process_frame
	check(not game.autosave_suspended and game.ecology.resources.size()==n,"restart keeps same resource identities")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ENV049 ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
