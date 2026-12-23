extends "res://tools/qa_cave_expeditions_dec13.gd"
## Real surface-mountain portal presentation. One formal in-memory scene.
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var sites:Dictionary={}
	for c in w.caves.values():
		var m:String=X.mode(c)
		if m in ["dynamax","adventure"] and not sites.has(m):sites[m]=c
	check(sites.has("dynamax") and sites.has("adventure"),"real Kanto mountain raid portals exist")
	if sites.size()<2:root.remove_child(g);g.free();result();return
	for m in ["dynamax","adventure"]:
		var c:Dictionary=sites[m]
		var surface:Vector2i=w.pos(c.portals[0].surface)
		check(stand(g,surface),m+" player approaches actual native surface portal")
		check(g.orbit_set_pose(0.0,1.0),m+" native camera faces mountain entrance")
		g.orbit_center();g.camera.force_update_scroll();await process_frame
		g.ecology_view.refresh_sections();g.ecology_view.make_cave_entrances();g.sync_native_orbit_depth()
		var id:String=c.id+":0"
		var sprite=g.ecology_view.cave_entrances.get(id)
		check(is_instance_valid(sprite) and sprite.visible,m+" original entrance art visible in actual viewport")
		if not is_instance_valid(sprite):continue
		var col:=g.ecology_view.raid_columns.get(id) as Sprite2D
		var glow:=sprite.get_node_or_null("RaidGroundGlow") as PointLight2D
		check(is_instance_valid(col) and col.visible and col.texture!=null,m+" local donor-art light column follows the actual rock mouth")
		check(is_instance_valid(glow) and glow.enabled and glow.texture!=null,m+" bounded native ground lighting enabled only in the visible viewport")
		if is_instance_valid(col):
			check(col.texture.get_size()==Vector2(540,240) and col.material is ShaderMaterial,m+" original imported beam artwork and GPU hue filter preserved")
		if m=="dynamax":
			await capture("cave_raid_beam_dec13")
			if DisplayServer.get_name()!="headless":
				var rect:Rect2=col.get_global_transform_with_canvas()*col.get_rect()
				var center:Vector2i=Vector2i(rect.position+Vector2(rect.size.x*0.5,rect.size.y*0.32))
				var pic:Image=root.get_texture().get_image()
				var beam_color:Color=pic.get_pixelv(center)
				var background:Color=pic.get_pixelv(center+Vector2i(70,0))
				check(beam_color.r>background.r+0.12 and beam_color.b>background.b+0.07,"GPU actual pixel shows bright Magenta beam over darker mountain")
		check(not c.has("expedition") or not c.expedition.get("rewarded",false),m+" rendering neither creates exploration nor consumes resources")
	print("CAVE_RAID_BEAM ",count-failed,"/",count)
	root.remove_child(g);g.free();result()
