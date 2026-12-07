extends SceneTree
## Formal v3 food gate. This suite intentionally fails while any active species
## lacks a paid, reachable nutrition route. It never opens the player save.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const RETIRED=["ARTICUNO","ZAPDOS","MOLTRES","MEWTWO","MEW"]
var failures:Array[String]=[]
var checks:int=0

func _initialize()->void:
	call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures.append(label)
		push_error("FAIL "+label)

func same_saved_value(before:Variant,after:Variant)->bool:
	if before is Dictionary:
		if not after is Dictionary or before.size()!=after.size(): return false
		for key in before:
			if not after.has(key) or not same_saved_value(before[key],after[key]): return false
		return true
	if before is Array:
		if not after is Array or before.size()!=after.size(): return false
		for i in range(before.size()):
			if not same_saved_value(before[i],after[i]): return false
		return true
	if before is int and after is int: return before==after
	if (before is int or before is float) and (after is int or after is float): return is_equal_approx(float(before),float(after))
	return before==after

func finish(game:Node=null)->void:
	if game!=null:
		root.remove_child(game)
		game.free()
	print("KANTO_FOOD_RESOURCE_CYCLE_LIVE checks=",checks," failures=",failures.size())
	if failures.is_empty(): print("KANTO_FOOD_RESOURCE_CYCLE_LIVE_OK")
	quit(0 if failures.is_empty() else 1)

func declared_route(id:String,p:Dictionary)->bool:
	if str(p.get("life_stage",""))=="pupa":
		return p.get("diet","")=="" and float(p.get("hunger_rate",-1))==0.0 and not bool(p.get("mobile",true))
	var diet:String=str(p.get("diet",""))
	var meat:String=str(p.get("meat_diet",""))
	if meat in ["carnivore","omnivore","scavenger"]:
		# Carrion is a paid route for scavengers; carnivores additionally need
		# a prey class and a paid combat path in their actual medium.
		if meat!="carnivore":
			if str(p.get("body",""))=="aquatic":
				return bool(p.get("mobile",false)) and int(p.get("swim_depth",0))>0 and diet=="grass" and int(p.get("meal",0))>0
			return bool(p.get("mobile",false))
		if str(p.get("body",""))=="aquatic" and int(p.get("swim_depth",0))<=0: return false
		for prey_id in Profiles.FAMILY:
			if prey_id in RETIRED or prey_id==id: continue
			var prey:Dictionary=Profiles.FAMILY[prey_id]
			if str(p.get("body",""))=="aquatic" and (str(prey.get("body",""))!="aquatic" or int(prey.get("swim_depth",0))<=0): continue
			if Profiles.prey_for({"species_id":id},{"species_id":prey_id}): return true
		return false
	if diet in ["tree","seed","flower"]:
		return bool(p.get("mobile",false)) and int(p.get("meal",0))>0
	if diet=="grass":
		return bool(p.get("mobile",false)) and int(p.get("meal",0))>0
	if diet in ["charge","gas","life_energy","root_light","fruit"]:
		return int(p.get("meal",0))>0 and float(p.get("hunger_rate",0))>0.0 and (diet=="root_light" or bool(p.get("mobile",false)))
	if diet=="waste":
		return id in ["GRIMER","MUK"] and bool(p.get("mobile",false)) and int(p.get("meal",0))>0 and float(p.get("hunger_rate",0))>0.0
	return false

func natural_acceptance(game:Node)->void:
	# This phase uses the unchanged current founders and production clock. Its
	# bounded wall time fits the supervisor; failure remains visible when the
	# simulation cannot complete the required day at real processed speed.
	var w=game.ecology
	game.set_process(false)
	var food_kinds:Array=["eat_leaf","eat_seed","nectar","meat_eaten","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","drink"]
	var foods:Dictionary={}
	var aquatic_food:Dictionary={}
	var hunts:Dictionary={}
	var hits:Dictionary={}
	var deaths:Dictionary={}
	var meat_sources:Dictionary={}
	w.ecology_receipt.connect(func(e:Dictionary)->void:
		var kind:String=str(e.kind)
		if kind in food_kinds:
			foods[kind]=int(foods.get(kind,0))+1
			var eater:Dictionary=w.animals.get(e.uid,{})
			if not eater.is_empty() and Profiles.aquatic_resident(eater): aquatic_food[kind]=int(aquatic_food.get(kind,0))+1
		if kind=="hunt_started": hunts[str(e.uid)+":"+str(e.data.get("prey",""))]=true
		if kind=="hit": hits[str(e.data.get("attacker",""))+":"+str(e.uid)]=true
		if kind=="death" and e.data.get("cause","")=="predation": deaths[str(e.data.get("killer",""))+":"+str(e.uid)]=str(e.uid)
		if kind=="meat_eaten": meat_sources[str(e.data.get("source",""))]=true
	)
	var seconds:int=90
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("natural_seconds="): seconds=clampi(int(arg.substr(16)),30,120)
	var start_minute:int=w.minute
	var start_steps:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
	var start_usec:int=Time.get_ticks_usec()
	var last_progress:int=start_usec
	while w.minute-start_minute<1440 and Time.get_ticks_usec()-start_usec<seconds*1000000:
		w.advance_realtime(1.0)
		var now:int=Time.get_ticks_usec()
		if now-last_progress>=10000000:
			last_progress=now
			print("KANTO_FOOD_NATURAL_PROGRESS ",JSON.stringify({"minute":w.minute,"foods":foods,"hunts":hunts.size(),"deaths":deaths.size()}))
			await process_frame
	var elapsed:float=maxf(0.001,float(Time.get_ticks_usec()-start_usec)/1000000.0)
	var processed:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick-start_steps
	var speed:float=float(processed)/60.0/elapsed
	var complete_chain:bool=false
	for pair in deaths:
		if hunts.has(pair) and hits.has(pair) and meat_sources.has(str(deaths[pair])):
			complete_chain=true
			break
	var bounds:bool=true
	for r in w.resources.values():
		if int(r.stock)<0 or int(r.stock)>int(r.capacity): bounds=false; break
	var conserved:bool=w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute) and w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled) and w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,w.environment_enabled,w.soil) and w.Materials.valid_balance(w,w.animals,w.caves,w.totals) and w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves)
	var natural_snapshot:Dictionary=game.snapshot()
	var reloaded:bool=game.apply_snapshot(JSON.parse_string(JSON.stringify(natural_snapshot)))
	var after:Dictionary=game.snapshot() if reloaded else {}
	var same_resources:bool=reloaded and natural_snapshot.ecology.resources.size()==after.ecology.resources.size()
	var reload_difference:Dictionary={"before":natural_snapshot.ecology.resources.size(),"after":after.get("ecology",{}).get("resources",{}).size()}
	if same_resources:
		for id in natural_snapshot.ecology.resources:
			var before_resource:Dictionary=natural_snapshot.ecology.resources[id]
			var after_resource:Dictionary=after.ecology.resources.get(id,{})
			if after_resource.is_empty() or not same_saved_value(before_resource.get("cell",[]),after_resource.get("cell",[])) or int(before_resource.get("stock",-1))!=int(after_resource.get("stock",-2)) or int(before_resource.get("capacity",-1))!=int(after_resource.get("capacity",-2)):
				same_resources=false
				reload_difference={"id":id,"before":[before_resource.get("cell"),before_resource.get("stock"),before_resource.get("capacity")],"after":[after_resource.get("cell"),after_resource.get("stock"),after_resource.get("capacity")]}
				break
	var same_totals:bool=reloaded and same_saved_value(natural_snapshot.ecology.totals,after.ecology.totals)
	if not same_resources: print("KANTO_FOOD_NATURAL_RELOAD_DIFF ",JSON.stringify(reload_difference))
	if reloaded and not same_totals:
		for key in natural_snapshot.ecology.totals:
			if not same_saved_value(natural_snapshot.ecology.totals[key],after.ecology.totals.get(key)):
				print("KANTO_FOOD_NATURAL_TOTAL_DIFF ",JSON.stringify({"key":key,"before":natural_snapshot.ecology.totals[key],"after":after.ecology.totals.get(key)}))
				break
	print("KANTO_FOOD_NATURAL_RESULT ",JSON.stringify({"minute":w.minute,"elapsed_seconds":elapsed,"processed_speed":speed,"foods":foods,"aquatic_food":aquatic_food,"hunts":hunts.size(),"predation_deaths":deaths.size(),"paid_hunt_meat_chain":complete_chain,"bounds":bounds,"conserved":conserved,"reload_resources":same_resources,"reload_totals":same_totals}))
	check(w.minute-start_minute>=1440,"unmodified current-founder natural full day completed")
	for kind in food_kinds: check(foods.has(kind),"natural paid "+kind+" receipt")
	check(not aquatic_food.is_empty(),"natural aquatic feeding")
	check(complete_chain,"natural hunt hit, predation death and same-source meat ingestion")
	check(bounds and conserved,"natural finite stocks and all resource ledgers conserved")
	check(reloaded and same_resources and same_totals,"natural in-memory save and reload preserve resources and totals")
	check(speed>=10.0,"sustained natural processed speed reaches 10x")

func run()->void:
	var main:String=str(ProjectSettings.get_setting("application/run/main_scene"))
	check(main=="res://runtime/formal_ecology.tscn","existing formal entry")
	if main!="res://runtime/formal_ecology.tscn": finish(); return
	var game=load(main).instantiate()
	game.autosave_enabled=false
	game.ecology_clock_enabled=false
	game.input_enabled=false
	root.add_child(game)
	await process_frame
	if game.ecology==null or not game.ecology.initialized:
		check(false,"formal world initialized")
		finish(game); return
	var w=game.ecology
	check(w.map_width==384 and w.map_height==288 and preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal v3 map and current founders")
	var families:Dictionary={}
	for actor in w.animals.values():
		check(actor.species_id not in RETIRED,"retired legend absent "+str(actor.uid))
		families[Profiles.get_profile(actor).get("tribe_family","")]=true
	check(families.size()==74,"74 ordinary founding families")
	var active:int=0
	for id in Profiles.FAMILY:
		if id in RETIRED: continue
		active+=1
		var p:Dictionary=Profiles.FAMILY[id]
		check(declared_route(id,p),id+" has a physically payable food route")
	check(active==146,"all 146 active profiles audited")
	var cater:Dictionary={}
	for a in w.animals.values():
		if a.species_id=="CATERPIE" and a.alive and not a.is_egg:
			cater=a; break
	check(not cater.is_empty(),"living larva available for legal negative receipts")
	if not cater.is_empty():
		var before:float=cater.hunger
		check(not w.Waste.forage(w,cater),"non-sludge larva cannot consume deposited waste")
		check(not w.Meat.eat_ground(w,cater,cater),"live body cannot issue meat receipt")
		var seed_stock:int=0
		var seed_id:String=""
		for r in w.resources.values():
			if r.kind=="seed":
				seed_stock+=int(r.stock)
				if seed_id=="": seed_id=str(r.id)
		w.eat(cater,"seed")
		var after_stock:int=0
		for r in w.resources.values():
			if r.kind=="seed": after_stock+=int(r.stock)
		check(cater.hunger==before and after_stock==seed_stock,"larva cannot receive unsupported seed receipt")
		if seed_id!="":
			w.eat(cater,"tree",{"id":seed_id,"goal":w.pos(cater.cell)})
			check(cater.hunger==before and after_stock==seed_stock,"real seed ID cannot masquerade as edible tree")
		var fake:Dictionary={"id":"missing:food","goal":w.pos(cater.cell)}
		w.eat(cater,"tree",fake)
		check(cater.hunger==before,"noncanonical selected food is rejected")
		var thirst:float=cater.thirst
		w.drink(cater,fake)
		check(cater.thirst==thirst,"noncanonical selected water is rejected")
	var unlicensed:int=0
	var all_seed_before:int=0
	for r in w.resources.values():
		if r.kind=="seed": all_seed_before+=int(r.stock)
	for actor in w.animals.values():
		if actor.is_egg or not actor.alive or Profiles.get_profile(actor).get("diet","")=="seed": continue
		var old_hunger:float=actor.hunger
		w.eat(actor,"seed")
		check(actor.hunger==old_hunger,"unsupported seed rejected for "+str(actor.uid))
		unlicensed+=1
	check(unlicensed>0,"negative diet checks exercised")
	var all_seed_after:int=0
	for r in w.resources.values():
		if r.kind=="seed": all_seed_after+=int(r.stock)
	check(all_seed_after==all_seed_before,"unsupported diets cannot debit seed stock")
	check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"source UID meat mass ledger valid")
	check(w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"digestive residue soil balance valid")
	var snapshot:Dictionary=game.snapshot()
	var special_checks:Dictionary={}
	for actor in w.animals.values():
		var diet:String=Profiles.get_profile(actor).get("diet","")
		if not w.SpecialFood.supports(actor) or special_checks.has(diet): continue
		var before_hunger:float=actor.hunger
		var q:Vector2i=w.pos(actor.cell)
		actor.hunger=70.0
		if diet=="charge":
			# A real ambient carrier deposit is the finite source; controlled
			# input is NOT evidence of natural storm feeding.
			w.Entities.soil_at(w,q)
			var n:int=w.AmbientTransport.absorb(w,{"kind":"ground_charge","energy":64,"cell":actor.cell})
			check(n==64,"charge source actually admitted")
			var amount:int=w.AmbientTransport.amount(w,q,"charge")
			check(w.SpecialFood.forage(w,actor) and actor.hunger<70 and w.AmbientTransport.amount(w,q,"charge")<amount,"paid charge absorption")
			var remaining:int=w.AmbientTransport.amount(w,q,"charge")
			var fed_hunger:float=actor.hunger
			check(not w.SpecialFood.forage(w,actor) and w.AmbientTransport.amount(w,q,"charge")==remaining and actor.hunger==fed_hunger,"charge cannot debit twice in one minute")
			special_checks[diet]=true
		elif diet=="gas":
			var ground:Dictionary=w.Entities.soil_at(w,q)
			if ground.is_empty(): continue
			ground.waste_units=int(ground.get("waste_units",0))+4000
			w.totals.residue_generated=int(w.totals.get("residue_generated",0))+4000
			var amount:int=ground.waste_units
			check(w.SpecialFood.forage(w,actor) and actor.hunger<70 and int(ground.get("waste_units",0))<amount,"paid gas absorption from residue")
			var remaining:int=int(ground.get("waste_units",0))
			var fed_hunger:float=actor.hunger
			check(not w.SpecialFood.forage(w,actor) and int(ground.get("waste_units",0))==remaining and actor.hunger==fed_hunger,"gas cannot debit twice in one minute")
			check(w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"gas residue ledger conserved")
			special_checks[diet]=true
		elif diet=="root_light":
			var ground:Dictionary=w.Entities.soil_at(w,q)
			var old_minute:int=w.minute
			w.minute=480
			var before_nutrient:int=ground.get("fertility",0)
			check(w.SpecialFood.forage(w,actor) and actor.hunger<70 and int(ground.fertility)==before_nutrient-1,"daylight root assimilation debits soil")
			w.minute=old_minute
			special_checks[diet]=true
		actor.hunger=before_hunger
	# Use actual admitted bodies and actual resource stock for the two
	# remaining mechanism classes. Only the controlled setup is artificial.
	var ghost_actor:Dictionary={}
	for actor in w.animals.values():
		if actor.species_id=="GASTLY":
			ghost_actor=actor; break
	if not ghost_actor.is_empty():
		var point:Vector2i=w.pos(ghost_actor.cell)
		var prey:Dictionary={}
		for d in w.DIRS:
			var site:Vector2i=point+d
			if not w.walkable(site): continue
			var uid:String=w.spawn("CATERPIE",site,"FEMALE")
			if uid!="":
				prey=w.animals[uid]; break
		check(not prey.is_empty(),"legal nearby ghost feeding fixture body")
		if not prey.is_empty():
			prey.activity="sleep"; prey.energy=80.0
			ghost_actor.hunger=70.0
			check(w.SpecialFood.forage(w,ghost_actor) and prey.energy<80.0 and ghost_actor.hunger<70.0 and prey.activity=="wake","ghost pays actual prey physiological energy and wakes it")
			var prior_energy:float=prey.energy; var prior_hunger:float=ghost_actor.hunger
			check(not w.SpecialFood.forage(w,ghost_actor) and prey.energy==prior_energy and ghost_actor.hunger==prior_hunger,"duplicate same-minute ghost debit rejected")
			special_checks["life_energy"]=true
	var fruit_actor:Dictionary={}; var source:Dictionary={}
	for r in w.resources.values():
		if r.kind not in ["tree","shrub"] or int(r.get("environment",{}).get("products",{}).get("fruit",0))<=0: continue
		for d in w.DIRS:
			var site:Vector2i=w.pos(r.cell)+d
			if not w.walkable(site): continue
			var uid:String=w.spawn("DITTO",site,"GENDERLESS")
			if uid!="":
				fruit_actor=w.animals[uid]; source=r; break
		if not fruit_actor.is_empty(): break
	check(not fruit_actor.is_empty(),"legal fruit feeder and existing ripe fruit source")
	if not fruit_actor.is_empty():
		fruit_actor.hunger=70.0
		var prior:int=source.environment.products.fruit
		var total:int=int(w.totals.get("fruit_eaten",0))
		check(w.SpecialFood.forage(w,fruit_actor) and fruit_actor.hunger<70.0 and int(w.totals.get("fruit_eaten",0))==total+1,"Ditto pays actual fruit stock")
		check(int(source.environment.products.fruit)<=prior and w.events.back().kind=="absorb_fruit","fruit debit has actual source receipt")
		special_checks["fruit"]=true
	check(special_checks.size()==5,"all five special mechanisms exercised")
	# A water resident must stand on a real producer cell. The receipt must
	# debit that producer once during the same ecological minute.
	var aquatic_checked:bool=false
	for resource in w.resources.values():
		if resource.kind!="aquatic" or int(resource.stock)<=0: continue
		var site:Vector2i=w.pos(resource.cell)
		var swimmer_id:String=w.spawn("POLIWAG",site,"FEMALE")
		if swimmer_id=="": continue
		var swimmer:Dictionary=w.animals[swimmer_id]
		swimmer.hunger=70.0
		var stock_before:int=int(resource.stock)
		var hunger_before:float=swimmer.hunger
		var grazed:bool=w.Entities.More.forage_water(w,swimmer)
		check(grazed and int(resource.stock)<stock_before and swimmer.hunger<hunger_before,"aquatic resident debits contacted producer and gains satiation")
		var stock_after:int=int(resource.stock)
		var hunger_after:float=swimmer.hunger
		check(not w.Entities.More.water_contact(w,swimmer,w.Motor.point3(w,swimmer)) and int(resource.stock)==stock_after and swimmer.hunger==hunger_after,"aquatic producer refuses duplicate same-minute debit")
		check(w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,w.environment_enabled,w.soil),"aquatic producer balance after ingestion")
		aquatic_checked=true
		break
	check(aquatic_checked,"formal world has reachable stocked aquatic producer")
	# Before restoring, independently verify the same-minute duplicate
	# protection and refuse unsupported physiology.
	check(not w.SpecialFood.forage(w,cater),"ordinary larva cannot use special nutrition")
	# Restore the untouched in-memory formal snapshot before existing tests.
	check(game.apply_snapshot(snapshot),"restore original formal state after special fixtures")
	w=game.ecology
	var grimer:Dictionary={}
	for actor in w.animals.values():
		if actor.species_id=="GRIMER" and actor.alive and not actor.is_egg:
			grimer=actor; break
	check(not grimer.is_empty(),"sludge founder exists in formal world")
	if not grimer.is_empty():
		var hunger_before:float=grimer.hunger
		var spent_before:int=int(w.totals.get("residue_ingested",0))
		var ate:bool=w.Waste.forage(w,grimer)
		if not ate:
			check(grimer.hunger==hunger_before and int(w.totals.get("residue_ingested",0))==spent_before,"sludge gets no receipt without deposited waste contact")
		else:
			check(int(w.totals.get("residue_ingested",0))>spent_before and grimer.hunger<hunger_before,"sludge receipt debits real residue")
		# Controlled in-memory stock tests the production contact/debit path;
		# this fixture is not evidence of a natural feeding event.
		var ground:Dictionary=w.Entities.soil_at(w,w.pos(grimer.cell))
		if not ground.is_empty():
			var fixture_units:int=3000
			ground.waste_units=int(ground.get("waste_units",0))+fixture_units
			w.totals.residue_generated=int(w.totals.get("residue_generated",0))+fixture_units
			var stock_before:int=int(ground.waste_units)
			hunger_before=grimer.hunger
			spent_before=int(w.totals.get("residue_ingested",0))
			check(w.Waste.forage(w,grimer),"sludge reaches deposited residue at its actual cell")
			check(grimer.hunger<hunger_before and int(ground.get("waste_units",0))<stock_before and int(w.totals.get("residue_ingested",0))>spent_before,"sludge contact produces a paid satiation receipt")
			check(w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"sludge receipt conserves residue ledger")
		else: check(false,"sludge founder has reachable land soil for fixture")
	w.totals.residue_ingested=int(w.totals.get("residue_ingested",0))+1
	check(not w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"unpaid residue sink invalidates conservation ledger")
	var nutrient_case:bool=false
	for r in w.resources.values():
		if r.kind!="tree" or r.capacity<=0: continue
		var soil:Dictionary=w.Entities.soil_at(w,w.pos(r.cell))
		if soil.is_empty(): continue
		r.stock=int(r.capacity)-1
		soil.fertility=0
		var before_stock:int=int(r.stock)
		w.bio_grow(r)
		check(int(r.stock)==before_stock,"depleted soil cannot regenerate edible leaf stock")
		soil.fertility=2
		var before_debt:int=int(soil.get("growth_nutrient_debt",0))
		w.bio_grow(r)
		var growth:int=int(r.stock)-before_stock
		var spent:int=2-int(soil.fertility)
		check(growth>0 and growth+before_debt==spent*20+int(soil.get("growth_nutrient_debt",0)),"leaf growth debits finite soil nutrient")
		nutrient_case=true
		break
	check(nutrient_case,"finite soil depletion case available")
	check(game.apply_snapshot(snapshot),"formal snapshot round trip")
	w=game.ecology
	check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute) and w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"food and residue ledgers valid after restore")
	check(w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,w.environment_enabled,w.soil),"habitat resource balance valid after restore")
	check(w.Materials.valid_balance(w,w.animals,w.caves,w.totals),"material balance valid after restore")
	check(w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves),"ambient energy balance valid after restore")
	var restored:Dictionary=game.snapshot()
	var same_resources:bool=snapshot.ecology.resources.size()==restored.ecology.resources.size()
	for id in snapshot.ecology.resources:
		var before_resource:Dictionary=snapshot.ecology.resources[id]
		var after_resource:Dictionary=restored.ecology.resources.get(id,{})
		if after_resource.is_empty() or not same_saved_value(before_resource.get("cell",[]),after_resource.get("cell",[])) or int(before_resource.get("stock",-1))!=int(after_resource.get("stock",-2)) or int(before_resource.get("capacity",-1))!=int(after_resource.get("capacity",-2)):
			same_resources=false
			break
	check(same_resources,"all resource IDs, cells, stocks and capacities survive in-memory reload")
	var same_totals:bool=true
	for id in snapshot.ecology.totals:
		if not same_saved_value(snapshot.ecology.totals[id],restored.ecology.totals.get(id)): same_totals=false; break
	check(same_totals and snapshot.ecology.totals.size()==restored.ecology.totals.size(),"all saved food and resource totals survive in-memory reload")
	await natural_acceptance(game)
	finish(game)
