extends "res://tools/qa_formal_environment039.gd"
func run()->void:
	start(); await process_frame
	var w=game.ecology
	var p:=Vector2i(12,12)
	while not w.walkable(p): p.x+=1
	check(game.load_map(Model.region_id(p),p,2),"actual forest loads")
	await process_frame
	var lab=game.ecology_view
	var grass:Dictionary={}; var shrub:Dictionary={}
	for r in w.resources.values():
		if not lab.plants.has(r.id): continue
		if r.kind=="grass" and grass.is_empty(): grass=r
		if r.kind=="shrub" and shrub.is_empty(): shrub=r
	check(not grass.is_empty() and not shrub.is_empty(),"actual grass and shrub sprites available")
	var mismatch:int=0
	var first:Dictionary={}
	for r in [grass,shrub]:
		if r.is_empty(): continue
		var s:Sprite2D=lab.plants[r.id]
		for q in [0.85,1.5,2.0]:
			r.environment.size=q; r.capacity=w.Entities.capacity(r); r.stock=r.capacity
			for trample in [0,60]:
				r.environment.trampled=trample
				lab.configure_entity(r,s,s.get_parent())
				var rect:Vector2=s.texture.get_size()*s.scale
				for a0 in w.animals.values():
					for scale_q in [0.0,0.5,1.0]:
						var a:Dictionary=a0.duplicate(true); a.size_value=scale_q
						var body:Vector3=w.SpatialMotion.projection_body(a)
						if w.Habitat.fits_cover(a,r) and (body.x>rect.x+0.01 or body.y>rect.y+0.01):
							mismatch+=1
							if first.is_empty(): first={"kind":r.kind,"plant_size":q,"trample":trample,"species":a.species_id,"body":Vector2(body.x,body.y),"sprite":rect}
	check(mismatch==0,"no approved hiding body larger than entire rendered sprite")
	print("COVER_MISMATCH ",mismatch," example=",first)
	var admitted:=0; var rejected:=0
	for r in [grass,shrub]:
		if r.is_empty(): continue
		r.environment.size=1.5; r.environment.trampled=0
		r.capacity=w.Entities.capacity(r); r.stock=r.capacity
		for a0 in w.animals.values():
			for q in [0.0,0.5,1.0]:
				var a:Dictionary=a0.duplicate(true); a.size_value=q
				var body:Vector3=w.SpatialMotion.projection_body(a)
				if w.Habitat.fits_cover(a,r):
					admitted+=1
					if w.Entities.cover_fraction(r,Vector2(body.x,body.y))<0.60: rejected+=1
	check(admitted>0 and rejected==0,"real opaque cover still admits eligible small bodies")
	if not shrub.is_empty():
		var s:Sprite2D=lab.plants[shrub.id]
		shrub.environment.size=1.4; shrub.capacity=w.Entities.capacity(shrub); shrub.stock=shrub.capacity
		shrub.environment.trampled=0; shrub.environment.variant=0; shrub.environment.age=1440
		var images:Dictionary={}
		for stock in [0,1,4,7]:
			shrub.environment.products.fruit=stock
			lab.configure_entity(shrub,s,s.get_parent())
			images[hash(s.texture.get_image().get_data())]=true
		check(images.size()==4,"four real rendered fruit stock variants")
	var c:Dictionary=w.caves[w.Caves.MOUNTAIN_ID]
	var mouth:Vector2i=w.pos(c.portals[0].surface)
	check(game.load_map(Model.region_id(mouth),mouth,2),"mountain mouth loads")
	await process_frame
	lab=game.ecology_view
	var marker:String=c.id+":0"
	check(lab.cave_entrances.has(marker),"actual portal sprite exists")
	if lab.cave_entrances.has(marker):
		var sprite:Sprite2D=lab.cave_entrances[marker]
		var before:=sprite.modulate
		c.portals[0].open=false
		lab.make_cave_entrances()
		check(sprite.modulate!=before,"existing cave entrance updates when portal closes")
		c.portals[0].open=true
		lab.make_cave_entrances()
		check(sprite.modulate==before,"reopening restores entrance display")
		var old:Dictionary=c.portals.pop_back()
		var removed:String=c.id+":"+str(c.portals.size())
		lab.make_cave_entrances()
		check(not lab.cave_entrances.has(removed),"removed portal cannot leave stale sprite")
		c.portals.append(old)
		lab.make_cave_entrances()
	var ridge_count:=0
	var ridge_ok:=true
	for r in w.resources.values():
		if not r.get("environment",{}).has("ridge_tile"): continue
		ridge_count+=1
		if w.walkable(w.pos(r.cell)) or not w.Entities.art(r).begins_with("env4_ridge_"): ridge_ok=false
	check(ridge_count>=4 and ridge_ok,"native ridge is backed by actual nonwalkable rock cells")
	print("RIDGE_CELLS ",ridge_count)
	var home:Dictionary={}
	for cave in w.caves.values():
		if cave.kind=="burrow": home=cave; break
	var hud_panel:Control=lab.hud.get_parent().get_parent()
	lab.inspect_burrow(home)
	await process_frame
	check(not hud_panel.visible and is_instance_valid(lab.cave_inspection_panel) and lab.cave_inspection_panel.visible,"burrow inspection replaces rather than overlaps HUD")
	lab.close_burrow()
	check(hud_panel.visible and not is_instance_valid(lab.cave_inspection_panel),"closing burrow restores HUD")
	print("ENV043_VISUAL_EDGES ",checks," failed=",failures)
	stop()
	quit(1 if not failures.is_empty() else 0)
