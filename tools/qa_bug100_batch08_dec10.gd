extends "res://tools/qa_components24_dec10.gd"
const H=preload("res://runtime/ecology/ecology_human_npc.gd")
func mark(id:int,ok:bool,msg:String)->void:check(ok,"BUG%03d "%id+msg)
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g);var berries=w.Entities.Berries
	var plant:Dictionary={};var at:=Vector2i(-1,-1)
	for r in w.resources.values():
		if not berries.is_plant(r) or not berries.wild_food(berries.id_of(r)) or r.environment.products.fruit<2 or r.environment.health<=0:continue
		var p:Vector2i=w.pos(r.cell);var sides:Array=[]
		for d in w.DIRS:
			var q:Vector2i=p+d
			if w.region_id(q)==g.map_id and w.walkable(q) and w.resource_at(q)=="":sides.append(q)
		if sides.size()<2:continue
		if stand(g,sides[0]):plant=r;at=sides[0];break
	check(not plant.is_empty(),"actual ripe shrub with two free sides")
	if plant.is_empty():result();return
	var id:String=berries.id_of(plant);var who:=H.owner(a)
	var bag=T.bag(w,who)
	check(bag.add(id,bag.capacity(id)-bag.quantity(id)),"full actual fruit stack")
	w.trainers[who].bag=bag.snapshot()
	var ripe:int=plant.environment.products.fruit
	var original:int=bag.quantity(id)
	var worked:bool=H.collect(w,a,id,1)
	mark(48,not worked and plant.environment.products.fruit==ripe and T.bag(w,who).quantity(id)==original,"full bag cannot cause a false collection receipt or needless harvest")
	# Independently choose an untouched ripe plant for expiry test.
	var fresh:Dictionary={};var start:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.id==plant.id or not berries.is_plant(r) or not berries.wild_food(berries.id_of(r)) or r.environment.products.fruit<2 or r.environment.health<=0:continue
		var sides:Array=[]
		for d in w.DIRS:
			var q:Vector2i=w.pos(r.cell)+d
			if w.region_id(q)==g.map_id and w.walkable(q) and w.resource_at(q)=="":sides.append(q)
		if sides.size()<2:continue
		if stand(g,sides[0]):fresh=r;start=sides[0];break
	check(not fresh.is_empty(),"second ripe shrub with independent free sides")
	if not fresh.is_empty():
		var old_id:String=berries.harvest(w,fresh,start,who,1)
		check(old_id!="","actual first loose fruit")
		if old_id!="":
			var old:Dictionary=w.resources[old_id];var picked:int=w.minute
			w.minute+=4319
			var new_id:String=berries.harvest(w,fresh,start,who,1)
			check(new_id!="","actual second loose fruit")
			w.minute=picked+4320;berries.loose_hourly(w,old)
			mark(49,new_id!="" and new_id!=old_id and old.stock==0 and w.resources[new_id].stock==1,"fresh harvest survives earlier pile expiry")
	# A structurally valid job with one nonintegral coordinate must not round into a legal job.
	var j:=a.duplicate(true)
	j.human_job={"recipe":"sleeping_bag","cell":[float(a.cell[0])+0.5,a.cell[1]],"started":w.minute,"due":w.minute+30}
	mark(50,not H.valid(w,j,w.trainers,w.minute),"job coordinates must be exact integer cells")
	# Dead plants retain historical products in the entity ledger; not harvestable.
	var previous:float=plant.environment.health
	plant.environment.health=0.0
	var proxy:=a.duplicate(true);proxy.cell=plant.cell.duplicate()
	mark(51,not H.target_resource(w,proxy,id,1).any(func(x):return x.uid==plant.id),"dead crop not advertised as food source")
	plant.environment.health=previous
	check(clone(w)!=null,"actual inventory and crop roundtrip")
	result()
