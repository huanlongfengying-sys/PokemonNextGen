extends SceneTree
## The actual formal scene, memory-only. No synthetic meals, leisure starts,
## forced needs or alternate save. Wall-clock bound is reported as incomplete.
var modes:Dictionary={}
var actions:Dictionary={}
var foods:Dictionary={}
var deaths:Dictionary={}
var last_minute:=-1
var severe_hunger:=0
var severe_thirst:=0
var bad:=0
var start:int
var progress:Array=[]
func _initialize()->void: call_deferred("run")
func count(w,key:String)->int: return int(w.totals.get(key,0))
func stock(w,k:String)->int:
	var n:=0
	for r in w.resources.values():
		if r.kind==k: n+=int(r.stock)
	return n
func collect(w)->void:
	if w.minute==last_minute or w.biology_pending(): return
	last_minute=w.minute
	for a in w.animals.values():
		actions[a.activity]=int(actions.get(a.activity,0))+1
		if a.alive and not a.is_egg:
			if a.hunger>=95: severe_hunger+=5
			if a.thirst>=95: severe_thirst+=5
func record(e:Dictionary)->void:
	if e.kind in ["leisure_completed","game_completed"] and e.data.get("role","performer")!="watcher":
		var mode:String=e.data.get("mode","")
		if preload("res://runtime/ecology/ecology_leisure.gd").MODES.has(mode):modes[mode]=int(modes.get(mode,0))+1
	if e.kind in ["eat_leaf","eat_seed","nectar","meat_eaten","waste_eaten","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit","drink"]:
		foods[e.kind]=int(foods.get(e.kind,0))+1
	if e.kind=="death":
		var cause:String=e.data.get("cause","unknown")
		deaths[cause]=int(deaths.get(cause,0))+1
func report(w)->Dictionary:
	var living:=0; var eggs:=0; var species:Dictionary={}; var needs:Dictionary={}; var movers:=0
	for a in w.animals.values():
		if a.alive:
			living+=1
			if a.is_egg: eggs+=1
			else: species[a.species_id]=int(species.get(a.species_id,0))+1
			if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air"): movers+=1
			if not a.is_egg:
				var diet:String=w.Profiles.get_profile(a).get("diet","")
				var d:Dictionary=needs.get(diet,{"n":0,"hunger_max":0.0,"thirst_max":0.0})
				d.n+=1; d.hunger_max=maxf(d.hunger_max,a.hunger); d.thirst_max=maxf(d.thirst_max,a.thirst); needs[diet]=d
	var missing:Array=[]
	for m in w.Leisure.MODES:
		if not modes.has(m): missing.append(m)
	return {"minute":w.minute,"subtick":w.rt_subtick,"wall_ms":Time.get_ticks_msec()-start,"living":living,"eggs":eggs,"species_alive":species.size(),"actors":w.animals.size(),"movers":movers,"duels":w.duels.size(),"needs_by_diet":needs,"severe_hunger_actor_minutes":severe_hunger,"severe_thirst_actor_minutes":severe_thirst,"food_receipts":foods,"death_causes":deaths,"completed_leisure":modes,"missing_leisure":missing,"observed_actions":actions.keys(),"water":stock(w,"water"),"leaf":stock(w,"tree"),"seed":stock(w,"seed"),"flower":stock(w,"flower"),"meat_balance":w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"residue_balance":w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled),"material_balance":w.Materials.valid_balance(w,w.animals,w.caves,w.totals),"ambient_balance":w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves)}
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.input_enabled=false; game.ecology_clock_enabled=false
	root.add_child(game); await process_frame
	var w=game.ecology
	if w==null or not w.initialized or not preload("res://tools/qa_formal_founder_policy.gd").valid(w): print("JOINT_SETUP_FAIL"); quit(1); return
	game.set_process(false)
	w.ecology_receipt.connect(record)
	start=Time.get_ticks_msec()
	var seconds:=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="): seconds=clampi(int(arg.substr(8)),10,600)
	var last_report:=0
	var perf_start:=Time.get_ticks_usec()
	var frames:=0
	var initial_step:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
	while Time.get_ticks_msec()-start<seconds*1000 and w.minute<4320:
		# Drive the real scene's region coordinator alongside the native
		# 60 Hz clock. A synchronous ownership transaction must not be
		# overtaken by manually advancing its source model.
		if not game.region_wild_pending.is_empty():game.pump_wild_transition()
		if game.ecology!=w:
			w=game.ecology
			w.ecology_receipt.connect(record)
		if not game.busy:
			w.advance_realtime(1.0)
			collect(w)
			game.pump_region_migration(0.1)
			if game.region_offscreen_enabled and game.region_wild_pending.is_empty():game.pump_region_background(0.1)
		frames+=1
		if game.busy or game.region_worker.active():await process_frame
		if Time.get_ticks_msec()-start-last_report>=5000:
			last_report=Time.get_ticks_msec()-start
			print("JOINT_PROGRESS ",JSON.stringify(report(w)))
			await process_frame
	var processed:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick-initial_step
	var real_seconds:float=float(Time.get_ticks_usec()-perf_start)/1000000.0
	var out:=report(w); out.processed_steps=processed; out.simulated_seconds_per_wall_second=processed/60.0/maxf(0.001,real_seconds); out.long_target_minutes=4320; out.long_complete=w.minute>=4320
	print("JOINT_RESULT ",JSON.stringify(out))
	# Check the complete production envelope, including all committed remote
	# identities, rather than constructing a model without its region ID.
	var snapshot:Dictionary=game.snapshot()
	var pending:bool=not game.region_wild_pending.is_empty() or game.busy
	var restored:bool=not pending and game.apply_snapshot(JSON.parse_string(JSON.stringify(snapshot)))
	print("JOINT_REGION_STATUS ",JSON.stringify({"remote_regions":snapshot.get("regional_world",{}).get("dormant",{}).size(),"pending":pending,"background_failures":game.region_background_failures,"remote_transfers":game.region_remote_transfers}))
	print("JOINT_RESTORE ",restored)
	root.remove_child(game);game.free()
	quit(0 if out.long_complete and modes.size()>=36 and out.meat_balance and out.residue_balance and out.material_balance and out.ambient_balance and restored and out.simulated_seconds_per_wall_second>=10.0 and severe_hunger==0 and severe_thirst==0 else 1)
