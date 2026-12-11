extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
const B=preload("res://runtime/ecology/ecology_berries.gd")
var checks:=0
var failed:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failed.append(label)
	print("UNDERGROUND ", "PASS " if ok else "FAIL ",label)
func move(w,a:Dictionary,target:Vector2i)->bool:
	C.request_move(w,a,target)
	for i in range(18000):
		if not a.underground.has("motion"):break
		C.advance(w,a)
	return C.pos(a.underground.cell)==target
func paid_dig(w,a:Dictionary,c:Dictionary,target:Vector2i)->bool:
	var before:int=c.tiles.size()
	a.energy=95.0;a.hunger=5.0;a.thirst=5.0
	for i in range(6):
		if not C.tile(c,target).is_empty():break
		w.minute+=5
		if not C.excavate(w,a,c.id,target):return false
	return c.tiles.size()==before+1 and a.energy<95.0 and C.inside(c,target) and not C.tile(c,target).is_empty()
func run():
	var w:=S.model(S.Atlas.ANCHOR);w.setup()
	var galleries:Array=w.caves.values().filter(func(c):return c.kind=="mountain" and c.get("large_gallery_v1",false))
	ck(not galleries.is_empty(),"real generated mountain")
	if galleries.is_empty():quit(1);return
	var c:Dictionary=galleries[0]
	var uid:=w.spawn("GEODUDE",C.pos(c.portals[0].surface),"MALE",false,[],true)
	ck(uid!="","native rock resident")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid];a.size_value=0.0
	a.energy=95.0;a.hunger=5.0;a.thirst=5.0
	ck(C.enter(w,a,c.id,0),"native entry")
	if not a.has("underground"):quit(1);return
	var portals:Array=c.portals.duplicate(true)
	# Controlled mature geology, not a formal save. Only test excavation
	# opens the four boundary cells; actors physically walk to each.
	for y in range(1,35):
		for x in range(1,47):
			if C.tile(c,Vector2i(x,y)).is_empty():C.carve(c,Vector2i(x,y),"hall",160)
	for pair in [[Vector2i(1,15),Vector2i(0,15)],[Vector2i(17,1),Vector2i(17,0)],[Vector2i(46,15),Vector2i(47,15)],[Vector2i(17,34),Vector2i(17,35)]]:
		a.energy=95.0
		ck(move(w,a,pair[0]),"physical approach "+str(pair[1]))
		ck(paid_dig(w,a,c,pair[1]),"paid excavation "+str(pair[1]))
		ck(move(w,a,pair[1]),"new floor reachable "+str(pair[1]))
	ck(C.origin(c)==Vector2i(-16,-16) and C.pos(c.size)==Vector2i(80,68) and c.portals==portals,"four-way growth leaves portals at stable coordinates")
	var totals:int=c.mineral_generated
	ck(totals==4*C.ROCK_UNITS,"exact four excavated mineral deposits")
	var types:Dictionary={}
	for i in range(100):
		var m:String=w.SpecialFood.mineral_type("ore:"+str(i))
		types[m]=true
	ck(types.size()==5 and w.SpecialFood.MINERALS.iron_ore.nutrition>w.SpecialFood.MINERALS.clay.nutrition,"five differentiated stable geology types")
	# The next westward tile is negative; previous origin did not shift.
	a.energy=95.0
	ck(move(w,a,Vector2i(0,15)) and paid_dig(w,a,c,Vector2i(-1,15)) and move(w,a,Vector2i(-1,15)),"negative coordinate tunnel is traversable")
	# Find actual fresh-water-adjacent cave and run real seep transfer.
	var wet:Dictionary={}
	for d in galleries:
		C.seep(w,d)
		if int(d.get("seep_stock",0))>0:wet=d;break
	ck(not wet.is_empty(),"natural cave receives finite fresh-water seep")
	if not wet.is_empty():
		var source:Dictionary=w.resources[wet.seep_source];var before:int=source.stock;var stock:int=wet.seep_stock
		C.seep(w,wet)
		ck(before-source.stock==int(wet.seep_stock)-stock and wet.seep_stock>stock,"real basin debit equals cave deposit")
		ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"shared surface and underground water ledger")
		var drinker:Dictionary=a
		if wet.id!=c.id:
			var water_uid:=w.spawn("GEODUDE",C.pos(wet.portals[0].surface),"MALE",false,[],true)
			drinker=w.animals.get(water_uid,{})
			if not drinker.is_empty():
				drinker.size_value=0.0;drinker.energy=95.0;drinker.hunger=5.0;drinker.thirst=5.0
				C.enter(w,drinker,wet.id,0)
		else:
			a.energy=95.0;move(w,a,C.pos(wet.portals[0].inside))
		ck(not drinker.is_empty() and drinker.get("underground",{}).get("cave","")==wet.id,"actual resident at underground water source")
		if not drinker.is_empty() and drinker.has("underground"):
			drinker.thirst=60.0;var original_stock:int=wet.seep_stock;var before_drunk:int=w.totals.water_drunk
			C.tick_actor(w,drinker)
			ck(drinker.thirst<60.0 and original_stock-int(wet.seep_stock)==int(w.totals.water_drunk)-before_drunk,"native cave decision drinks and debits actual seep stock")
			ck(w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"water conserved after drinking")
	# A true burrow grows beyond legacy 72-tile and 17x13 bounds.
	var burrow:Dictionary={}
	for d in w.caves.values():
		if d.kind=="burrow" and d.owner=="" and d.portals[0].width>=32:burrow=d;break
	ck(not burrow.is_empty(),"existing native burrow")
	if not burrow.is_empty():
		var rid:=w.spawn("RATTATA",C.pos(burrow.portals[0].surface),"MALE",false,[],true)
		if rid!="":
			var r:Dictionary=w.animals[rid];r.energy=95.0;r.hunger=5.0;r.thirst=5.0;r.size_value=0.0
			burrow.owner=rid
			ck(C.enter(w,r,burrow.id,0),"burrow owner enters")
			if r.has("underground"):
				for y in range(1,12):
					for x in range(1,16):
						if C.tile(burrow,Vector2i(x,y)).is_empty():C.carve(burrow,Vector2i(x,y),"passage",52)
				ck(burrow.tiles.size()>72 and move(w,r,Vector2i(1,8)) and paid_dig(w,r,burrow,Vector2i(0,8)) and C.origin(burrow).x==-16,"burrow expands beyond prior geometry and 72-floor limit")
		else:ck(false,"burrow resident spawn")
	# Natural ripe berry beside a liquid water cell. Controlled assignment
	# uses a real existing shrub; no fake consumption or land-walking fish.
	var plant:Dictionary={};var water_cell:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="shrub" or r.environment.products.fruit<=0:continue
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if w.Entities.liquid_at(w,q) and w.resource_at(q)=="":
				plant=r;water_cell=q;break
		if not plant.is_empty():break
	ck(not plant.is_empty(),"actual fruit-bearing shrub beside empty water tile")
	if not plant.is_empty():
		if not B.is_plant(plant):B.plant_metadata(plant,"SITRUSBERRY")
		var fish_id:=w.spawn("MAGIKARP",water_cell,"MALE",false,[],true)
		ck(fish_id!="","real fish at shore")
		if fish_id!="":
			var f:Dictionary=w.animals[fish_id];f.hunger=80.0;f.thirst=70.0
			var fruit_id:=B.id_of(plant);var fruit:int=plant.environment.products.fruit
			ck(B.harvest_for(w,f,plant),"fish harvests physical berry into water")
			var pile:Dictionary=w.resources.get(w.resource_at(water_cell),{})
			ck(pile.get("kind")=="berry" and pile.stock==fruit-int(plant.environment.products.fruit) and B.id_of(pile)==fruit_id,"floating fruit conserved from source")
			if pile.get("kind")=="berry":
				var count:int=pile.stock
				w.minute+=5
				ck(B.eat(w,f,pile) and f.hunger<80.0 and pile.stock<count and w.pos(f.cell)==water_cell,"fish eats actual berry without leaving water")
	var restored:=S.model(S.Atlas.ANCHOR)
	ck(restored.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native round-trip signed coordinates, burrow, water and mineral receipts")
	print("UNDERGROUND_RESULT ",checks," failed=",failed)
	quit(0 if failed.is_empty() else 1)
