extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("SPECIAL_INTAKE ","PASS " if ok else "FAIL ",label)
func adjacent(w,species:String,p:Vector2i,gender:String)->Dictionary:
	for d in [Vector2i.ZERO]+Array(w.DIRS):
		var q:Vector2i=p+d
		if not w.walkable(q):continue
		var uid:String=w.spawn(species,q,gender,false,[],false)
		if uid!="":return w.animals[uid]
	return {}
func residues(w)->int:
	var n:=0
	for s in w.soil.values():n+=int(s.get("waste_units",0))
	return n
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.ecology_clock_enabled=false;root.add_child(game);await process_frame;game.set_process(false)
	var w=game.ecology
	# Controlled clock fixture only. Production storm owns the input; no
	# artificial charge deposit or new production resource is introduced.
	w.minute=preload("res://runtime/ecology/ecology_climate.gd").storm_minute(w);w.AmbientTransport.storm(w)
	var a:Dictionary={};var node:Vector2i=Vector2i(-1,-1)
	for k in w.ambient_energy:
		var q:Vector2i=w.AmbientTransport.point(k)
		if w.AmbientTransport.node_amount(w,k,"charge")<8:continue
		a=adjacent(w,"MAGNEMITE",q,"GENDERLESS")
		if not a.is_empty():node=q;break
	ck(not a.is_empty(),"real scheduled storm generates reachable finite charge")
	if not a.is_empty():
		a.hunger=80.0;a.energy=95.0;a.thirst=5.0
		var before:int=w.AmbientTransport.amount(w,node,"charge");var sink:int=w.totals.get("ambient_charge_sink",0)
		ck(w.SpecialFood.forage(w,a) and a.hunger<80.0 and w.AmbientTransport.amount(w,node,"charge")<before,"charge feeder absorbs actual weather input")
		ck(int(w.totals.get("ambient_charge_sink",0))-sink==before-w.AmbientTransport.amount(w,node,"charge"),"charge debit exactly matches sink")
		var h:float=a.hunger
		ck(not w.SpecialFood.forage(w,a) and a.hunger==h,"same-minute duplicate absorption denied")
	ck(w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves),"finite storm-energy ledger conserved")
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	ck(not rows.is_empty() and game.apply_snapshot(rows[0].state),"official snapshot loaded read-only")
	if rows.is_empty():quit(2);return
	w=game.ecology
	for species in ["KOFFING","GRIMER"]:
		var actor:Dictionary={}
		for k in w.soil:
			if int(w.soil[k].get("waste_units",0))<1000:continue
			actor=adjacent(w,species,w.AmbientTransport.point(k),"FEMALE")
			if not actor.is_empty():break
		ck(not actor.is_empty(),species+" reachable existing deposited residue")
		if actor.is_empty():continue
		actor.hunger=80.0;actor.energy=95.0;actor.thirst=5.0
		var prior:=residues(w);var sink:int=w.totals.get("residue_ingested",0)
		var ok:bool=w.SpecialFood.gas_source(w,actor) if species=="KOFFING" else w.Waste.forage(w,actor)
		for i in range(1200):
			if actor.hunger<80.0:break
			w.advance_realtime(w.Motor.DT)
			if not actor.has("rt_walk") and not actor.has("rt_space") and i%30==0:ok=w.SpecialFood.gas_source(w,actor) if species=="KOFFING" else w.Waste.forage(w,actor)
			if w.minute>int(rows[0].state.ecology.minute):break
		ck(actor.hunger<80.0 and residues(w)<prior and int(w.totals.get("residue_ingested",0))>sink,species+" actual contact consumes existing residue")
		ck(prior-residues(w)==int(w.totals.get("residue_ingested",0))-sink,species+" no duplicated material")
	var owners:Dictionary=w.animals.duplicate();owners.merge(w.population_retired,false)
	ck(w.Waste.valid(owners,w.soil,w.totals,w.environment_enabled),"residue ledger includes original retired identities")
	print("SPECIAL_INTAKE_RESULT ",checks," failed=",failed)
	root.remove_child(game);game.free();quit(0 if failed.is_empty() else 1)
