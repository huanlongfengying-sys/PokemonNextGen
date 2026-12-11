extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	check(w.initialized and H.enabled(w) and w.totals.get(H.LANDFORMS,false),"actual formal map uses new landforms")
	if not w.initialized or not H.enabled(w):result();return
	var grid:PackedByteArray=H.grid(w)
	var mountains:=0;var mouths:=0;var unsupported:=0;var high_water:=0;var high_plant:=0
	var cave_point:=Vector2i(-1,-1)
	for c in w.caves.values():
		if c.kind!="mountain":continue
		mountains+=1
		for e in c.portals:
			if e.get("aquatic",false):continue
			mouths+=1
			var p:Vector2i=w.pos(e.surface)
			if not H.mountain_face(w,p) or not w.walkable(p) or w.water_cells.has(w.key(p)):unsupported+=1
			elif cave_point.x<0:cave_point=p
	check(mountains>0 and mouths>0 and unsupported==0,"every generated land cave mouth has continuous measured mountain backing")
	var tree_height:=0;var tree_count:=0;var rock_height:=0;var rock_count:=0
	for r in w.resources.values():
		var p:Vector2i=w.pos(r.cell)
		if r.kind=="tree":tree_count+=1;tree_height+=H.height(w,p)
		if r.kind=="rock":rock_count+=1;rock_height+=H.height(w,p)
		if r.kind in ["tree","flower","grass","shrub"] and H.rocky(w,p):high_plant+=1
	for v in w.water_cells.values():
		if H.rocky(w,w.pos(v)):high_water+=1
	print("NATURAL_MAP ",{"mountains":mountains,"mouths":mouths,"unsupported":unsupported,"trees":tree_count,"rocks":rock_count,"tree_mean":float(tree_height)/maxi(1,tree_count),"rock_mean":float(rock_height)/maxi(1,rock_count),"water_cells":w.water_cells.size(),"high_water":high_water,"high_plant":high_plant})
	check(tree_count>100 and rock_count>0 and float(rock_height)/maxi(1,rock_count)>float(tree_height)/maxi(1,tree_count),"rocks favor higher land than trees")
	check(high_water==0 and high_plant==0,"ponds and ordinary vegetation avoid bare mountain tops")
	check(w.totals.get("regional_habitats049",false),"natural regional habitat layer installed")
	for kind in ["log","ore","fungus","moss","vine","reed","spring","litter","humus","bamboo","roots","floating","hollow"]:
		var sites:Array=w.resource_kind_index.get(kind,[])
		var outside:=0
		for id in sites:
			var p:Vector2i=w.pos(w.resources[id].cell)
			if p.x>=64 or p.y>=48:outside+=1
		check(outside>0,"regional resource outside legacy core: "+kind)
	check(w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil) and w.Entities.Next.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"host dependencies and resource ledgers conserve")
	check(H.valid_edits(w,w.totals) and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"initial terrain and water ledgers")
	if cave_point.x>=0:
		var bank:=cave_point+Vector2i.DOWN
		check(stand(g,bank),"camera positioned at real mountain cave")
		await process_frame
		g.camera.reset_smoothing();await process_frame
		g.ecology_view.refresh_sections();g.ecology_view.make_cave_entrances()
		var layer:TileMapLayer=g.ecology_view.get_node("Terrain")
		var rock_cells:=0
		for p in layer.get_used_cells():
			if layer.get_cell_source_id(p)==1:rock_cells+=1
		check(rock_cells>0 and not g.ecology_view.cave_entrances.is_empty(),"actual visible rocky mountain top and donor cave mouth")
		var tint:Color=g.climate_ambient.color;g.climate_ambient.color=Color.WHITE
		await capture("natural_generation_dec10_cave")
		g.climate_ambient.color=tint
	var saved:Dictionary=g.snapshot()
	var restored:bool=g.apply_snapshot(saved)
	check(restored,"native snapshot restores new generation")
	if restored:
		w=g.ecology
		check(H.grid(w)==grid,"same seed and version preserve exact mountain height")
		check(w.water_cells==saved.ecology.water_cells,"natural separate watersheds not reshaped on restore")
		check(w.caves.values().all(func(c):return c.kind!="mountain" or c.portals.all(func(e):return e.get("aquatic",false) or H.mountain_face(w,w.pos(e.surface)))),"restored mountain mouths retain genuine backing")
	root.remove_child(g);g.free();result()
