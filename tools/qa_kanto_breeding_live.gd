extends SceneTree
const World=preload("res://runtime/ecology/caterpie_world.gd")
const Rules=preload("res://runtime/ecology/ecology_kanto_rules.gd")
var failed:Array=[]
var checks:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed.append(label)
		push_error(label)

func fixture(first:String,first_sex:String,second:String,second_sex:String,water:bool=false,egg_seed:int=0,expected_egg:String="")->void:
	var w=World.new(); w.configure_kanto_test_profile()
	var bird:bool=first in ["PIDGEY","SPEAROW","FEAROW","PIDGEOT","PIDGEOTTO"]
	w.environment_enabled=true; w.caves_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true
	w.continuous_ground_enabled=not bird; w.continuous_space_enabled=not bird; w.setup()
	check(w.initialized,"world starts "+first+"/"+second)
	if not w.initialized: return
	var empty_copy=World.new(); empty_copy.configure_kanto_test_profile()
	empty_copy.environment_enabled=true; empty_copy.caves_enabled=true; empty_copy.spatial_motion_enabled=true; empty_copy.size_variation_enabled=true
	empty_copy.continuous_ground_enabled=not bird; empty_copy.continuous_space_enabled=not bird; empty_copy.setup()
	check(empty_copy.restore(w.snapshot()),"baseline reload")
	var source:Dictionary={}; var second_source:Dictionary={}; var sites:Array=[]
	for r in w.resources.values():
		if (r.kind=="aquatic")!=water or (bird and r.kind!="seed") or int(r.stock)<=0: continue
		var candidate:Array=w.Courtship.kanto_sites(w,r)
		if candidate.size()<2: continue
		var start_a:Vector2i=candidate[0]; var start_b:Vector2i=candidate[1]
		if start_a==start_b: continue
		if bird:
			for another in w.resources.values():
				if another.id==r.id or another.kind!="seed" or another.stock<20 or w.distance(w.pos(r.cell),w.pos(another.cell))>10: continue
				var other_sites:Array=w.Courtship.kanto_sites(w,another)
				if other_sites.is_empty(): continue
				second_source=another; candidate[1]=other_sites[0]; break
			if second_source.is_empty(): continue
		source=r; sites=candidate; break
	check(not source.is_empty(),"physical venue "+first+"/"+second)
	if source.is_empty(): return
	var start_a:Vector2i=sites[0]; var start_b:Vector2i=sites[1]
	if water:
		var distant:Array=[]
		for cell in w.water_cells.values():
			var p:Vector2i=w.pos(cell)
			var nearest:=999
			for resource in w.resources.values():
				if resource.kind=="aquatic" and resource.stock>0: nearest=mini(nearest,w.distance(p,w.pos(resource.cell)))
			if nearest>=2 and nearest<=6 and not w.Courtship.water_path(w,p,sites[0]).is_empty(): distant.append(p)
		if distant.size()>=2: start_a=distant[0]; start_b=distant[1]
	var first_id:String=w.spawn(first,start_a,first_sex)
	var second_id:String=w.spawn(second,start_b,second_sex)
	check(first_id!="" and second_id!="","legal parent bodies spawn "+first+"/"+second)
	if first_id=="" or second_id=="": return
	var a:Dictionary=w.animals[first_id]; var b:Dictionary=w.animals[second_id]
	if egg_seed>0: w.rng.seed=egg_seed
	for p in [a,b]:
		p.age=maxi(int(p.age),w.Reproduction.ready_age(p)); p.stage_age=p.age; p.hunger=10; p.thirst=10; p.energy=95; p.sleep_pressure=0; p.activity="rest"
	if bird:
		var stock:int=source.stock; var second_stock:int=second_source.stock
		for p in [a,b]:
			var feeding:Dictionary=source if p.uid==a.uid else second_source
			for feed in range(20):
				if int(p.get("seed_eaten",0))>=20: break
				p.hunger=70
				w.eat(p,"seed",{"id":feeding.id,"goal":w.pos(p.cell)})
			p.hunger=10; p.activity="rest"
		if not (source.stock<stock and second_source.stock<second_stock and int(a.get("seed_eaten",0))>=20 and int(b.get("seed_eaten",0))>=20): print("SEED_DIAG ",stock," -> ",source.stock," / ",second_stock," -> ",second_source.stock," eaten=",a.get("seed_eaten",0),"/",b.get("seed_eaten",0))
		check(source.stock<stock and second_source.stock<second_stock and int(a.get("seed_eaten",0))>=20 and int(b.get("seed_eaten",0))>=20,"finite seed meals mature bird parents")
	check(w.Courtship.ready(w,a) and w.Courtship.ready(w,b),"native species-specific maturity "+first+"/"+second)
	check(empty_copy.restore(w.snapshot()),"parent fixture reload")
	check(Rules.pair_supported(w.kanto_catalog,a,b),"native pair "+first+"/"+second)
	check(w.Courtship.kanto_plan(w,a,b),"physical courtship plan "+first+"/"+second)
	check(empty_copy.restore(w.snapshot()),"courtship in flight reload")
	if a.courtship.is_empty(): return
	var original_a:Vector2i=w.pos(a.cell); var original_b:Vector2i=w.pos(b.cell)
	var traveled:=false
	for minute_step in range(40):
		w.minute+=5
		w.Courtship.kanto_tick(w)
		for p in [a,b]:
			for substep in range(500):
				if p.has("rt_walk"):w.Motor.advance_walk(w,p)
				elif p.has("rt_space"):w.Motor.advance_space(w,p)
				elif p.has("rt_air"):w.Motor.recover_air(w,p)
				else:break
		if w.pos(a.cell)!=original_a or w.pos(b.cell)!=original_b: traveled=true
		if int(w.totals.births)>0: break
	if int(w.totals.births)<=0: print("BREED_DIAG ",first," ",second," minute=",w.minute," a=",a.courtship," b=",b.courtship," cells=",a.cell,"/",b.cell," events=",w.events.filter(func(e):return e.kind.begins_with("courtship") or e.kind.begins_with("egg_lay")))
	check(int(w.totals.births)>0,"physical courtship clutch "+first+"/"+second)
	if int(w.totals.births)<=0: return
	check(traveled,"parents physically travel to venue "+first+"/"+second)
	var laid:Array=w.events.filter(func(e):return e.kind=="egg_laid")
	check(laid.size()==int(w.totals.births) and laid.all(func(e):return e.data.get("parents",[])==[first_id,second_id]),"all egg receipts and lineage "+first+"/"+second)
	var egg_id:String=laid[0].uid; var egg:Dictionary=w.animals[egg_id]
	if expected_egg!="": check(egg.species_id==expected_egg,"exact offspring branch "+first+"/"+second)
	check(egg.is_egg and egg.parents==[first_id,second_id] and w.resources.has(laid[0].data.venue),"live egg at venue "+first+"/"+second)
	var snap:Dictionary=w.snapshot(); var restored=World.new(); restored.configure_kanto_test_profile()
	restored.environment_enabled=true; restored.caves_enabled=true; restored.spatial_motion_enabled=true; restored.size_variation_enabled=true
	restored.continuous_ground_enabled=not bird; restored.continuous_space_enabled=not bird; restored.setup()
	check(restored.restore(snap),"persisted reload "+first+"/"+second)
	if not restored.animals.has(egg_id): return
	check(restored.animals[egg_id].parents==[first_id,second_id] and restored.animals[egg_id].is_egg,"lineage survives reload "+first+"/"+second)
	var hatched:=false
	for step in range(ceili(float(w.Reproduction.incubation(egg))/5.0)+80):
		restored.minute+=5
		restored.tick_animal(restored.animals[egg_id])
		if not restored.animals[egg_id].is_egg: hatched=true; break
	check(hatched and restored.events.any(func(e):return e.kind=="hatch" and e.uid==egg_id),"actual hatch receipt "+first+"/"+second)
	check(restored.animals[egg_id].parents==[first_id,second_id],"hatch ancestry "+first+"/"+second)
	print("BREED_CLASS ",first," ",second," egg=",egg.species_id," traveled=",traveled," hatch=",hatched)

func _initialize()->void:
	if "ditto_debug" in OS.get_cmdline_user_args():
		fixture("DITTO","GENDERLESS","EEVEE","MALE")
		print("KANTO_BREEDING_LIVE_CHECKS ",checks," failed=",failed)
		quit(0 if failed.is_empty() else 1); return
	if "water_debug" in OS.get_cmdline_user_args():
		fixture("MAGIKARP","FEMALE","MAGIKARP","MALE",true)
		print("KANTO_BREEDING_LIVE_CHECKS ",checks," failed=",failed)
		quit(0 if failed.is_empty() else 1); return
	if "bird_debug" in OS.get_cmdline_user_args():
		fixture("PIDGEY","FEMALE","SPEAROW","MALE")
		print("KANTO_BREEDING_LIVE_CHECKS ",checks," failed=",failed)
		quit(0 if failed.is_empty() else 1); return
	if "nido_debug" in OS.get_cmdline_user_args():
		fixture("NIDORANfE","FEMALE","NIDORANmA","MALE",false,1,"NIDORANmA")
		fixture("NIDORANfE","FEMALE","NIDORANmA","MALE",false,2,"NIDORANfE")
		print("KANTO_BREEDING_LIVE_CHECKS ",checks," failed=",failed)
		quit(0 if failed.is_empty() else 1); return
	if "class_debug" in OS.get_cmdline_user_args():
		fixture("PIDGEY","FEMALE","SPEAROW","MALE")
		fixture("GEODUDE","FEMALE","GEODUDE","MALE")
		fixture("CLEFAIRY","FEMALE","CLEFAIRY","MALE")
		print("KANTO_BREEDING_LIVE_CHECKS ",checks," failed=",failed)
		quit(0 if failed.is_empty() else 1); return
	fixture("EEVEE","FEMALE","EEVEE","MALE")
	fixture("EEVEE","FEMALE","MEOWTH","MALE")
	fixture("DITTO","GENDERLESS","EEVEE","MALE")
	fixture("DITTO","GENDERLESS","MAGNEMITE","GENDERLESS")
	fixture("NIDORANfE","FEMALE","NIDORANmA","MALE",false,1,"NIDORANmA")
	fixture("NIDORANfE","FEMALE","NIDORANmA","MALE",false,2,"NIDORANfE")
	fixture("MAGIKARP","FEMALE","MAGIKARP","MALE",true)
	fixture("CATERPIE","FEMALE","WEEDLE","MALE")
	fixture("PIDGEY","FEMALE","SPEAROW","MALE")
	fixture("BULBASAUR","FEMALE","ODDISH","MALE")
	fixture("ABRA","FEMALE","MACHOP","MALE")
	fixture("GRIMER","FEMALE","GASTLY","MALE")
	fixture("GEODUDE","FEMALE","GEODUDE","MALE")
	fixture("BULBASAUR","FEMALE","CHARMANDER","MALE")
	fixture("SQUIRTLE","FEMALE","PSYDUCK","MALE")
	fixture("TENTACOOL","FEMALE","SHELLDER","MALE",true)
	fixture("CHARMANDER","FEMALE","EKANS","MALE")
	fixture("CLEFAIRY","FEMALE","CLEFAIRY","MALE")
	print("KANTO_BREEDING_LIVE_CHECKS ",checks," failed=",failed)
	if failed.is_empty(): print("KANTO_BREEDING_LIVE_OK")
	quit(0 if failed.is_empty() else 1)
