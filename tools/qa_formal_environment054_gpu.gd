extends "res://tools/qa_formal_environment047.gd"
func run()->void:
	if DisplayServer.get_name()=="headless":
		push_error("GPU required"); quit(2); return
	root.set_flag(Window.FLAG_NO_FOCUS,true)
	var original:=Store.new("user://nextgen_overworld_v1.json")
	var candidates:=original.candidates()
	if not candidates.is_empty():
		var isolated:=Store.new(path)
		check(isolated.commit(candidates[0].state),"copy formal save into isolated QA journal")
	start(); await process_frame
	var w=game.ecology
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/environment053_manifest.json"))
	for kind in w.Entities.Next.KINDS:
		var r:Dictionary={}
		for candidate in w.resources.values():
			if candidate.kind==kind: r=candidate; break
		check(not r.is_empty(),kind+" real entity")
		if r.is_empty(): continue
		var p:Vector2i=w.pos(r.cell); var observer:=Vector2i(-1,-1)
		for d in w.DIRS:
			if w.walkable(p+d) and w.SpatialMotion.player_clear(w,p+d,p+d):
				observer=p+d; break
		check(observer.x>=0 and game.load_map(Model.region_id(observer),observer,2),kind+" real formal region")
		if observer.x<0: continue
		await process_frame
		var lab=game.ecology_view
		var s:Sprite2D=lab.plants.get(r.id)
		var key:String="env17_"+kind
		var source:String="res://runtime/ecology/data/"+key+".png"
		check(s!=null and s.texture==lab.texture(key) and s.visible and s.is_visible_in_tree(),kind+" real visible sourced sprite")
		check(FileAccess.get_sha256(source).to_upper()==str(manifest[key].sha256).to_upper(),kind+" source hash")
		check(lab.inspect_at(p) and lab.interaction_notice.contains(w.Entities.Next.LABEL[kind]),kind+" Chinese inspection")
		if kind=="hollow":
			check(is_instance_valid(lab.cave_inspection) and lab.cave_inspection.cave_id==r.cave,"actual tree hollow cross section")
			await capture(".environment-054/gpu_hollow_inside")
			lab.close_burrow()
		lab.hud_canvas.visible=false
		await capture(".environment-054/gpu_"+kind)
		lab.hud_canvas.visible=true
	var n:int=w.resources.size()
	check(not game.autosave_suspended and game._commit_autosave() and game.save_queue.drain(),"isolated formal save")
	stop(); start(); await process_frame
	check(not game.autosave_suspended and game.ecology.resources.size()==n,"same identities after restart")
	w=game.ecology
	# Controlled starting location only; actual walking produces the footprint.
	var found:=false
	for r in w.resources.values():
		if r.kind!="sand" and r.kind!="mud": continue
		var p:Vector2i=w.pos(r.cell)
		for d in w.DIRS:
			var q:Vector2i=p+d
			if not w.walkable(q) or not w.walkable(p) or w.ground_blockers("").has(w.key(q)) or w.ground_blockers("").has(w.key(p)): continue
			var id:String=w.spawn("RATTATA",q,"MALE",false,[],true)
			if id=="": continue
			var a:Dictionary=w.animals[id]; a.size_value=0.0; a.energy=90.0
			if not w.Motor.queue_ground(w,a,p,"crawl"):
				w.animals.erase(id); continue
			for i in range(2400):
				if not a.has("rt_walk"): break
				w.Motor.advance_walk(w,a)
			if w.pos(a.cell)!=p or not r.environment.has("track"):
				w.animals.erase(id); continue
			# Move away from the imprint so the actual footprint can be seen.
			if w.Motor.queue_ground(w,a,q,"crawl"):
				for i in range(2400):
					if not a.has("rt_walk"): break
					w.Motor.advance_walk(w,a)
			var observer:Vector2i=p
			for e in w.DIRS:
				if w.walkable(p+e) and w.SpatialMotion.player_clear(w,p+e,p+e): observer=p+e; break
			check(game.load_map(Model.region_id(observer),observer,2),"actual footprint region")
			await process_frame
			var lab=game.ecology_view; lab.sync_actors(false)
			var marker:Sprite2D=lab.track_views.get(r.id)
			check(marker!=null and marker.visible and marker.texture==lab.texture("envtrack_rattata") and marker.modulate.a>0.4,"native footprint node drawn from real contact")
			lab.hud_canvas.visible=false
			await capture(".environment-054/gpu_footprint")
			lab.hud_canvas.visible=true
			w.Entities.Thermal.tick(w,a)
			lab.selected=id; lab.update_hud()
			check(lab.detail.text.contains("体温") and lab.detail.text.contains("环境"),"Chinese temperature readout")
			await capture(".environment-054/gpu_temperature")
			found=true; break
		if found: break
	check(found,"real footprint produced in isolated formal world")
	found=false
	for p0 in w.banks:
		var p:Vector2i=p0
		if w.ground_blockers("").has(w.key(p)): continue
		for d in w.DIRS:
			var id:String=w.spawn("RATICATE",p,"MALE",false,[],true)
			if id=="": continue
			var a:Dictionary=w.animals[id]; a.size_value=0.0; a.energy=95.0; a.hunger=5.0; a.thirst=5.0
			if not w.Motor.queue_dive(w,a,p+d*2):
				w.animals.erase(id); continue
			for i in range(3600):
				if w.Entities.Thermal.submerged(w,a) or not a.has("rt_space"): break
				w.Motor.advance_space(w,a)
			if not w.Entities.Thermal.submerged(w,a):
				w.animals.erase(id); continue
			var observer:=Vector2i(-1,-1)
			for e in w.DIRS:
				if w.walkable(p+e) and w.SpatialMotion.player_clear(w,p+e,p+e):
					observer=p+e; break
			if observer.x<0:
				w.animals.erase(id); continue
			check(game.load_map(Model.region_id(observer),observer,2),"actual dive map")
			await process_frame
			var lab=game.ecology_view; lab.sync_actors(false); lab.animate_actors(0.016)
			var node:Node2D=lab.actors.get(id)
			check(node!=null and node.get_node("Sprite").modulate.a<=0.4 and not w.Defense.detectable(w,observer,a),"actual submerged body translucent and concealed")
			lab.hud_canvas.visible=false
			await capture(".environment-054/gpu_underwater")
			for i in range(4800):
				if not a.has("rt_space"): break
				w.Motor.advance_space(w,a)
			lab.sync_actors(false); lab.animate_actors(0.016)
			check(not a.has("rt_space") and w.Defense.detectable(w,observer,a) and node.get_node("Sprite").modulate.a>0.4,"actual surfacing restores rendering and detection")
			await capture(".environment-054/gpu_resurface")
			lab.hud_canvas.visible=true
			found=true; break
		if found: break
	check(found,"real dive rendered in formal world")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("FORMAL_ENV054_GPU ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
