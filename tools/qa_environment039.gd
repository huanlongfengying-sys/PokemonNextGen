extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const E=preload("res://runtime/ecology/ecology_entities.gd")
var failed:=0
var checks:=0
func check(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok: failed+=1
func world(seed:int=20261204)->W:
	var w:=W.new()
	w.environment_enabled=true; w.caves_enabled=true; w.bird_family_enabled=true; w.rodent_family_enabled=true
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	w.setup(seed)
	return w
func clone(w:W)->W:
	var c:=W.new()
	c.environment_enabled=true; c.caves_enabled=true; c.bird_family_enabled=true; c.rodent_family_enabled=true
	c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
	return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func _initialize()->void:
	var w:=world()
	check(w.initialized,"eight-class candidate initializes")
	if not w.initialized: quit(1); return
	var trees:Array=[]; var arts:Dictionary={}; var kinds:Dictionary={}; var grass:Dictionary={}; var shrub:Dictionary={}; var rock:Dictionary={}; var flower:Dictionary={}
	for r in w.resources.values():
		kinds[r.kind]=int(kinds.get(r.kind,0))+1
		if r.kind=="tree": trees.append(r); arts[E.art(r)]=true
		elif r.kind=="grass": grass=r
		elif r.kind=="shrub": shrub=r
		elif r.kind=="rock": rock=r
		elif r.kind=="flower": flower=r
	print("ENTITY_COUNTS ",kinds," TREE_ARTS ",arts.keys())
	for kind in ["tree","grass","shrub","water","flower","rock"]: check(kinds.get(kind,0)>0,"real registered "+kind)
	check(not w.soil.is_empty() and w.caves.size()>=2,"root substrate and actual cave registry")
	trees.sort_custom(func(a,b):return E.tree_size(a)<E.tree_size(b))
	var small:Dictionary=trees[0]; var large:Dictionary=trees.back()
	check(arts.size()>=3,"distinct tree sprites")
	check(large.capacity>small.capacity and w.SpatialMotion.tree_capacity(large)>w.SpatialMotion.tree_capacity(small) and E.tree_slots(large)>E.tree_slots(small),"larger tree really has more leaves, load and branch slots")
	var a:Dictionary={}
	for v in w.animals.values():
		if v.species_id=="CATERPIE" and v.attached=="": a=v; break
	check(not a.is_empty(),"live grazer")
	var width_before:=E.cover(grass)
	if not a.is_empty():
		a.cell=grass.cell.duplicate(); a.hunger=30.0
		var stock:int=grass.stock
		check(E.work(w,a,grass,"graze") and grass.stock<stock and a.hunger<30.0,"real reachable grass consumption")
		check(not E.work(w,a,grass,"graze"),"same-tick repeat blocked")
		for i in range(8): E.step(w,a)
		check(E.cover(grass)<width_before,"trampling reduces actual cover")
	var shallow:=0; var deep:=0; var flowing:=0
	for cell in w.water_cells.values():
		var p:=w.pos(cell); var d:=E.water_depth(w,p)
		if d==1: shallow+=1
		if d==3: deep+=1
		if E.water_current(w,p)!=Vector2.ZERO: flowing+=1
	check(shallow>0 and deep>0 and flowing>0,"shallow, deep and flowing water cells")
	var seen:Dictionary={}; var todo:Array=[w.pos(w.resources["water:pond"].cell)]
	while not todo.is_empty():
		var p:Vector2i=todo.pop_back()
		if seen.has(p) or not w.water_cells.has(w.key(p)): continue
		seen[p]=true
		for d in w.DIRS: todo.append(p+d)
	check(seen.size()==w.water_cells.size(),"river and pond connected physical water mask")
	check(not w.walkable(w.pos(rock.cell)),"rock blocks ground path")
	var rodent:Dictionary={}
	for v in w.animals.values():
		if w.Profiles.rodent(v): rodent=v; break
	if not rodent.is_empty():
		var old:=w.pos(rodent.cell); var adjacent:=Vector2i(-1,-1)
		for p in w.available_cells(rock,false):
			if not w.ground_blockers(rodent.uid).has(w.key(p)): adjacent=p; break
		if adjacent.x>=0:
			rodent.cell=w.xy(adjacent); rodent.energy=100.0; rodent.hunger=20.0; rodent.thirst=20.0
			var hp:float=rock.environment.health
			check(E.work(w,rodent,rock,"gnaw") and rock.environment.health<hp,"actual adjacent rock wear")
		rodent.cell=w.xy(old)
	var old_seed:int=flower.environment.products.seed
	flower.pollinated+=1; w.minute=60; E.hourly(w)
	check(flower.environment.products.seed==old_seed+1,"pollination receipt produces seed")
	var old_water:int=w.resources["water:pond"].stock
	var bank:Vector2i=w.banks[0]
	var soil:=E.soil_at(w,bank); soil.moisture=20
	E.hourly(w)
	check(soil.moisture>20 and w.resources["water:pond"].stock<old_water,"soil draws water from finite same watershed")
	var previous_seed:int=flower.environment.products.seed
	var previous_count:int=w.resources.size()
	for d in [Vector2i(2,0),Vector2i(0,2),Vector2i(-2,0),Vector2i(0,-2)]:
		var p:Vector2i=w.pos(flower.cell)+d
		if w.walkable(p) and w.resource_at(p)=="":
			var substrate:=E.soil_at(w,p); substrate.moisture=70; substrate.fertility=70
	E.germinate(w)
	check(w.resources.size()>previous_count and flower.environment.products.seed==previous_seed-1,"actual seed consumed to establish a rooted flower")
	var copy:=clone(w)
	check(copy!=null,"candidate JSON restore")
	if copy!=null:
		var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
		check(JSON.parse_string(JSON.stringify(copy.snapshot()))==state,"exact whole-world roundtrip")
		state.resources[large.id].environment.size=-4
		check(not copy.restore(state),"forged plant size rejected")
	print("ENVIRONMENT039_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
