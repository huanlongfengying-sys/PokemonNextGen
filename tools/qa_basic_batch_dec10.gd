extends "res://tools/qa_formal_buildings_dec09.gd"

func native_walk(g,direction:int)->bool:
	if not g.request_step(direction,true):return false
	for i in range(240):
		g.ecology.advance_realtime(0.05);g.native_avatar.sync_view(g)
		if not g.busy:return true
	return false

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology;var N=w.Entities.Next
	T.register(w,T.PLAYER,10)
	check(w.totals.get("basic_nature_dec10",false),"fresh formal generation installed basic nature")
	for kind in ["puddle","web","hive","mound","mud","sand"]:
		check(not w.resource_kind_index.get(kind,[]).is_empty(),"formal generator "+kind)
	check(["puddle","web","hive","mound","lava"].all(func(k):return g.ecology_view.texture("env17_"+k)!=null),"all nature donor textures decode")
	check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"initial shared resource ledger")
	var needs:Dictionary=g.Survival.fresh()
	for kind in ["web","hive","mound"]:
		var rows:Array=w.resource_kind_index.get(kind,[])
		if rows.is_empty():continue
		var r:Dictionary=w.resources[rows[0]]
		var pos:Vector2i=w.pos(r.cell);var item:String=g.Survival.material_item(w,r)
		var before:int=T.bag(w,T.PLAYER).quantity(item);var n:int=r.stock
		needs.energy=100.0
		var done:Dictionary=g.Survival.gather(w,needs,r,pos,false)
		check(done.ok and int(done.amount)==n and r.stock==0 and T.bag(w,T.PLAYER).quantity(item)==before+n and needs.energy<100.0,"finite shared gather "+kind)
		check(not g.Survival.gather(w,needs,r,pos,false).ok,"depletion "+kind)
		if kind=="hive":
			var flower:Dictionary=w.resources[r.host];var old:int=flower.stock
			N.basic_hourly(w,r,w.Entities.soil_at(w,pos))
			check(r.stock==1 and flower.stock==old-2,"honey produced only from paid nectar")
			needs.hunger=50.0;var count:int=T.bag(w,T.PLAYER).quantity(item)
			check(E.use_item(w,needs,item) and needs.hunger==34.0 and T.bag(w,T.PLAYER).quantity(item)==count-1,"honey edible via existing bag action")
	var puddles:Array=w.resource_kind_index.get("puddle",[])
	if not puddles.is_empty():
		var puddle:Dictionary=w.resources[puddles[0]]
		var soil:Dictionary=w.Entities.soil_at(w,w.pos(puddle.cell))
		soil.moisture=99;var old:int=puddle.stock
		N.basic_hourly(w,puddle,soil)
		check(puddle.stock==old+4 and soil.moisture==95,"puddle pays existing moisture")
		soil.moisture=70;old=puddle.stock
		N.basic_hourly(w,puddle,soil)
		check(puddle.stock<old and puddle.stock>=0,"puddle evaporates")
	check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"post-gather and climate ledger")
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_CORD","ECO_WOOD","ECO_PLANK","ECO_RAW_METAL"]:bag.add(id,12)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	for recipe in ["build_rope","build_trap"]:
		needs.energy=100.0;var old:Dictionary=E.counts(w).duplicate()
		var rr:Dictionary=E.RECIPES[recipe]
		var done:=E.complete(w,g.player_equipment,needs,recipe)
		check(done.ok and E.counts(w).get(rr.out,0)==int(old.get(rr.out,0))+1 and rr["in"].keys().all(func(id):return E.counts(w).get(id,0)==int(old.get(id,0))-int(rr["in"][id])),"paid recipe "+recipe)
		check(B.texture(B.TYPES[rr.out].art)!=null and g.PlayerUI.item_icon(rr.out)!=null,"donor art "+recipe)
	var p:=site(g)
	check(p.x>=0,"clear real build site")
	if p.x<0:result();return
	var at:=p+Vector2i.DOWN
	check(stand(g,at) and g.activate_native_avatar(),"native avatar at build site")
	if not g.native_avatar.active():result();return
	g.input_enabled=true
	var a:Dictionary=g.player_native_actor()
	a.energy=100.0;g.native_avatar.publish(g)
	for item in ["ECO_BUILD_ROPE","ECO_BUILD_TRAP"]:
		var spot:Vector2i=p if item=="ECO_BUILD_TRAP" else at+Vector2i.RIGHT
		g.begin_build(item);g.queue_build(spot);g.pump_build();g.cancel_build()
		check(B.type_of(w.resources.get(B.id_at(spot),{}))==item and E.counts(w).get(item,0)==0 and w.walkable(spot),"real build "+item)
	var trap:Dictionary=w.resources.get(B.id_at(p),{})
	if trap.is_empty():result();return
	check(g.ecology_view.plants.has(trap.id),"native trap visual exists")
	check(B.surface_cost(w,at+Vector2i.RIGHT)>1.0,"rope impedes ground traversal")
	var hp:float=w.Vitals.percent(a)
	check(native_walk(g,8) and g.cell==p and trap.building.hp==1 and w.Vitals.percent(a)<hp,"native entry triggers one trap hit")
	hp=w.Vitals.percent(a)
	check(not B.contact(w,a,trap) and is_equal_approx(w.Vitals.percent(a),hp),"spent trap cannot deal duplicate hit")
	check(native_walk(g,2) and g.cell==at,"native avatar leaves trap")
	var cord:int=E.counts(w).get("ECO_CORD",0)
	check(B.operate(w,a,trap,at,"repair") and trap.building.hp==B.TYPES.ECO_BUILD_TRAP.hp and E.counts(w).get("ECO_CORD",0)==cord-1,"repair pays one cord to rearm")
	# A controlled hot deposit uses the same formal owner; the anchor map
	# is temperate, so do not spawn a volcanic region to fake an exposure.
	var lava_pos:=at+Vector2i.LEFT
	check(N.basic_site(w,lava_pos),"clear lava contact fixture")
	if N.basic_site(w,lava_pos):
		var lava:Dictionary=N.insert(w,"lava",lava_pos)
		w._rebuild_geometry()
		hp=w.Vitals.percent(a)
		check(native_walk(g,4) and g.cell==lava_pos and w.Vitals.percent(a)<hp,"native lava contact harms actor")
		var old:int=lava.stock
		N.basic_hourly(w,lava,w.Entities.soil_at(w,lava_pos))
		check(lava.stock==old-2,"lava loses finite heat stock")
		check(native_walk(g,6) and g.cell==at,"leave lava")
	check(N.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"final entity ledger conservation")
	await capture("basic_batch_dec10")
	check(g.apply_snapshot(g.snapshot()),"canonical in-memory save restores")
	w=g.ecology
	check(B.type_of(w.resources.get(B.id_at(p),{}))=="ECO_BUILD_TRAP" and w.resources[B.id_at(p)].building.hp==20,"trap restored armed")
	root.remove_child(g);g.free();result()
