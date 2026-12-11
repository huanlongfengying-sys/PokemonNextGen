extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
var w:Variant
var counts:Dictionary={}
var eaters:Dictionary={}
var drinks:Dictionary={}
var meal_types:Dictionary={}
var deaths:Array=[]
var ends:Dictionary={}
var severe:Dictionary={}
var initial:Dictionary={}
var start_minute:int
var initial_births:int
var initial_deaths:int
var wall_start:int
func _initialize():call_deferred("run")
func receipt(e:Dictionary):
	var k:String=e.kind
	counts[k]=int(counts.get(k,0))+1
	var a:Dictionary=w.animals.get(e.uid,{})
	if k in ["eat_seed","eat_leaf","nectar","meat_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","waste_eaten","aquatic_grazed"]:
		eaters[e.uid]=true
		var typ:String=str(e.data.get("source_kind",e.data.get("food_kind",k)))
		meal_types[typ]=int(meal_types.get(typ,0))+1
	if k=="drink":drinks[e.uid]=true
	if k=="hunt_ended":
		var reason:String=str(e.data.get("reason","unknown"));ends[reason]=int(ends.get(reason,0))+1
	if k=="death":
		var d:Dictionary={"uid":e.uid,"species":a.get("species_id",e.data.get("species","")),"cause":e.data.get("cause","unknown"),"minute":e.minute,"hunger":a.get("hunger"),"thirst":a.get("thirst"),"hp":a.get("hp"),"initial":initial.get(e.uid,{})}
		deaths.append(d);print("AUDIT_DEATH ",JSON.stringify(d))
func census()->Dictionary:
	var live:=0;var eggs:=0;var hunger95:=0;var thirst95:=0;var hunger70:=0;var low_energy:=0;var sum_h:=0.0;var sum_t:=0.0
	var species:Dictionary={};var families:Dictionary={};var cave:Dictionary={};var stocks:Dictionary={};var berries:=0;var berry_plants:=0;var minerals:=0;var seep:=0;var floors:=0;var bounds:=true;var adults:=0;var mating_ready:=0
	var worst:Array=[]
	for a in w.animals.values():
		if not a.alive:continue
		live+=1;eggs+=int(a.is_egg)
		species[a.species_id]=int(species.get(a.species_id,0))+1
		var f:String=w.PopulationLimit.family(w,a);families[f]=int(families.get(f,0))+1
		if a.has("underground"):cave[a.species_id]=int(cave.get(a.species_id,0))+1
		if a.is_egg:continue
		hunger95+=int(a.hunger>=95);hunger70+=int(a.hunger>=70);thirst95+=int(a.thirst>=95);low_energy+=int(a.energy<12)
		sum_h+=float(a.hunger);sum_t+=float(a.thirst)
		adults+=int(w.Profiles.stage(a,"adult"))
		mating_ready+=int(w.Courtship.ready(w,a))
		if a.hunger>=95 or a.thirst>=95:worst.append({"uid":a.uid,"species":a.species_id,"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"hp":a.hp,"activity":a.activity,"cell":a.cell,"initial":initial.get(a.uid,{})})
	for r in w.resources.values():
		stocks[r.kind]=int(stocks.get(r.kind,0))+int(r.stock)
		if r.stock<0 or r.stock>r.capacity:bounds=false
		if w.Entities.Berries.is_plant(r):berry_plants+=1;berries+=int(r.environment.products.fruit)
		if r.kind in ["ore","rock"]:minerals+=w.Materials.source_stock(w,r,"stone")
	for c in w.caves.values():
		floors+=c.tiles.size();seep+=int(c.get("seep_stock",0))
		for t in c.tiles.values():minerals+=int(t.get("mineral",0))
	return {"minute":w.minute,"live":live,"eggs":eggs,"families":families.size(),"species":species,"hunger95":hunger95,"hunger70":hunger70,"thirst95":thirst95,"low_energy":low_energy,"avg_hunger":sum_h/maxi(1,live-eggs),"avg_thirst":sum_t/maxi(1,live-eggs),"adult":adults,"mating_ready":mating_ready,"cave_residents":cave,"caves":w.caves.size(),"cave_floors":floors,"seep":seep,"stocks":stocks,"berry_plants":berry_plants,"berries":berries,"minerals":minerals,"bounds":bounds,"severe":worst}
func ledger(first:Dictionary,last:Dictionary)->Dictionary:
	var owners:Dictionary=w.animals.duplicate();owners.merge(w.population_retired,false)
	return {"population":last.live==first.live+int(w.totals.births)-initial_births-int(w.totals.deaths)+initial_deaths,"bounds":last.bounds,"water":w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"meat":w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"residue":w.Waste.valid(owners,w.soil,w.totals,w.environment_enabled),"materials":w.Materials.valid_balance(w,w.animals,w.caves,w.totals),"ambient":w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves)}
func run():
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty():print("AUDIT_NO_SNAPSHOT");quit(2);return
	var s:Dictionary=rows[0].state;var id:String=s.regional_world.active
	w=S.restore_native(id,s.ecology,S.known_ids(s.ecology,s.regional_world.dormant))
	if w==null:print("AUDIT_RESTORE_FAIL");quit(2);return
	var revision:Variant=rows[0].get("revision");var dormant:int=s.regional_world.dormant.size()
	rows.clear();s={}
	start_minute=w.minute;initial_births=int(w.totals.births);initial_deaths=int(w.totals.deaths)
	for a in w.animals.values():
		if a.alive:initial[a.uid]={"hunger":a.hunger,"thirst":a.thirst,"hp":a.hp,"energy":a.energy,"species":a.species_id}
	var first:=census();print("AUDIT_START ",JSON.stringify({"revision":revision,"region":id,"dormant_excluded":dormant,"baseline":first,"ledgers":ledger(first,first)}))
	w.ecology_receipt.connect(receipt)
	wall_start=Time.get_ticks_msec();var last_minute:int=w.minute;var heartbeat:=wall_start
	# Bounded short observation of the existing active ecology only.
	# No time jumps, no spawned fixture animals, no injected resources.
	while w.minute<start_minute+60 and Time.get_ticks_msec()-wall_start<65000:
		var n:int=mini(240,w.realtime_clock_steps()-w.rt_subtick)
		w.advance_realtime(maxf(w.Motor.DT,float(n)*w.Motor.DT-w.rt_fraction),0,n)
		if w.minute>last_minute and not w.biology_pending():
			for a in w.animals.values():
				if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95):
					severe[a.uid]=int(severe.get(a.uid,0))+w.minute-last_minute
			last_minute=w.minute
		if Time.get_ticks_msec()-heartbeat>=10000:
			heartbeat=Time.get_ticks_msec()
			print("AUDIT_PROGRESS ",JSON.stringify({"minutes":w.minute-start_minute,"deaths":deaths.size(),"feeders":eaters.size(),"drinkers":drinks.size(),"counts":counts}))
			await process_frame
	while w.biology_pending():w.advance_biology(0)
	var final:=census();var checks:=ledger(first,final)
	for row in final.severe:
		var a:Dictionary=w.animals[row.uid];var here:Vector2i=w.pos(a.cell)
		var info:Dictionary={"uid":a.uid,"species":a.species_id,"diet":w.Profiles.get_profile(a).get("diet",""),"wet":w.Profiles.aquatic_resident(a),"status":a.status,"hunger":a.hunger,"energy":a.energy,"activity":a.activity,"target":a.target,"point":str(w.Motor.point3(w,a)),"search":a.get("forage_search",{}),"walk":a.get("rt_walk",{}),"space":a.get("rt_space",{}),"air":a.get("rt_air",[]),"retry":a.get("space_goal_retry",0),"reject":a.get("space_rejected_goal",[]),"food_nearest":999,"fruit_nearest":999}
		for kind in ["berry","shrub","tree"]:
			for key in w.indexed_resource_ids(kind,here,32):
				var r:Dictionary=w.resources[key]
				var amount:int=r.stock if kind=="berry" else int(r.get("environment",{}).get("products",{}).get("fruit",0))
				if amount<=0:continue
				if w.Entities.Berries.is_plant(r) or kind=="berry":info.food_nearest=mini(info.food_nearest,w.distance(here,w.pos(r.cell)))
				else:info.fruit_nearest=mini(info.fruit_nearest,w.distance(here,w.pos(r.cell)))
		if info.wet:
			var routes:Dictionary=w.FoodSearch.Reach.water_routes(w,here,w.ground_blockers(a.uid),56,a)
			var available:=0;var compatible:=0;var nearest:=999;var stock:=0
			for q in routes:
				var r:Dictionary=w.resources.get(w.resource_at(q),{})
				if r.get("kind")!="aquatic" or r.stock<=0:continue
				available+=1
				if not w.Entities.More.water_food_compatible(w,a,r):continue
				compatible+=1;stock+=int(r.stock);nearest=mini(nearest,w.distance(here,q))
			info.merge({"reachable_water_cells":routes.size(),"food_patches":available,"compatible_patches":compatible,"compatible_stock":stock,"compatible_nearest":nearest,"profitable_patches":w.Entities.More.water_food_choice(w,a,routes).size()})
		print("AUDIT_SEVERE ",JSON.stringify(info))
	var copy=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())),w.get_meta("regional_known_ids",{}))
	var restored:bool=copy!=null;copy=null
	var severe_minutes:=0
	for n in severe.values():severe_minutes+=int(n)
	print("AUDIT_RESULT ",JSON.stringify({"revision":revision,"region":id,"minutes":w.minute-start_minute,"wall_ms":Time.get_ticks_msec()-wall_start,"first":first,"final":final,"counts":counts,"meal_types":meal_types,"unique_feeders":eaters.size(),"unique_drinkers":drinks.size(),"deaths":deaths,"hunt_ends":ends,"severe_actor_minutes":severe_minutes,"severe_actors":severe.size(),"ledgers":checks,"restore":restored,"birth_delta":int(w.totals.births)-initial_births,"death_delta":int(w.totals.deaths)-initial_deaths}))
	quit(0 if restored and checks.values().all(func(v):return v) and w.minute>start_minute else 1)
