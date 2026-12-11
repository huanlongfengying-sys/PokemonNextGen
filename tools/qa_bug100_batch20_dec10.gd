extends "res://tools/qa_bug100_batch19_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var berry=w.Entities.Berries
	var first:Dictionary={};var second:Dictionary={};var middle:=Vector2i(-1,-1)
	for r in w.resources.values():
		if not berry.is_plant(r) or not berry.wild_food(berry.id_of(r)) or r.environment.products.fruit<=0 or r.environment.health<45:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d;var p:Vector2i=q+d
			if w.resource_at(q)!="" or not w.walkable(q) or w.region_id(q)!=g.map_id or not berry.can_plant(w,berry.id_of(r),p):continue
			if not stand(g,q):continue
			if not berry.plant(w,berry.id_of(r),p):continue
			first=r;second=w.resources[w.resource_at(p)];middle=q;break
		if not first.is_empty():break
	check(not first.is_empty() and not second.is_empty(),"actual adjacent planted berry and ripe source")
	if not first.is_empty() and not second.is_empty():
		var soil:Dictionary=w.Entities.soil_at(w,w.pos(second.cell));soil.moisture=80;soil.fertility=100
		var hours:int=4*int(berry.rows()[berry.id_of(second)].stage_hours)
		for i in range(hours):berry.hourly(w,second,soil)
		check(second.environment.products.fruit>0,"actual soil-paid second crop")
		var x:String=berry.harvest(w,first,middle,T.PLAYER,1)
		var y:String=berry.harvest(w,second,middle,T.PLAYER,1)
		check(x!="" and y!="","both real harvests admitted")
		if x!="" and y!="":mark(94,x!=y and w.resources[x].source==first.id and w.resources[y].source==second.id,"same-minute fruit preserves distinct origin")
	w=Session.create_at_epoch("0,6",0)
	var cave:Dictionary={};var original:Dictionary={};var alternate:Dictionary={}
	for c in w.caves.values():
		w.Caves.seep(w,c)
		if not c.has("seep_source"):continue
		var mouth:Vector2i=w.pos(c.portals[0].surface)
		for q in w.water_cells.values():
			var p:Vector2i=w.pos(q)
			if w.distance(p,mouth)>16 or not w.Entities.liquid_at(w,p):continue
			var r:Dictionary=w.Entities.Basins.at(w,p)
			if r.is_empty() or r.id==c.seep_source or r.stock<2 or r.environment.water_medium!="fresh":continue
			cave=c;original=w.resources[c.seep_source];alternate=r;break
		if not cave.is_empty():break
	if cave.is_empty():print("SKIP BUG095: no qualifying natural dual-basin cave")
	else:check(true,"actual cave has two neighboring freshwater basins")
	if not cave.is_empty():
		# Controlled exhaustion; remaining basin is real generated stock.
		original.stock=0;w.minute=1440;var before:int=cave.seep_stock
		var stock:int=alternate.stock
		w.Caves.seep(w,cave)
		mark(95,int(cave.seep_stock)>before and cave.seep_source!=original.id and int(w.resources[cave.seep_source].stock)>=0,"depleted cached basin does not prevent alternate inflow")
	result()
