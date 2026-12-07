extends "res://tools/qa_environment039.gd"
func _initialize()->void:
	var w:=world()
	var tree:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree" and r.occupants.is_empty(): tree=r; break
	tree.environment.variant=0; tree.environment.size=1.6; tree.environment.age=1440*300-60
	tree.capacity=E.capacity(tree); tree.stock=tree.capacity
	var a:Dictionary=w.animals.values()[0]
	w.detach(a); a.cell=w.xy(w.available_cells(tree,false)[0]); a.attached=tree.id; a.branch_slot=0
	tree.occupants.append(a.uid)
	var prior:Vector3=w.SpatialMotion.branch_position(w,tree,0)
	var old_art:=E.art(tree)
	w.minute=60; E.hourly(w)
	check(prior==w.SpatialMotion.branch_position(w,tree,0) and E.art(tree)==old_art,"occupied branch and texture do not jump across age threshold")
	w.detach(a)
	w.minute=1440; E.hourly(w)
	check(E.art(tree)=="env3_ancient_oak","vacant tree can safely update age-stage geometry")
	w=world()
	w.animals.clear(); w.activities.clear(); w.tribes.clear()
	for r in w.resources.values(): r.occupants.clear()
	var flower:Dictionary={}; var butterfly:Dictionary={}
	for r in w.resources.values():
		if r.kind!="flower": continue
		r.environment.size=0.7; r.capacity=E.capacity(r); r.stock=r.capacity
		for p in w.available_cells(r,false):
			var uid:=w.spawn("BUTTERFREE",p,"FEMALE",false,[],true)
			if uid=="": continue
			var b:Dictionary=w.animals[uid]
			var site:Dictionary=w.Motor.Contact.food_site(w,b,r,p)
			if not site.is_empty() and w.Motor.queue_food(w,b,site):
				butterfly=b; flower=r; break
			w.animals.erase(uid)
		if not flower.is_empty(): break
	check(not flower.is_empty(),"real pending flower contact route")
	if not flower.is_empty():
		var old_size:float=flower.environment.size
		var soil:=E.soil_at(w,w.pos(flower.cell)); soil.moisture=90; soil.fertility=90
		w.minute=1440; E.hourly(w)
		check(flower.environment.size==old_size and w.Motor.valid_space(w,butterfly,w.resources),"daily growth does not invalidate active mouth-contact route")
		for i in range(900):
			w.Motor.advance_space(w,butterfly)
			if not butterfly.has("rt_space"): break
		check(not butterfly.has("rt_space"),"actual contact route finishes")
		w.minute=2880; E.hourly(w)
		check(flower.environment.size>old_size,"flower grows after active contact finishes")
	w=world()
	a=w.animals.values()[0]; a.size_value=0.0
	var grass:Dictionary={}
	for r in w.resources.values():
		if r.kind=="grass" and w.Habitat.fits_cover(a,r): grass=r; break
	a.cell=grass.cell.duplicate(); grass.stock=0
	check(not w.Habitat.interact(w,a,{"resource":grass.id,"mode":"hide"}),"empty grass cannot grant leisure hiding")
	var partner:Dictionary=w.animals.values()[1]
	var session:Dictionary={"mode":"hide_seek","members":{a.uid:{},partner.uid:{}},"game":{"seeker":partner.uid,"hiders":{a.uid:grass.id},"phase":"search"}}
	check(w.Leisure.Games.tick(w,session)=="cancel","active hide-and-seek cancels when physical cover disappears")
	var state:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
	var roots:Array=[]
	for r in state.resources.values():
		if r.kind=="tree": roots.append(r)
	roots[1].cell=roots[0].cell.duplicate()
	check(not clone(w).restore(state),"overlapping solid resource records rejected")
	print("ENV042_EDGES ",checks," failed=",failed)
	quit(1 if failed else 0)
