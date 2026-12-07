extends SceneTree
## Independent acceptance, production clock and entities, no need injection.
const W=preload("res://runtime/ecology/caterpie_world.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
var meals:Dictionary={}
var deaths:Dictionary={}
var transitions:Dictionary={}
var required:Dictionary={}
var severe:Dictionary={}
var initial_families:Dictionary={}
var last_minute:int=-1
var last_day:int=0
var initial:int=0
var bad:int=0
func _initialize()->void: call_deferred("run")
func make()->W:
	var w:=W.new()
	w.configure_kanto_test_profile(true); w.formal_predation_enabled=true; w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
	return w
func record(w,e:Dictionary)->void:
	var k:String=e.kind
	var a:Dictionary=w.animals.get(e.uid,{})
	if k=="feed_chick": a=w.animals.get(e.data.get("child",""),{})
	var id:String=a.get("species_id",e.data.get("species",""))
	if k in ["eat_leaf","eat_seed","nectar","meat_eaten","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","feed_chick"] and id!="":
		var row:Dictionary=meals.get(id,{})
		row[k]=int(row.get(k,0))+1; meals[id]=row
	if k=="death":
		var cause:String=e.data.get("cause","unknown")
		deaths[id+":"+cause]=int(deaths.get(id+":"+cause,0))+1
	if k in ["egg_laid","hatch","evolution","hunt_started","meat_eaten","forage_search_started"]: transitions[k]=int(transitions.get(k,0))+1
func observe(w)->void:
	if w.minute==last_minute or w.biology_pending(): return
	last_minute=w.minute
	for a in w.animals.values():
		if not a.alive or a.is_egg: continue
		var p:Dictionary=w.Profiles.get_profile(a)
		if float(p.get("hunger_rate",0))>0: required[a.species_id]=true
		if a.hunger>=95 or a.thirst>=95: severe[a.species_id]=int(severe.get(a.species_id,0))+5
func report(w)->Dictionary:
	var pop:Dictionary={}; var families:Dictionary={}; var alive:int=0; var eggs:int=0; var bounds:bool=true
	for a in w.animals.values():
		if not a.alive: continue
		alive+=1
		var family:String=w.Profiles.get_profile(a).get("tribe_family",a.species_id)
		families[family]=int(families.get(family,0))+1
		if a.is_egg: eggs+=1
		else: pop[a.species_id]=int(pop.get(a.species_id,0))+1
	for r in w.resources.values():
		if r.stock<0 or r.stock>r.capacity: bounds=false
	var missing:Array=[]; var lost:Array=[]
	for id in required:
		if not meals.has(id): missing.append(id)
	for id in initial_families:
		if not families.has(id): lost.append(id)
	missing.sort(); lost.sort()
	return {"minute":w.minute,"living":alive,"eggs":eggs,"species":pop,"families":families,"missing_meals":missing,"lost_families":lost,"meals":meals,"deaths":deaths,"transitions":transitions,"severe_actor_minutes":severe,"resource_bounds":bounds,"meat_balance":w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"residue_balance":w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"habitat_balance":w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,w.environment_enabled,w.soil),"material_balance":w.Materials.valid_balance(w,w.animals,w.caves,w.totals),"ambient_balance":w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves)}
func run()->void:
	var seconds:int=90; var days:int=3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="): seconds=maxi(10,int(arg.substr(8)))
		if arg.begins_with("days="): days=maxi(2,int(arg.substr(5)))
	var w:=make(); w.setup()
	if not w.initialized or not w.KantoTrialMap.install_founders(w): print("FOOD_WEB_SETUP_FAIL"); quit(2); return
	initial=w.animals.size()
	var wet:int=0; var fed:int=0; var hunters:int=0; var matched:int=0; var plants:int=0
	for r in w.resources.values():
		if r.kind=="aquatic": plants+=1
	for a in w.animals.values():
		var p:Dictionary=w.Profiles.get_profile(a)
		initial_families[p.get("tribe_family",a.species_id)]=true
		if not w.Profiles.aquatic_resident(a): continue
		var here:Vector2i=w.pos(a.cell); var prior:Dictionary=Reach.water_routes(w,here,{},64)
		if p.get("diet","")=="grass":
			wet+=1
			for q in prior:
				var r:Dictionary=w.resources.get(w.resource_at(q),{})
				if r.get("kind","")=="aquatic" and r.stock>0: fed+=1; break
		if w.Profiles.hunts(a):
			hunters+=1
			for prey in w.animals.values():
				if prior.has(w.pos(prey.cell)) and w.Profiles.prey_for(a,prey): matched+=1; break
	print("FOOD_WEB_INITIAL ",JSON.stringify({"founders":initial,"families":initial_families.size(),"aquatic_plants":plants,"aquatic_grazers":wet,"reachable_grazers":fed,"aquatic_hunters":hunters,"reachable_hunters":matched}))
	w.ecology_receipt.connect(func(e):record(w,e))
	var start:int=Time.get_ticks_msec(); var progress:int=start
	while w.minute<days*1440 and Time.get_ticks_msec()-start<seconds*1000:
		w.advance_realtime(4.0)
		observe(w)
		if w.minute>=1440*(last_day+1) and not w.biology_pending():
			last_day+=1; print("FOOD_WEB_DAY ",last_day," ",JSON.stringify(report(w)))
		if Time.get_ticks_msec()-progress>=10000:
			progress=Time.get_ticks_msec(); print("FOOD_WEB_PROGRESS minute=",w.minute," meal_species=",meals.size()," severe_species=",severe.size())
			await process_frame
	var out:=report(w)
	out.population_balance=int(out.living)==initial+int(w.totals.births)-int(w.totals.deaths)
	out.target_minutes=days*1440; out.completed=w.minute>=days*1440; out.wall_ms=Time.get_ticks_msec()-start
	var copy:=make(); out.restore=copy.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
	print("FOOD_WEB_RESULT ",JSON.stringify(out))
	quit(0 if out.completed and out.restore and fed==wet and matched==hunters and out.missing_meals.is_empty() and out.lost_families.is_empty() and out.population_balance and out.resource_bounds and out.meat_balance and out.residue_balance and out.habitat_balance and out.material_balance and out.ambient_balance and severe.is_empty() else 1)
