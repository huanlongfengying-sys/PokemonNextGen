extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const V=preload("res://runtime/ecology/ecology_meat_view.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("RIVER_REMAINS ","PASS " if ok else "FAIL ",label)
func spawn_near(w,sp:String,center:Vector2i)->Dictionary:
	for r in range(0,10):
		for x in range(-r,r+1):
			for y in range(-r,r+1):
				if absi(x)+absi(y)!=r:continue
				var p:=center+Vector2i(x,y)
				if not w.walkable(p):continue
				var uid:String=w.spawn(sp,p,"GENDERLESS" if sp in ["MAGNEMITE","VOLTORB"] else "MALE",false,[],true)
				if uid!="":return w.animals[uid]
	return {}
func run():
	var args:=OS.get_cmdline_user_args()
	var id:String=args[0] if not args.is_empty() else "8,3"
	print("RIVER_REMAINS_REGION ",id)
	var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var c:Dictionary={};var initial:Dictionary={}
	for cave in w.caves.values():
		C.seep(w,cave)
		if not cave.has("seep_source"):continue
		initial=cave.duplicate(true)
		var source:Dictionary=w.resources[cave.seep_source];var old:int=source.stock
		C.river_flow(w,cave)
		if not cave.has("river") or cave.river.stock<=0:continue
		c=cave
		ck(old-int(source.stock)==int(c.river.stock),"natural water debit equals new underground water")
		break
	ck(not c.is_empty(),"real fresh-water-connected mountain river generated")
	if c.is_empty():quit(1);return
	ck(initial.portals==c.portals and initial.tiles.keys().all(func(k):return c.tiles[k]==initial.tiles[k]),"old geometry and entrances preserved")
	ck(c.river.cells.size()>20 and c.river.cells.values().has(2) and c.river.banks.size()>10,"connected channel, lake and banks exist")
	var before_stock:int=c.river.stock;var before_source:int=w.resources[c.river.source].stock
	C.river_flow(w,c)
	ck(c.river.stock==before_stock and int(w.resources[c.river.source].stock)==before_source,"same hourly transfer cannot duplicate")
	# Existing source/outlet capacity determines whether downstream flow
	# can occur. Both surface balances and the underground ledger are checked.
	w.minute=60
	var old_water:int=c.river.stock
	C.river_flow(w,c)
	var flows:Array=w.events.filter(func(e):return e.kind=="cave_river_flow" and e.data.cave==c.id and e.minute==w.minute)
	ck(not flows.is_empty() and int(flows.back().data["out"])>0 and int(c.river.stock)==old_water+int(flows.back().data["in"])-int(flows.back().data["out"]),"actual upstream and downstream water transfer")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"through-flow conserves regional water")
	var dry:int=0
	for cave in w.caves.values():
		if cave.kind=="mountain" and not cave.has("seep_source"):
			C.river_flow(w,cave)
			if not cave.has("river"):dry+=1
	ck(dry>0,"dry cave is not given invented river water")
	var p:=C.pos(c.portals[0].surface);var uid:String=w.spawn("GEODUDE",p,"MALE",false,[],true)
	ck(uid!="" and C.enter(w,w.animals[uid],c.id,0),"native mineral resident enters cave")
	if uid=="" or not w.animals[uid].has("underground"):quit(1);return
	var a:Dictionary=w.animals[uid];a.energy=100.0;a.thirst=50.0
	var bank:=C.point(c.river.banks[0])
	var route:=C.actor_path(w,c,a,C.pos(a.underground.cell),bank)
	ck(not route.is_empty(),"legal route from original entrance to new bank")
	if route.is_empty():quit(1);return
	# Controlled legal bank pose for intake; actual route was validated.
	a.underground.cell=C.xy(bank)
	var water_before:int=c.river.stock;var drunk_before:int=w.totals.water_drunk
	ck(C.seep_drink(w,a,c) and a.thirst<50 and water_before-int(c.river.stock)==int(w.totals.water_drunk)-drunk_before,"native bank drink exactly debits river")
	ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"regional water conservation includes river")
	var bad:Dictionary=w.snapshot();bad.caves[c.id].river.stock+=1
	ck(S.restore_native(id,bad)==null,"forged underground water rejected")
	var live:=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	ck(live!=null,"river geometry, water and identity native roundtrip")
	if live==null:quit(1);return
	w=live;c=w.caves[c.id];a=w.animals[uid]
	a.thirst=60.0;a.hunger=5.0;a.energy=98.0
	# Empty the old seep into the real surface basin, keeping both ledgers.
	var seep:int=c.get("seep_stock",0)
	w.resources[c.seep_source].stock+=seep;c.seep_stock=0
	w.totals.cave_water_collected-=seep
	w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));O.admit(w)
	ck(w.habitat_records.has(uid),"river resident actually archived")
	var old:int=c.river.stock;var prior:int=w.totals.water_drunk
	for i in range(4):w.tick()
	ck(w.habitat_records.has(uid) and a.thirst<60 and old-int(c.river.stock)==int(w.totals.water_drunk)-prior,"remote habitat deadline drinks same river")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"remote river canonical restore")
	# Independent native material transaction, both new and historical
	# carcass validation kept; no official journal touches.
	w=S.create_at_epoch(id,0)
	for sp in ["MAGNEMITE","VOLTORB","GEODUDE","ONIX","GRIMER","GASTLY","RATTATA"]:
		var b:=spawn_near(w,sp,Vector2i(30,30))
		ck(not b.is_empty(),"real native "+sp)
		if b.is_empty():continue
		var kind:String=w.Profiles.body_material(b)
		var meat_before:int=w.totals.get("meat_generated_g",0)
		w.die(b,"age")
		if kind=="organic":
			ck(b.has("meat") and not b.has("body_remains") and w.totals.meat_generated_g>meat_before,"organic flesh stays organic")
		else:
			ck(not b.has("meat") and int(w.totals.get("meat_generated_g",0))==meat_before and (not b.has("body_remains") if kind=="none" else b.body_remains.kind==kind and b.body_remains.stock_g==b.body_remains.initial_g),"material-specific death "+sp+" "+kind)
			var prior_record:Dictionary=b.get("body_remains",{}).duplicate(true)
			w.Meat.generate(w,b,"age")
			ck(b.get("body_remains",{})==prior_record,"same death cannot duplicate "+sp)
	var snap:Dictionary=w.snapshot()
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(snap)))!=null,"native mixed organic/inorganic remains restore")
	var metal:Dictionary={}
	for b in snap.animals.values():
		if b.get("body_remains",{}).get("kind")=="metal":metal=b;break
	ck(not metal.is_empty() and V.entries(w,"").any(func(row):return row.get("material")=="metal"),"metal has visible material drop owner")
	if not metal.is_empty():
		var forged:=snap.duplicate(true);forged.animals[metal.uid].body_remains.stock_g+=1
		ck(S.restore_native(id,forged)==null,"forged metal mass rejected")
	# Original inventory transaction, exact source mass and one-time debit.
	var salvage:=spawn_near(w,"MAGNEMITE",Vector2i(65,65))
	ck(not salvage.is_empty(),"independent physical metal salvage")
	if not salvage.is_empty():
		w.die(salvage,"age")
		var old_mass:int=salvage.body_remains.stock_g
		var n:int=w.Meat.collect_material(w,salvage,w.pos(salvage.cell),"",w.Trainer.PLAYER)
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		ck(n>0 and bag.quantity("ECO_RAW_METAL")==n and old_mass-int(salvage.body_remains.stock_g)==n*w.Meat.REMAINS_UNIT_G,"actual bag pickup exact source grams")
		ck(w.Meat.collect_material(w,salvage,w.pos(salvage.cell),"",w.Trainer.PLAYER)==0,"repeat pickup cannot duplicate")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"material bag and reduced stock restore")
	var target:=spawn_near(w,"MAGNEMITE",Vector2i(80,60))
	if not target.is_empty():
		w.die(target,"age")
		var miner:=spawn_near(w,"GEODUDE",w.pos(target.cell))
		ck(not miner.is_empty(),"actual mineral feeder near physical metal")
		if not miner.is_empty():
			miner.hunger=80.0;miner.energy=98.0;miner.thirst=5.0
			var st:=w.snapshot();var ledger:=M.Ledger.new(st,id);var m:Dictionary=st.animals[miner.uid]
			var source:Dictionary=st.animals[target.uid];var mass:int=source.body_remains.stock_g
			var pool:=M.specialist_pool(st,ledger,m,M.index(st),{"sector":M.key(M.sector(M.cell(m.cell)))})
			# Isolate existing source selection without adding food.
			pool.sources=pool.sources.filter(func(row):return row.id==source.uid)
			ck(M.specialist_allocate(st,ledger,m,pool,40) and source.body_remains.stock_g<mass and m.hunger<80,"remote mineral feeder consumes real metal without meat")
			ck(S.restore_native(id,JSON.parse_string(JSON.stringify(st)))!=null,"mineral intake and material ledger restore")
	else:ck(false,"actual source fixture")
	var remote:=spawn_near(w,"MAGNEMITE",Vector2i(50,50))
	if not remote.is_empty():
		var state:=w.snapshot();var l:=M.Ledger.new(state,id);var b:Dictionary=state.animals[remote.uid]
		l.die(b,"age")
		ck(b.get("body_remains",{}).get("kind")=="metal" and not b.has("meat"),"same remote death produces metal")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(state)))!=null,"remote material death native restore")
	else:ck(false,"remote fixture")
	print("RIVER_REMAINS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"river_cells":c.river.cells.size(),"dry_caves":dry}))
	quit(0 if failures.is_empty() else 1)
