extends "res://tools/qa_formal_buildings_dec09.gd"
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const F=preload("res://runtime/ecology/ecology_surface_flow.gd")
func sum_stock(w,kind:String)->int:
	var n:=0
	for id in w.resource_kind_index.get(kind,[]):n+=int(w.resources[id].stock)
	return n
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var N=w.Entities.Next
	check(w.initialized and w.totals.get("natural_entities_dec10",false),"fresh formal generation includes late nature")
	if not w.initialized:result();return
	print("LATE_COUNTS ",{"rubble":sum_stock(w,"rubble"),"quicksand":sum_stock(w,"quicksand"),"driftwood":sum_stock(w,"driftwood"),"boulders":w.resources.values().filter(func(r):return r.kind=="rock" and r.environment.size==2.0).size()})
	check(not w.resource_kind_index.get("rubble",[]).is_empty(),"real natural rubble")
	check(not w.resource_kind_index.get("quicksand",[]).is_empty(),"real natural low wet sand")
	check(w.resources.values().any(func(r):return r.kind=="rock" and r.environment.size==2.0 and w.Entities.solid(r) and w.Entities.art(r)=="env17_boulder"),"large rock uses native solid and donor art")
	for art in ["env17_boulder","env17_rubble","env17_quicksand","env17_vent","env17_driftwood","env17_sediment","env17_ice","env9_hot_spring"]:
		check(g.ecology_view.texture(art)!=null,"local source art "+art)
	check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"fresh shared ledger")
	T.register(w,T.PLAYER,10)
	var needs:Dictionary=g.Survival.fresh()
	var rows:Array=w.resource_kind_index.get("rubble",[])
	if not rows.is_empty():
		var r:Dictionary=w.resources[rows[0]];var item:String=g.Survival.material_item(w,r)
		var stock:int=r.stock;var before:int=T.bag(w,T.PLAYER).quantity(item)
		var done:Dictionary=g.Survival.gather(w,needs,r,w.pos(r.cell),false)
		check(done.ok and done.amount==stock and r.stock==0 and T.bag(w,T.PLAYER).quantity(item)==before+stock,"rubble pays actual stone inventory")
		check(not g.Survival.gather(w,needs,r,w.pos(r.cell),false).ok,"cannot gather depleted rubble twice")
	var p:=site(g)
	check(p.x>=0,"clear contact and vent fixture")
	if p.x<0:result();return
	check(stand(g,p+Vector2i.DOWN) and g.activate_native_avatar(),"native player body")
	g.input_enabled=true
	var a:Dictionary=g.player_native_actor()
	a.energy=100.0;a.cleanliness=100.0
	var wet:Dictionary=N.insert(w,"quicksand",p)
	var sand:Dictionary=w.Entities.soil_at(w,p);sand.moisture=80
	w._rebuild_geometry();g.native_avatar.publish(g)
	check(finish_step(g,8) and g.cell==p and a.energy<99.0 and a.cleanliness<=96.0 and N.speed_factor(w,a)==0.25,"native ground contact pays wet sand resistance")
	sand.moisture=35
	check(N.speed_factor(w,a)==0.82,"same sand dries and becomes ordinary traversable ground")
	var vent:Dictionary=N.insert(w,"vent",p+Vector2i.RIGHT,"",4)
	var heat:int=w.totals.get("ambient_heat_input",0)
	check(N.emit_vent(w,vent) and vent.stock==2 and int(w.totals.ambient_heat_input)==heat+24 and w.AmbientTransport.node_amount(w,w.AmbientTransport.air_key(w,w.pos(vent.cell)),"heat")==24,"finite vent injects heat into existing transport")
	var puddle:Dictionary=N.insert(w,"puddle",p+Vector2i(2,0),"",8)
	var old:Dictionary=w.get_meta("climate_day_cache",{}).duplicate(true)
	var cold:Dictionary=w.Entities.Climate.daily(w).duplicate(true);cold.temperature=-20.0
	w.set_meta("climate_day_cache",cold)
	check(N.frozen_puddle(w,puddle) and not F.parcel_step(w,puddle) and puddle.stock==8,"ice retains original frozen water stock")
	w.set_meta("climate_day_cache",old)
	check(not N.frozen_puddle(w,puddle),"same inventory thaws without generating water")
	var spring_ids:Array=w.resource_kind_index.get("spring",[])
	check(not spring_ids.is_empty(),"existing spring available")
	if not spring_ids.is_empty():
		var spring:Dictionary=w.resources[spring_ids[0]]
		spring.environment.variant=1
		var q:Vector2i=w.pos(spring.cell)
		check(stand(g,q),"native actor reaches spring")
		a.hunger=5.0;a.thirst=5.0;a.energy=60.0;a.cleanliness=40.0;a.stress=40.0
		var stock:int=spring.stock
		check(w.Entities.More.work(w,a,spring,"rest") and spring.stock==stock-1 and a.cleanliness==46.0 and a.stress==36.0 and w.Entities.Thermal.ambient(w,a)>=38.0,"hot spring bath pays real spring stock and warms body")
	# Find a naturally descending wet edge; controlled finite wood stock is
	# debited from an existing log, then moved by the real basin head.
	var found:=false
	for v in w.water_cells.values():
		var q:Vector2i=w.pos(v)
		if w.resource_at(q)!="" or not w.Entities.liquid_at(w,q):continue
		var basin:Dictionary=w.Entities.Basins.at(w,q)
		if basin.is_empty():continue
		var d:=F.downhill(w,basin,q)
		if d==Vector2i.ZERO or w.resource_at(q+d)!="":continue
		var logs:Array=w.resource_kind_index.get("log",[])
		if logs.is_empty():break
		var log_row:Dictionary=w.resources[logs[0]]
		if log_row.stock<4:break
		log_row.stock-=4;w.Entities.More.log_flow(w,"log","converted",4)
		var wood:Dictionary=N.insert(w,"driftwood",q,"",4)
		var total:=sum_stock(w,"driftwood")
		check(N.drift(w,wood) and wood.stock==0 and w.resources[w.resource_at(q+d)].stock==4 and sum_stock(w,"driftwood")==total,"water head actually moves finite floating wood")
		found=true;break
	check(found,"natural water-flow fixture exists")
	# Commit real terrain erosion at a site with an exposed neighbouring
	# bank; only the paid sediment may become a gatherable deposit.
	var erosion:=Vector2i(-1,-1)
	for y in range(4,w.map_height-4):
		for x in range(4,w.map_width-4):
			var q:=Vector2i(x,y)
			if not N.basic_site(w,q) or H.height(w,q)<H.STEP or w.animals.values().any(func(b):return w.visible_body(b) and w.distance(w.pos(b.cell),q)<=1):continue
			if w.DIRS.any(func(d):return N.basic_site(w,q+d) and H.height(w,q+d)<=H.height(w,q)):erosion=q;break
		if erosion.x>=0:break
	check(erosion.x>=0,"exposed erodible bank fixture")
	if erosion.x>=0:
		var old_height:=H.height(w,erosion)
		H.erosion_work(w,erosion,H.EROSION_WORK)
		check(H.commit_erosion(w)>0 and H.height(w,erosion)==old_height-H.STEP,"real terrain erosion supplies sediment")
		var total:=int(w.totals.get("surface_sediment",0))
		var n:int=N.deposit_sediment(w,erosion,H.STEP)
		check(n>0 and int(w.totals.surface_sediment_deposited)<=total and N.deposit_sediment(w,erosion,100)==0,"sediment cannot exceed actual eroded amount")
		check(sum_stock(w,"sediment")==n,"deposited sediment is real finite stock")
	check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"all late nature ledgers")
	check(w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil),"spring/log owner ledger")
	check(w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,true,w.ambient_minute,w.minute,w.events,w.resources,w.caves),"strict heat receipt and transport ledger")
	w._rebuild_geometry()
	await process_frame;g.ecology_view.refresh_sections()
	await capture("natural_entities_dec10")
	var before:Dictionary=g.snapshot()
	check(g.apply_snapshot(before),"canonical save restores new and existing nature")
	root.remove_child(g);g.free();result()
