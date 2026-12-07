extends "res://tools/qa_environment039.gd"
func _initialize()->void:
	var w:=world()
	var flower:Dictionary={}
	var tree:Dictionary={}
	for r in w.resources.values():
		if r.kind=="flower": flower=r
		if r.kind=="tree": tree=r
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	state.resources[tree.id].erase("environment")
	var c:=clone(w)
	check(c!=null and not c.restore(state),"reject missing environment on installed tree")
	state=JSON.parse_string(JSON.stringify(w.snapshot()))
	state.resources[tree.id].capacity=999999
	state.resources[tree.id].stock=999999
	c=clone(w)
	check(c!=null and not c.restore(state),"reject leaf capacity not derived from tree")
	var water_overlap:Array=[]
	for r in w.resources.values():
		if r.kind not in ["water","aquatic","floating"] and w.water_cells.has(w.key(w.pos(r.cell))): water_overlap.append(r.id)
	check(water_overlap.is_empty(),"no land entity rooted underwater")
	print("WATER_OVERLAP ",water_overlap)
	# Aquatic habitat entities legitimately occupy water. Still reject
	# a land plant deliberately rooted on a water cell in a saved world.
	state=JSON.parse_string(JSON.stringify(w.snapshot()))
	state.resources[tree.id].cell=state.water_cells.values()[0].duplicate()
	c=clone(w)
	check(c!=null and not c.restore(state),"reject forged submerged land tree despite aquatic habitat support")
	flower.environment.age=0; flower.environment.size=0.5; flower.capacity=E.capacity(flower)
	var soil:=E.soil_at(w,w.pos(flower.cell))
	for i in range(1,121):
		w.minute=i*60; soil.moisture=90; soil.fertility=90
		E.hourly(w)
	check(flower.environment.size>0.5,"well-fed juvenile flower grows over five days")
	print("FLOWER_AGE ",flower.environment.age," size ",flower.environment.size," capacity ",flower.capacity)
	w=world()
	var rodent:Dictionary={}
	for a in w.animals.values():
		if a.species_id=="RATTATA": rodent=a; break
	var cave:Dictionary=w.caves[w.Caves.MOUNTAIN_ID]
	var portal:Vector2i=w.pos(cave.portals[0].surface)
	var rock:Dictionary={}
	for d in w.DIRS:
		var p:Vector2i=portal+d
		if w.walkable(p) and w.resource_at(p)=="":
			w.add_resource("rock:audit","rock",p,1); rock=w.resources["rock:audit"]; break
	rodent.cell=w.xy(portal); rodent.energy=100.0; rodent.hunger=20.0; rodent.thirst=20.0
	var entered:bool=w.Caves.enter(w,rodent,cave.id,0)
	check(entered and not rock.is_empty(),"fixture enters real cave beside surface rock")
	if entered and not rock.is_empty():
		var before:float=rock.environment.health
		var worked:bool=E.work(w,rodent,rock,"gnaw")
		check(not worked and rock.environment.health==before,"underground actor cannot wear surface rock")
		print("CROSS_LAYER_WORK ",worked," health ",before," -> ",rock.environment.health)
	print("ADVERSARIAL_QA ",checks," failed=",failed)
	quit(1 if failed else 0)
