extends "res://tools/qa_environment039.gd"
func _initialize()->void:
	var w:=world()
	# Isolate climate and growth from consumption; no injected water or food.
	w.animals.clear(); w.activities.clear(); w.tribes.clear()
	for r in w.resources.values(): r.occupants.clear()
	var start:Dictionary={}
	for r in w.resources.values():
		if r.kind in E.PLANTS: start[r.id]=true
	var dead:Dictionary={}
	for i in range(30*24):
		w.minute+=60
		for r in w.resources.values():
			if r.kind in ["tree","flower","water","grass","shrub"]:
				r.stock+=mini(int(r.capacity)-int(r.stock),E.growth_rate(w,r))
		E.hourly(w)
		if i%24==23:
			dead.clear()
			for id in start:
				var r:Dictionary=w.resources[id]
				if r.environment.health<=0: dead[r.kind]=int(dead.get(r.kind,0))+1
			if i%168==167 or i==719: print("CLIMATE_DAY ",(i+1)/24," dead=",dead," water=",w.resources["water:pond"].stock)
	check(int(dead.get("tree",0))==0,"baseline wet forest trees do not all die from chronic deficit")
	check(int(dead.get("flower",0))<5,"baseline wet forest flowers remain viable")
	check(int(dead.get("grass",0))<5,"baseline wet forest grass remains viable")
	check(clone(w)!=null,"30-day plant state reload")
	var dry:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree": dry=r; break
	var ground:=E.soil_at(w,w.pos(dry.cell))
	ground.moisture=0; ground.fertility=0; dry.environment.health=0.25
	var before:int=dry.stock; var lost:int=w.totals.get("leaf_lost",0)
	w.minute+=60
	E.hourly(w)
	check(dry.environment.health==0 and dry.stock==0 and int(w.totals.get("leaf_lost",0))-lost==before,"real dry nutrient-depleted tree dies and remaining stock is accounted")
	w.minute+=60; E.hourly(w)
	check(dry.environment.health==0 and dry.stock==0,"dead tree cannot silently revive")
	print("ENV041_HYDROLOGY ",checks," failed=",failed)
	quit(1 if failed else 0)
