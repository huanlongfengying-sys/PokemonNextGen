extends "res://tools/qa_components24_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	if not "autosave_enabled" in g:check(false,"formal scene load");result();return
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER);bag.add("ECO_PLANK",40)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	check(craft(g,"SETTLING_TANK"),"paid tank recipe")
	var wet:=Vector2i(-1,-1);var bank:=Vector2i.ZERO;var approach:=Vector2i.ZERO;var origin:=Vector2i.ZERO
	for value in w.water_cells.values():
		var p:Vector2i=w.pos(value)
		if w.region_id(p)!=g.map_id or not w.Entities.liquid_at(w,p):continue
		for d in w.DIRS:
			var a:Vector2i=p+d
			if not B.safe_cell(w,a,"ECO_BUILD_SETTLING_TANK"):continue
			for e in w.DIRS:
				var b:Vector2i=p+e
				if e==d or not w.inside(b) or not w.walkable(b) or w.resource_at(b)!="" or not w.SpatialMotion.player_clear(w,b,b):continue
				for f in w.DIRS:
					var c:Vector2i=a+f
					if c==b or c==p or not w.inside(c) or not w.walkable(c) or not stand(g,c):continue
					wet=p;bank=a;approach=c;origin=b;break
				if wet.x>=0:break
			if wet.x>=0:break
		if wet.x>=0:break
	check(wet.x>=0,"actual shared shoreline")
	if wet.x<0:result();return
	var tank:=install(g,"SETTLING_TANK",bank,approach)
	check(not tank.is_empty(),"native construction")
	if tank.is_empty():result();return
	var id:String=w.spawn("GRIMER",origin,"FEMALE",false,[],true)
	check(id!="" and w.animals.has(id),"actual sludge-bodied resident")
	if id=="":result();return
	var a:Dictionary=w.animals[id]
	var soil:Dictionary=w.Entities.soil_at(w,origin)
	soil.moisture=100
	# Controlled intake quantity. Native physiology produces and spends its residue;
	# the actual solute input receipt is produced by Waste.deposit, not the fixture.
	w.Waste.intake(w,a,"meat",100.0)
	check(w.Waste.deposit(w,a,true) and w.AmbientTransport.amount(w,origin,"solute")>0,"native waste releases finite solute")
	w.minute+=5;w.AmbientTransport.advance(w)
	check(w.AmbientTransport.amount(w,wet,"solute")>0,"native diffusion reaches adjacent water")
	var before:int=w.ambient_energy.values().reduce(func(total,row):return total+int(row.get("solute",0)),0)
	var sink:int=w.totals.get("ambient_solute_sink",0)
	B.process_hourly(w)
	var n:int=tank.building.sediment
	check(n>0 and before-w.ambient_energy.values().reduce(func(total,row):return total+int(row.get("solute",0)),0)==n and int(w.totals.ambient_solute_sink)==sink+n,"bounded sediment capture conserves source")
	B.process_hourly(w)
	check(tank.building.sediment==n,"no duplicate settlement")
	check(clone(w)!=null,"stored sediment canonical restore")
	check(stand(g,approach) and g.building_action(tank,"flush_sediment"),"formal flush action")
	check(tank.building.sediment==0 and int(w.totals.ambient_solute_sink)==sink and w.ambient_energy.values().reduce(func(total,row):return total+int(row.get("solute",0)),0)==before,"flush conserves actual solute ledger")
	check(not B.operate(w,g.player_survival,tank,g.cell,"flush_sediment"),"no duplicate flush")
	check(clone(w)!=null,"flushed sediment canonical restore")
	result()
