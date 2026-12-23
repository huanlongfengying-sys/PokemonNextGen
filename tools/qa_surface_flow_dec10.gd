extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const F=preload("res://runtime/ecology/ecology_surface_flow.gd")
func volume(w)->int:
	var n:=0
	for r in w.Entities.Basins.rows(w):n+=int(r.stock)
	return n
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	check(H.enabled(w),"fresh formal heightfield")
	check(F.transfer_amount(8,2,20,10,4,20)==4 and F.transfer_amount(8,2,10,20,4,20)==0 and F.transfer_amount(2,19,20,10,4,20)==1,"same bounded head transfer primitive")
	check(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"original water ledger")
	var start:=volume(w);var moved:=0;var nonuniform:=false
	for r in w.Entities.Basins.rows(w):
		var before:Array=F.prepare(r).duplicate()
		var n:=F.basin_step(w,r)
		moved+=n
		if n>0 and r.environment.surface_allocation.units!=before:nonuniform=true
		check(F.valid_allocation(w,r),"valid water partition "+r.id)
	check(moved>0 and nonuniform and volume(w)==start,"real cell-to-cell flow without creation or loss")
	print("WATER_FLOW units=",moved," total=",start)
	var N=w.Entities.Next
	var p:=Vector2i(-1,-1);var q:=Vector2i(-1,-1);var basin:Dictionary={}
	for v in w.water_cells.values():
		var a:Vector2i=w.pos(v)
		if not w.Entities.liquid_at(w,a):continue
		var b:Dictionary=w.Entities.Basins.at(w,a)
		if F.amount(w,b,a)<4.0:continue
		for d:Vector2i in w.DIRS:
			var c:=a+d
			if not N.basic_site(w,c) or H.height(w,c)<H.height(w,a) or not w.DIRS.all(func(e):return e==-d or not w.water_cells.has(w.key(c+e))):continue
			p=a;q=c;basin=b;break
		if q.x>=0:break
	check(q.x>=0,"actual downhill shoreline contact site")
	if q.x<0:result();return
	var lava:Dictionary=N.insert(w,"lava",q,"",4)
	w._rebuild_geometry()
	var local:=F.amount(w,basin,p)
	var stone:int=lava.environment.products.stone
	var heat:int=w.totals.get("ambient_heat_input",0)
	F.parcel_step(w,lava)
	check(lava.stock==0 and lava.environment.health==0 and lava.environment.products.stone==stone+4,"lava contact cools into finite stone")
	check(volume(w)==start-4 and is_equal_approx(F.amount(w,basin,p),local-4.0),"only touching water cell pays evaporation")
	check(w.totals.get("water_evaporated_by_heat",0)==4 and w.totals.get("ambient_heat_input",0)==heat+32,"water loss and heat receipts")
	check(w.events.back().kind=="surface_phase_change","steam uses existing event path")
	check(F.valid_allocation(w,basin) and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"global water and per-cell partition conserve")
	check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"lava conversion conserves existing resource ledger")
	T.register(w,T.PLAYER,10)
	var needs:Dictionary=g.Survival.fresh();needs.energy=100.0
	var item:String=g.Survival.material_item(w,lava)
	var old:int=T.bag(w,T.PLAYER).quantity(item)
	var got:Dictionary=g.Survival.gather(w,needs,lava,q,false)
	check(got.ok and got.amount==4 and T.bag(w,T.PLAYER).quantity(item)==old+4 and lava.environment.products.stone==0,"cooled product actually gathered through same inventory")
	var place:=Vector2i(-1,-1)
	for y in range(4,w.map_height-4):
		for x in range(4,w.map_width-4):
			var at:=Vector2i(x,y)
			if not N.basic_site(w,at) or w.DIRS.any(func(d):return w.water_cells.has(w.key(at+d))):continue
			if w.DIRS.any(func(d):return F.dry_cell(w,at+d) and H.height(w,at+d)<H.height(w,at)):
				place=at;break
		if place.x>=0:break
	check(place.x>=0,"natural downhill dry site")
	if place.x>=0:
		var hot:Dictionary=N.insert(w,"lava",place,"",12)
		w._rebuild_geometry()
		var old_height:=H.height(w,place)
		var did:=F.parcel_step(w,hot)
		var down_stock:=0
		for d:Vector2i in w.DIRS:
			var dest:=place+d;var row:Dictionary=w.resources.get(w.resource_at(dest),{})
			if row.get("kind")=="lava" and H.height(w,dest)<old_height:down_stock+=int(row.stock)
		check(did and down_stock>0 and hot.stock+down_stock==12 and hot.stock<12,"finite lava transfers part of its stock downhill")
		check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"moved parcel remains canonical")
	var spill_from:=Vector2i(-1,-1);var spill_to:=Vector2i(-1,-1);var spill_basin:Dictionary={}
	for v in w.water_cells.values():
		var source:Vector2i=w.pos(v);var row:Dictionary=w.Entities.Basins.at(w,source)
		if row.is_empty() or row.environment.get("water_medium")=="marine" or not w.Entities.liquid_at(w,source):continue
		for d:Vector2i in w.DIRS:
			var dest:=source+d
			if F.dry_cell(w,dest) and F.head(w,row,source)>float(H.height(w,dest))+2.0:
				spill_from=source;spill_to=dest;spill_basin=row;break
		if spill_from.x>=0:break
	check(spill_from.x>=0,"naturally available water head above dry shore")
	if spill_from.x>=0:
		var water_stock:=volume(w);var amount_before:=F.amount(w,spill_basin,spill_from)
		var n:=F.spill(w,spill_basin,spill_from,spill_to)
		var puddle:Dictionary=w.resources.get(w.resource_at(spill_to),{})
		check(n>0 and puddle.get("kind")=="puddle" and puddle.stock==n and volume(w)==water_stock-n and is_equal_approx(F.amount(w,spill_basin,spill_from),amount_before-n),"real overflow creates finite wet ground from exact source cell")
		check(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells) and N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"both overflow ledgers conserve")
	check(not w.totals.get("surface_erosion_work",{}).is_empty(),"downhill transfer pays riverbed erosion work")
	# Materialize the accumulated work fixture without altering water or
	# raising terrain. The actual hourly entry paid the initial work above.
	var erosion_point:=Vector2i(-1,-1)
	for k in w.totals.get("surface_erosion_work",{}):
		var pos:=Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
		var resource:Dictionary=w.resources.get(w.resource_at(pos),{})
		if (resource.is_empty() or resource.kind=="water") and H.height(w,pos)>=H.STEP and pos.x>=3 and pos.y>=3 and pos.x<w.map_width-3 and pos.y<w.map_height-3 and not w.Caves.near_portal(w,pos,2) and not w.animals.values().any(func(a):return w.visible_body(a) and w.distance(w.pos(a.cell),pos)<=1):
			erosion_point=pos;break
	check(erosion_point.x>=0,"available exposed erodible riverbed")
	if erosion_point.x>=0:
		var old_height:=H.height(w,erosion_point)
		var original_graph=w.ground_path;var original_base:PackedByteArray=H.base_grid(w).duplicate()
		var original_banks:Array=w.banks.duplicate();var original_routes:Dictionary=w.journey_paths.duplicate(true)
		H.erosion_work(w,erosion_point,H.EROSION_WORK-int(w.totals.surface_erosion_work[w.key(erosion_point)]))
		var changes:int=H.commit_erosion(w)
		print("EROSION_DIAG ",changes," before=",old_height," after=",H.height(w,erosion_point)," local=",w.height_geometry_cells," valid=",H.valid_edits(w,w.totals)," edits=",w.totals.get("surface_height_edits",{})," sediment=",w.totals.get("surface_sediment",0)," raised=",w.totals.get("surface_sediment_raised",0)," converted=",w.totals.get("habitat053_sediment_converted",0))
		check(changes>0 and H.height(w,erosion_point)==old_height-H.STEP and H.valid_edits(w,w.totals),"paid erosion lowers authoritative height and stores sediment")
		check(w.ground_path.heights[erosion_point.y*w.map_width+erosion_point.x]==H.height(w,erosion_point),"path cost height cache updates")
		check(w.height_geometry_cells==changes and w.ground_path==original_graph and H.base_grid(w)==original_base and w.ground_path.heights==H.grid(w) and w.banks==original_banks and w.journey_paths==original_routes,"local height update retains immutable terrain, graph and routes")
	var water_before:=volume(w)
	var height_before:PackedByteArray=H.grid(w)
	var saved:Dictionary=g.snapshot()
	check(w.AmbientTransport.valid(w,saved.ecology.get("ambient_energy",{}),saved.ecology.totals,saved.ecology.soil,saved.ecology.water_cells,true,saved.ecology.get("ambient_minute",-1),saved.ecology.minute,saved.ecology.events,saved.ecology.resources,saved.ecology.caves),"heat receipt survives strict native validation")
	var restored:bool=g.apply_snapshot(saved)
	check(restored,"canonical snapshot restores after actual fluid transfers")
	w=g.ecology
	check(restored and volume(w)==water_before and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"restored fluid ledger is exact")
	check(restored and H.grid(w)==height_before and H.valid_edits(w,w.totals),"eroded terrain survives restore")
	root.remove_child(g);g.free();result()
