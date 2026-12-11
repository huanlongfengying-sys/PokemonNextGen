extends "res://tools/qa_building_components_dec10.gd"
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_STONE","ECO_RAW_METAL","ECO_WOOD","ECO_CORD","ECO_CANTEEN_FULL"]:bag.add(id,40)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for recipe in ["build_tank","build_pipe","build_barrel"]:
		g.player_survival.energy=100.0
		check(E.complete(w,g.player_equipment,g.player_survival,recipe).ok,"paid "+recipe)
	var p:=site(g)
	check(p.x>=0,"native clear site")
	if p.x<0:result();return
	var tank:=install(g,"TANK",p,p+Vector2i.DOWN)
	var pipe:=install(g,"PIPE",p+Vector2i.RIGHT,p+Vector2i(1,1))
	var barrel:=install(g,"BARREL",p+Vector2i(2,0),p+Vector2i(2,1))
	check(not tank.is_empty() and not pipe.is_empty() and not barrel.is_empty(),"connected physical construction")
	if tank.is_empty() or pipe.is_empty() or barrel.is_empty():result();return
	check(stand(g,p+Vector2i.DOWN),"stand beside tank")
	for i in range(8):
		check(B.operate(w,g.player_survival,tank,g.cell,"water_store"),"finite water deposit")
	check(tank.building.water==40 and barrel.building.water==0,"initial pressure difference")
	check(B.hydraulic_distance(w,tank,barrel)==2,"actual path resistance")
	var s:Dictionary=w.snapshot()
	var ledger:=Macro.Ledger.new(s,Macro.Atlas.ANCHOR)
	B.flow_hourly(ledger)
	B.flow_hourly(w)
	check(tank.building.water==37 and barrel.building.water==3,"bounded hourly flow not teleport")
	check(s.resources[tank.id].building.water==tank.building.water and s.resources[barrel.id].building.water==barrel.building.water,"near and remote same flux")
	check(B.network_water(w,tank)==40 and B.network_water(ledger,s.resources[barrel.id])==40,"conserved total native and dormant")
	for i in range(20):B.flow_hourly(w)
	check(tank.building.water==32 and barrel.building.water==8,"stable pressure equilibrium")
	check(is_equal_approx(B.water_head(w,tank),B.water_head(w,barrel)),"equal head at equilibrium")
	check(stand(g,p+Vector2i(1,1)) and B.operate(w,g.player_survival,pipe,g.cell,"pack"),"physically disconnect pipe")
	check(stand(g,p+Vector2i.DOWN) and B.operate(w,g.player_survival,tank,g.cell,"water_store"),"new pressure difference")
	B.flow_hourly(w)
	check(tank.building.water==37 and barrel.building.water==8 and B.network_water(w,barrel)==8,"disconnected reservoirs cannot exchange")
	check(clone(w)!=null,"canonical restore after pressure settlement")
	# Find an actual height difference in the existing region, not a synthetic elevation.
	var high:=Vector2i(-1,-1);var low:=Vector2i(-1,-1);var hs:=Vector2i.ZERO;var ls:=Vector2i.ZERO
	for y in range(3,w.map_height-3):
		for x in range(3,w.map_width-3):
			var c:=Vector2i(x,y)
			if w.region_id(c)!=g.map_id:continue
			for d in w.DIRS:
				var n:Vector2i=c+d
				if w.region_id(n)!=g.map_id or w.Entities.Heightfield.height(w,c)-w.Entities.Heightfield.height(w,n)!=8:continue
				if not B.safe_cell(w,c,"ECO_BUILD_TANK") or not B.safe_cell(w,n,"ECO_BUILD_TANK"):continue
				for side in [Vector2i(-d.y,d.x),Vector2i(d.y,-d.x)]:
					if not stand(g,c+side) or not stand(g,n+side):continue
					high=c;low=n;hs=c+side;ls=n+side;break
				if high.x>=0:break
			if high.x>=0:break
		if high.x>=0:break
	check(high.x>=0,"actual terrain slope for hydraulic test")
	if high.x>=0:
		for i in range(2):
			g.player_survival.energy=100.0;check(E.complete(w,g.player_equipment,g.player_survival,"build_tank").ok,"paid slope tank")
		var top:=install(g,"TANK",high,hs);var bottom:=install(g,"TANK",low,ls)
		check(not top.is_empty() and not bottom.is_empty(),"real uphill and downhill tanks placed")
		if not top.is_empty() and not bottom.is_empty():
			check(stand(g,hs),"uphill access")
			for i in range(4):check(B.operate(w,g.player_survival,top,g.cell,"water_store"),"paid uphill water")
			check(stand(g,ls),"downhill access")
			for i in range(4):check(B.operate(w,g.player_survival,bottom,g.cell,"water_store"),"paid downhill water")
			check(top.building.water==20 and bottom.building.water==20 and is_equal_approx(B.water_head(w,top)-B.water_head(w,bottom),0.25),"equal fill still has gravity head")
			var rs:Dictionary=w.snapshot();var far:=Macro.Ledger.new(rs,Macro.Atlas.ANCHOR)
			B.flow_hourly(w);B.flow_hourly(far)
			check(top.building.water==14 and bottom.building.water==26 and B.network_water(w,top)==40,"gravity drives finite downhill flow")
			check(far.resources[top.id].building.water==14 and far.resources[bottom.id].building.water==26,"same gravity settlement in remote region")
			for i in range(20):B.flow_hourly(w)
			check(top.building.water==0 and bottom.building.water==40,"empty uphill tank cannot create water")
			check(clone(w)!=null,"canonical restore with actual terrain pressure")
	root.remove_child(g);g.free();result()
