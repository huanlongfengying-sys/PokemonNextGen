extends "res://tools/qa_formal_buildings_dec09.gd"

func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.legacy_avatar_fixture=true
	root.add_child(g);await process_frame
	var w=g.ecology
	var rows:Array=w.resource_kind_index.get("shell",[])
	check(not rows.is_empty(),"fresh formal map has finite shoreline deposits")
	if rows.is_empty():result();return
	var r:Dictionary=w.resources[rows[0]]
	var p:Vector2i=w.pos(r.cell)
	check(w.DIRS.any(func(d):return w.water_cells.has(w.key(p+d))) and w.walkable(p),"shore shell is passable")
	check(w.individual.catalog.has_record("items","ECO_SHELL") and g.PlayerUI.item_icon("ECO_SHELL")!=null,"ecology item registered with original icon")
	check(w.Entities.Next.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"initial resource ledger valid")
	T.register(w,T.PLAYER,10)
	check(stand(g,p) and g.activate_native_avatar(),"actual avatar reaches shell fixture")
	if not g.native_avatar.active():result();return
	g.input_enabled=true
	var a:Dictionary=g.player_native_actor()
	a.energy=100.0;g.native_avatar.publish(g);g.native_avatar.push_ui(g)
	check(g.ecology_view.plants.has(r.id) and g.ecology_view.plants[r.id].texture!=null,"original shell sprite on native map")
	var bag=T.bag(w,T.PLAYER)
	var before:int=bag.quantity("ECO_SHELL")
	var stock:int=r.stock
	var energy:float=a.energy
	var done:Dictionary=g.Survival.gather(w,a,r,p,false)
	check(done.ok and done.amount==stock and r.stock==0 and T.bag(w,T.PLAYER).quantity("ECO_SHELL")==before+stock and a.energy<energy,"paid finite collection into canonical bag")
	check(not g.Survival.gather(w,a,r,p,false).ok,"cannot collect depleted shell twice")
	check(w.Entities.Next.valid(w,w.resources,w.water_cells,w.totals,true,w.soil,w.caves),"conservation after harvest")
	w.Entities.Next.install_shells(w)
	check(r.stock==0 and w.resource_kind_index.get("shell",[]).size()==rows.size(),"no duplicate or refill")
	check(g.apply_snapshot(g.snapshot()),"whole scene snapshot accepts shell ledger")
	w=g.ecology
	check(w.resources.get(r.id,{}).get("stock",-1)==0 and T.bag(w,T.PLAYER).quantity("ECO_SHELL")==before+stock,"restore preserves depletion and inventory")
	root.remove_child(g);g.free();result()
