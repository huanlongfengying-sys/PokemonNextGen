extends "res://tools/qa_cave_expeditions_dec13.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var c:Dictionary={};var here:=Vector2i.ZERO;var target:=Vector2i.ZERO
	for site in w.caves.values():
		if X.mode(site)=="" or not site.get("mountain_expansion_v2",false):continue
		var distances:Dictionary=X.search(site)
		for k in distances:
			if distances[k]<2 or distances[k]>4:continue
			var p:Vector2i=w.Caves.point(k)
			for d in w.Caves.DIRS:
				if w.Caves.wall_contact(site,a,p,p+d):here=p;target=p+d;c=site;break
			if not c.is_empty():break
		if not c.is_empty():break
	check(not c.is_empty(),"real accessible solid cave wall")
	if c.is_empty():root.remove_child(g);g.free();result();return
	var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
	for id in {"ECO_PLANK":2,"ECO_RAW_METAL":10,"ECO_STONE":2}:bag.add(id,{"ECO_PLANK":2,"ECO_RAW_METAL":10,"ECO_STONE":2}[id])
	w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
	var e=w.HumanNPC.E
	check(e.complete(w,a.human_equipment,a,"metal_hammer").ok and e.equip(w,a.human_equipment,"ECO_METAL_HAMMER"),"real material crafting and native equipment")
	check(stand(g,w.pos(c.portals[0].surface)) and g.mountain_portal(),"native portal entry")
	if not a.has("underground"):root.remove_child(g);g.free();result();return
	check(travel(g,c,here),"paid player walk to untouched wall")
	var facing:int={Vector2i.DOWN:2,Vector2i.LEFT:4,Vector2i.RIGHT:6,Vector2i.UP:8}[target-here]
	a.direction=facing;g.direction=facing
	a.energy=95.0;g.native_avatar.publish(g)
	var cid:String=c.id;var generated:int=c.mineral_generated;var wear:int=a.human_equipment.wear.ECO_METAL_HAMMER
	check(w.Caves.excavate(w,a,c.id,target+Vector2i(3,3))==false,"no remote excavation")
	g.player_interact()
	check(c.dig.get("work",0)==10 and a.energy<95.0 and a.human_equipment.wear.ECO_METAL_HAMMER==wear-1,"actual E input starts existing paid rock job")
	g.player_interact()
	check(c.dig.get("work",0)==10 and a.human_equipment.wear.ECO_METAL_HAMMER==wear-1,"same-minute input cannot duplicate labor")
	check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"partial human mining job native JSON restore")
	w=g.ecology;a=g.native_avatar.body(g);c=w.caves[cid]
	check(c.dig.get("work",0)==10 and a.human_equipment.wear.ECO_METAL_HAMMER==wear-1,"same job and equipment wear retained")
	for i in range(2):
		w.minute+=5;a.direction=facing;g.direction=facing;g.native_avatar.publish(g);g.player_interact()
	check(c.dig.is_empty() and c.tiles.has(w.Caves.key(target)) and c.mineral_generated==generated+w.Caves.ROCK_UNITS and c.tiles[w.Caves.key(target)].mineral==w.Caves.ROCK_UNITS,"three legitimate tool slices open original cave floor and 24 mineral units")
	check(a.human_equipment.wear.ECO_METAL_HAMMER==wear-3 and w.recent_events("cave_tool_excavation").size()==3,"exact tool wear and paid work receipts")
	check(travel(g,c,target) and w.pos(a.underground.cell)==target and c.tiles[w.Caves.key(target)].mineral<w.Caves.ROCK_UNITS,"real newly mined floor accessible and native mineral pickup")
	check(g.apply_snapshot(JSON.parse_string(JSON.stringify(g.snapshot()))),"new floor mineral conservation and native actor reload")
	w=g.ecology;c=w.caves[cid]
	check(c.mineral_generated==generated+w.Caves.ROCK_UNITS and c.tiles.has(w.Caves.key(target)),"actual excavated geography persists")
	root.remove_child(g);g.free();result()
