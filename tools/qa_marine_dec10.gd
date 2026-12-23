extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const A=S.Atlas
const More=preload("res://runtime/ecology/ecology_habitats049.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Water=preload("res://runtime/ecology/ecology_skill_water.gd")
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1
	failures+=int(not ok)
	print("PASS " if ok else "FAIL ",label)
func _initialize():call_deferred("run")
func run():
	var w:=S.create_at_epoch("1,-1",720*96)
	ck(w!=null,"real marine region generated")
	if w==null:quit(1);return
	var low:=128;var high:=0;var deep:=Vector2i.ZERO
	for v in w.water_cells.values():
		var p:Vector2i=w.pos(v);var depth:int=w.Entities.water_column(w,p)
		low=mini(low,depth)
		if depth>high:high=depth;deep=p
	ck(high>24 and high>low,"real variable marine bottom "+str(low)+".."+str(high))
	var point:=Vector3(deep.x*32,deep.y*32,-32)
	ck(Water.segment(w,point,point),"actual underwater medium admits below old 24px floor")
	point.z=-high-1
	ck(not Water.segment(w,point,point),"actual seabed blocks a deeper carrier")
	var kinds:Dictionary={};var test_food:Array=[]
	for r in w.resources.values():
		if r.kind!="aquatic":continue
		var k:=More.water_food_kind(w,r)
		kinds[k]=int(kinds.get(k,0))+1
		if k=="algae" and test_food.size()<10:test_food.append(r.id)
	ck(kinds.has("algae") and kinds.has("plankton") and kinds.has("benthos"),"marine producer and consumer niches "+str(kinds))
	ck(More.water_food_value("plant")<More.water_food_value("plankton") and More.water_food_value("plankton")<More.water_food_value("benthos") and More.water_food_value("benthos")<2.0*More.water_food_value("algae"),"trophic food value preserves conversion loss")
	ck(w.animals.size()>=2,"naturally admitted marine animals "+str(w.animals.size()))
	var founder:Dictionary=w.animals.values()[0]
	var young:Dictionary=founder.duplicate(true)
	young.parents=["qa:mother","qa:father"];young.incubation_minutes=1440;young.age=1440
	var profile:Dictionary=w.Profiles.get_profile(young)
	ck(w.Profiles.Size.food_demand(young,profile)<w.Profiles.Size.food_demand(founder,profile)*0.3,"newborn uses age-dependent nutritional demand")
	ck(not w.Reproduction.ready(w,young),"incubation not counted toward reproductive maturity")
	var origin:Vector2i=w.pos(founder.cell);var target:=origin+Vector2i(4,3)
	var pressure:float=w.RegionalGeneration.water_reproductive_factor(w,founder.species_id,origin,12.0,3.0)
	var stronger:float=w.RegionalGeneration.water_reproductive_factor(w,founder.species_id,origin,48.0,3.0)
	ck(pressure>0.0 and stronger>0.0 and stronger<pressure,"finite resource pressure reduces conception probability without population cap")
	var path:Array=w.RegionalMigration.Reach.water_path(w,origin,target,founder,7)
	ck(path.size()==7 and path.back()==target,"validated open-water shortest path")
	var choices_before:Dictionary={}
	var prior:=More.Reach.water_routes(w,origin,{},24,founder)
	for q in prior:
		var food:Dictionary=w.resources.get(w.resource_at(q),{})
		if food.get("kind","")!="aquatic" or food.stock<=0 or food.environment.last_work==w.minute or not More.water_food_compatible(w,founder,food):continue
		choices_before[food.id]=true
	var original_hunger:float=founder.hunger;founder.hunger=80.0
	var native_choices:=More.water_food_choice(w,founder,prior)
	ck(native_choices.all(func(v):return choices_before.has(v.id) and v.path==More.Reach.path_from(prior,origin,v.goal)),"indexed aquatic food retains exact reachable source and route")
	founder.hunger=original_hunger
	var row:Dictionary=w.Entities.Basins.at(w,deep)
	More.marine_nutrients(w)
	var initial:int=row.environment.marine_nutrient
	for id in test_food:
		var r:Dictionary=w.resources[id]
		More.log_flow(w,"aquatic","used",int(r.stock));r.stock=0
	More.hourly(w)
	var grown:=int(w.totals.get("marine_nutrient_used",0))
	ck(grown>=test_food.size() and int(row.environment.marine_nutrient)==initial-grown,"finite seawater nutrient paid for daylight growth "+str(grown))
	ck(More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil),"biomass and dissolved nutrient accounting")
	var old_n:int=row.environment.marine_nutrient
	var before_residue:int=int(w.totals.get("residue_mineralized",0))
	var eater:Dictionary=w.animals.values()[0]
	w.Waste.intake(w,eater,"leaf",12.0)
	var residue:int=eater.get("digestive_residue",0)
	ck(w.Waste.deposit(w,eater,true),"actual marine digestive residue mineralizes")
	var recycled:int=int(w.totals.get("marine_nutrient_recycled",0))
	ck(recycled>0 and row.environment.marine_nutrient==old_n+recycled and int(eater.get("digestive_residue",0))==residue-recycled*1000 and w.totals.residue_mineralized==before_residue+recycled*1000,"closed nutrient and digestive residue ledger")
	ck(w.Waste.valid(w.animals,w.soil,w.totals,true) and More.valid(w,w.resources,w.water_cells,w.totals,true,w.soil),"both conservation validators agree")
	var snapshot:Dictionary=w.snapshot()
	var live_ledger=C.Ledger.new(w.HabitatOwner.ledger_state(w),"1,-1",w)
	ck(is_same(live_ledger.get_meta("water_basin_index"),w.get_meta("water_basin_index")) and live_ledger.Entities.water_column(live_ledger,deep)==high and live_ledger.Entities.Heightfield.height(live_ledger,deep)==w.Entities.Heightfield.height(w,deep),"live habitat reuses identical derived geography")
	live_ledger=null
	var ledger=C.Ledger.new(snapshot,"1,-1")
	var swimmer:Dictionary=ledger.animals[founder.uid]
	# Test the actual retained food stock against the shared coarse
	# travel budget. Decisions must not change the actor or inventory.
	var food_profile:Dictionary=ledger.Profiles.get_profile(swimmer)
	var food_row:Dictionary={}
	for r in ledger.resources.values():
		if r.kind=="aquatic" and r.stock>0 and More.water_food_compatible(ledger,swimmer,r):
			food_row=C.food_row(snapshot,swimmer,r,true,false,food_profile);break
	var old_need:float=swimmer.hunger
	swimmer.hunger=80.0
	ck(not food_row.is_empty() and C.supply_trip_gain(ledger,swimmer,food_row,0,food_profile)>0,"actual compatible local meal remains beneficial")
	if not food_row.is_empty():
		var tiny:Dictionary=food_row.duplicate();tiny.stock=1
		var unchanged:Dictionary=swimmer.duplicate(true)
		ck(C.supply_trip_gain(ledger,swimmer,tiny,48,food_profile)<C.supply_trip_gain(ledger,swimmer,tiny,0,food_profile),"long travel accounts for energy and time")
		ck(swimmer==unchanged,"food-route scoring never spends or grants resources")
	swimmer.hunger=old_need
	var before_egg:float=ledger.RegionalGeneration.water_reproductive_factor(ledger,swimmer.species_id,origin,12.0,3.0)
	var egg:Dictionary=swimmer.duplicate(true)
	egg.uid="qa:free_spawned_egg";egg.parents=[swimmer.uid];egg.is_egg=true
	ledger.animals[egg.uid]=egg
	ck(ledger.RegionalGeneration.water_reproductive_factor(ledger,swimmer.species_id,origin,12.0,3.0)<before_egg,"existing eggs contribute to prospective competition")
	ck(w.RegionalMigration.portable(ledger,swimmer),"free-spawning parent not trapped by an unattended egg")
	ledger.animals.erase(egg.uid)
	var parity:=true
	for id in test_food:
		parity=parity and More.water_food_kind(w,w.resources[id])==More.water_food_kind(ledger,ledger.resources[id])
	ck(parity,"near and distant food classification identical")
	# Detached fixture uses the real far-habitat executor and geometry.
	# Place one fish inland, with ample energy but a genuine hunger need.
	var old_cell:Array=swimmer.cell.duplicate()
	var old_energy:float=swimmer.energy
	var old_hunger:float=swimmer.hunger
	var old_activity:String=swimmer.activity
	swimmer.cell=[96,72];swimmer.energy=100.0;swimmer.hunger=80.0
	var center:=Vector2i(96,72)
	var paid:bool=C.interior_approach(snapshot,ledger,swimmer,20,false,"")
	ck(paid and ledger.pos(swimmer.cell)!=center and swimmer.energy<100.0 and ledger.last_supply_minutes>0,"inland pelagic fish pays real movement toward neighboring sea")
	swimmer.cell=old_cell;swimmer.energy=old_energy;swimmer.hunger=old_hunger;swimmer.activity=old_activity
	ledger=null
	var restored:=S.restore_native("1,-1",w.snapshot())
	ck(restored!=null,"marine nutrient and bathymetry snapshot restore")
	if restored!=null:ck(restored.Entities.water_column(restored,deep)==high,"restored seabed identical")
	w=null;restored=null
	if "soak" in OS.get_cmdline_user_args():
		await soak()
	print("MARINE_RESULT ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
func soak()->void:
	var w:=S.create_at_epoch("1,-1",720*96)
	if w==null:ck(false,"soak initialized");return
	S.configure_remote_habitat(w)
	var start:=S.clock(w);var begin:=Time.get_ticks_msec()
	var original:Array=w.snapshot().animals.keys()
	for a in w.snapshot().animals.values():print("MARINE_FOUNDER ",a.species_id," ",a.cell," daily=",w.RegionalGeneration.daily_food(w,a))
	var severe:=0;var observations:=0
	var days:=maxi(1,int(OS.get_environment("MARINE_QA_DAYS")))
	for day in range(1,days+1):
		var goal:=start+day*1440*96
		while S.clock(w)<goal:
			var end:=mini(goal,S.clock(w)+480*12)
			while not S.advance_native_toward(w,end,0):pass
			if w.minute%60==0:
				var records:Dictionary=w.animals.duplicate(false)
				w.HabitatOwner.snapshot_records(w,records)
				for a in records.values():
					if not a.alive or a.is_egg:continue
					observations+=1
					severe+=int(a.hunger>=95 or a.thirst>=95)
		var snap:Dictionary=w.snapshot();var living:=0;var species:Dictionary={};var death_reasons:Dictionary={};var stocks:Dictionary={}
		for r in w.resources.values():
			if r.kind=="aquatic":
				var food_kind:=More.water_food_kind(w,r)
				stocks[food_kind]=int(stocks.get(food_kind,0))+int(r.stock)
		for a in snap.animals.values():
			living+=int(a.alive)
			if a.alive:
				if not species.has(a.species_id):species[a.species_id]=[0,0,0.0,0.0]
				var stats:Array=species[a.species_id];stats[0]+=1;stats[1]+=int(a.is_egg);stats[2]=maxf(stats[2],a.hunger);stats[3]=maxf(stats[3],a.thirst)
		for e in snap.events:
			if e.kind=="death":death_reasons[e.data.get("cause","?")]=int(death_reasons.get(e.data.get("cause","?"),0))+1
		print("MARINE_SOAK_DAY ",day," living=",living," births=",w.totals.get("births",0)," deaths=",w.totals.get("deaths",0)," nutrients_used=",w.totals.get("marine_nutrient_used",0)," recycled=",w.totals.get("marine_nutrient_recycled",0)," severe=",severe," observations=",observations," ms=",Time.get_ticks_msec()-begin," species=",species," stocks=",stocks," death_reasons=",death_reasons)
		await process_frame
	var snap:Dictionary=w.snapshot()
	var retained:bool=original.all(func(uid):return snap.animals.has(uid) or snap.get("population_retired",{}).has(uid))
	ck(S.clock(w)==start+days*1440*96 and retained and S.restore_native("1,-1",snap)!=null,"natural marine clock and canonical identities after "+str(days)+" days")
	ck(observations>0 and float(severe)<=float(observations)*0.01,"natural marine critical needs <=1%: "+str(severe)+"/"+str(observations))
