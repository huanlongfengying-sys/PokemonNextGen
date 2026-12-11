extends "res://tools/qa_bug100_batch19_dec10.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;var a:Dictionary=g.native_avatar.body(g)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_CLOTH","ECO_CORD","ECO_FIBER"]:bag.add(id,20)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	a.energy=100.0
	var alias:Dictionary=a.human_equipment.duplicate(true)
	var before:Dictionary=E.counts(w).duplicate()
	var ok:bool=E.complete(w,alias,a,"hiking_boots").ok
	mark(96,not ok and E.counts(w)==before and a.human_equipment.wear=={},"detached equipment record cannot craft gear into real bag")
	if not ok:
		check(E.complete(w,a.human_equipment,a,"hiking_boots").ok and E.valid(a.human_equipment,E.counts(w)),"canonical gear craft")
	var p:=site(g)
	var rat:=exact(w,"RATTATA",p,"FEMALE")
	var mate:=exact(w,"RATTATA",p+Vector2i.RIGHT*2,"MALE")
	check(not rat.is_empty() and not mate.is_empty(),"native pair and nutrition subject")
	if not rat.is_empty() and not mate.is_empty():
		for x in [rat,mate]:
			x.hunger=5.0;x.thirst=5.0;x.energy=98.0;x.sleep_pressure=0.0
			w.Reproduction.initialize_founder(x)
		var copy:=rat.duplicate(true);var exp_before:int=w.totals.get("exp_earned",0)
		var credited:int=w.Experience.grant(w,copy,10,100.0,"target_practice",true)
		mark(97,credited==0 and int(w.totals.get("exp_earned",0))==exp_before,"detached body cannot create world EXP receipts")
		var cap:int=w.Vitals.maximum(rat)
		var rng:String=str(w.rng.state);var old_events:int=w.events.size()
		check(w.Reproduction.ready(w,rat) and w.Reproduction.ready(w,mate),"native adult reproductive readiness")
		var n:int=w.Reproduction.begin(w,rat,mate,"MAGIKARP")
		mark(100,n==0 and str(w.rng.state)==rng and w.events.size()==old_events and not rat.has("breed_attempt_until"),"wrong offspring family cannot spend real conception attempt")
		rat.energy=40.0
		w.Vitals.restore_energy(rat,INF)
		mark(101,rat.energy==40.0,"nonfinite recovery does not fill energy")
		var injury_before:Dictionary=rat.duplicate(true)
		w.Injury.receive(w,rat,0,{"trauma":true})
		mark(102,rat==injury_before,"zero applied damage cannot cause bleeding or wounds")
		var water:Dictionary={};var aquatic:Dictionary={}
		for r in w.resources.values():
			if r.kind=="water" and r.stock>0 and water.is_empty():water=r
			if r.kind=="aquatic" and r.stock>0 and aquatic.is_empty():aquatic=r
			if not water.is_empty() and not aquatic.is_empty():break
		check(not water.is_empty() and not aquatic.is_empty(),"finite generated water and aquatic biomass")
		if not water.is_empty():
			var medium:String=water.environment.water_medium
			water.environment.water_medium="marine";rat.thirst=80.0
			var stock:int=water.stock
			var amount:int=w.SpecialFood.water_debit(w,rat,water)
			mark(98,amount==0 and rat.thirst==80.0 and water.stock==stock,"marine water cannot satisfy fresh drinking")
			water.environment.water_medium=medium
		if not aquatic.is_empty():
			rat.hunger=80.0;var stock:int=aquatic.stock
			var amount:int=w.SpecialFood.ordinary_debit(w,rat,aquatic,"aquatic")
			mark(99,amount==0 and rat.hunger==80.0 and aquatic.stock==stock,"terrestrial seed eater cannot consume incompatible aquatic diet")
	w=Session.create_at_epoch("0,6",0)
	var c:Dictionary={}
	for cave in w.caves.values():
		w.Caves.seep(w,cave)
		if int(cave.get("seep_stock",0))>0:c=cave;break
	check(not c.is_empty(),"natural finite cave seep")
	if not c.is_empty():
		var source:Dictionary=w.resources[c.seep_source];var old:int=c.seep_stock;var stock:int=source.stock
		w.Caves.seep(w,c)
		mark(103,c.seep_stock==old and source.stock==stock,"same-hour seep settlement cannot repeat")
	result()
