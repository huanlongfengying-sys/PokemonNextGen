extends SceneTree
## Scope acceptance on the production v3 scene. No save file is opened.
## A technical receipt or pose alone cannot satisfy the visual review gate.
const Profiles = preload("res://runtime/ecology/ecology_profiles.gd")
const Body = preload("res://runtime/ecology/ecology_body.gd")
const Actions = preload("res://runtime/ecology/ecology_actions.gd")
const Leisure = preload("res://runtime/ecology/ecology_leisure.gd")
const REQUIRED_FOOD = ["eat_leaf", "eat_seed", "nectar", "meat_eaten", "waste_eaten", "absorb_charge", "absorb_gas", "absorb_life_energy", "absorb_root_light", "absorb_fruit", "drink"]
const RETIRED = ["ARTICUNO", "ZAPDOS", "MOLTRES", "MEWTWO", "MEW"]
var failures:Array[String] = []
var foods:Dictionary = {}
var actions:Dictionary = {}
var modes:Dictionary = {}
var deaths:Dictionary = {}
var hunters:Dictionary = {}
var aquatic_food:Dictionary = {}
var last_event:Dictionary = {}
var last_minute:int = -1
var severe_hunger:int = 0
var severe_thirst:int = 0
var bounds_ok:bool = true
var conservation_ok:bool = true
var samples:int = 0
var known_actions:Dictionary = {}

func _initialize()->void: call_deferred("run")

func require(ok:bool, label:String)->void:
	if not ok:
		failures.append(label)
		push_error("SCOPE_FAIL " + label)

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

func same_saved_resource(before:Dictionary,after:Dictionary)->bool:
	if after.is_empty(): return false
	var old_cell:Array=before.get("cell",[])
	var new_cell:Array=after.get("cell",[])
	return old_cell.size()==2 and new_cell.size()==2 and int(old_cell[0])==int(new_cell[0]) and int(old_cell[1])==int(new_cell[1]) and int(before.get("stock",-1))==int(after.get("stock",-2)) and int(before.get("capacity",-1))==int(after.get("capacity",-2))

func balance(w)->bool:
	if not w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute): return false
	if not w.Waste.valid(w.animals,w.soil,w.totals,w.environment_enabled): return false
	if not w.Entities.More.valid(w,w.resources,w.water_cells,w.totals,w.environment_enabled,w.soil): return false
	if not w.Materials.valid_balance(w,w.animals,w.caves,w.totals): return false
	if not w.AmbientTransport.valid(w,w.ambient_energy,w.totals,w.soil,w.water_cells,w.environment_enabled,w.ambient_minute,w.minute,w.events,w.resources,w.caves): return false
	return true

func observe(w)->void:
	if w.minute==last_minute or w.biology_pending(): return
	last_minute=w.minute
	samples+=1
	for a in w.animals.values():
		if not a.alive or a.is_egg: continue
		if a.hunger>=95: severe_hunger+=5
		if a.thirst>=95: severe_thirst+=5
		if known_actions.has(a.activity): actions[a.activity]=true
	for r in w.resources.values():
		if r.stock<0 or r.stock>r.capacity: bounds_ok=false
	if w.minute%30==0 and not balance(w): conservation_ok=false
	var first:int=0
	if not last_event.is_empty():
		for i in range(w.events.size()-1,-1,-1):
			if is_same(w.events[i],last_event): first=i+1; break
	for i in range(first,w.events.size()):
		var e:Dictionary=w.events[i]
		var kind:String=str(e.kind)
		if kind in REQUIRED_FOOD:
			foods[kind]=int(foods.get(kind,0))+1
			var actor:Dictionary=w.animals.get(e.uid,{})
			if not actor.is_empty() and Profiles.aquatic_resident(actor): aquatic_food[kind]=int(aquatic_food.get(kind,0))+1
		if kind in ["leisure_completed","game_completed"] and e.data.get("role","performer")!="watcher":
			var mode:String=str(e.data.get("mode",""))
			if Leisure.MODES.has(mode): modes[mode]=true
		if kind=="death": deaths[str(e.data.get("cause","unknown"))]=true
		if kind=="hunt_started": hunters[str(e.uid)]=true
		if known_actions.has(kind): actions[kind]=true
	if not w.events.is_empty(): last_event=w.events.back()

func run()->void:
	var main:String=str(ProjectSettings.get_setting("application/run/main_scene"))
	require(main=="res://runtime/formal_ecology.tscn","formal v3 is the production entry")
	if not failures.is_empty(): quit(1); return
	var game=load(main).instantiate()
	game.autosave_enabled=false
	game.input_enabled=false
	game.ecology_clock_enabled=false
	root.add_child(game)
	await process_frame
	if game.ecology==null or not game.ecology.initialized:
		require(false,"formal scene initialized")
		quit(1); return
	game.set_process(false)
	var w=game.ecology
	for action in Actions.action_ids(): known_actions[action]=true
	require(w.map_width==384 and w.map_height==288 and preload("res://tools/qa_formal_founder_policy.gd").valid(w),"384x288 / current unmodified founders")
	var families:Dictionary={}
	var bodies:Dictionary={}
	var active:int=0
	for id in Profiles.FAMILY:
		if id in RETIRED: continue
		active+=1
		var p:Dictionary=Profiles.FAMILY[id]
		bodies[str(p.get("body",""))]=true
	for a in w.animals.values():
		families[str(Profiles.get_profile(a).get("tribe_family",""))]=true
		require(a.species_id not in RETIRED,"retired legend excluded")
	require(active==146 and families.size()==74,"146 active species / 74 families")
	require(bodies.size()==9 and Body.TEMPLATES.size()>=9,"nine registered body templates")
	var seconds:int=90
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="): seconds=clampi(int(arg.substr(8)),30,600)
	var initial_minute:int=w.minute
	var initial_steps:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick
	var start_usec:int=Time.get_ticks_usec()
	var last_progress:int=0
	while Time.get_ticks_usec()-start_usec<seconds*1000000 and w.minute-initial_minute<1440:
		w.advance_realtime(1.0)
		observe(w)
		if Time.get_ticks_usec()-start_usec-last_progress>=10000000:
			last_progress=Time.get_ticks_usec()-start_usec
			print("KANTO_SCOPE_PROGRESS ",JSON.stringify({"minute":w.minute,"foods":foods,"actions":actions.size(),"leisure":modes.size(),"conservation":conservation_ok}))
			await process_frame
	var wall_seconds:float=maxf(0.001,float(Time.get_ticks_usec()-start_usec)/1000000.0)
	var processed_steps:int=int(w.minute/5)*w.realtime_clock_steps()+w.rt_subtick-initial_steps
	var measured_speed:float=float(processed_steps)/60.0/wall_seconds
	var missing_food:Array=[]
	for kind in REQUIRED_FOOD:
		if not foods.has(kind): missing_food.append(kind)
	var missing_modes:Array=[]
	for mode in Leisure.MODES:
		if not modes.has(mode): missing_modes.append(mode)
	var snapshot:Dictionary=game.snapshot()
	var restored:bool=game.apply_snapshot(JSON.parse_string(JSON.stringify(snapshot)))
	var after:Dictionary=game.snapshot() if restored else {}
	var saved_totals:bool=restored
	var saved_stocks:bool=restored
	if restored:
		for key in snapshot.ecology.totals:
			if not same_saved_value(snapshot.ecology.totals[key],after.ecology.totals.get(key)): saved_totals=false
		for id in snapshot.ecology.resources:
			var old_resource:Dictionary=snapshot.ecology.resources[id]
			var new_resource:Dictionary=after.ecology.resources.get(id,{})
			if not same_saved_resource(old_resource,new_resource): saved_stocks=false
	var reload_fields:Dictionary={"accepted":restored,"map":int(after.get("map",-1))==int(snapshot.get("map",-2)),"cell":after.get("cell",[])==snapshot.get("cell",[]),"minute":int(after.get("ecology",{}).get("minute",-1))==int(snapshot.ecology.minute),"animals":after.get("ecology",{}).get("animals",{}).size()==snapshot.ecology.animals.size(),"resource_ids":after.get("ecology",{}).get("resources",{}).size()==snapshot.ecology.resources.size(),"resource_stocks":saved_stocks,"saved_totals":saved_totals}
	var reload_equal:bool=true
	for value in reload_fields.values():
		if not value: reload_equal=false
	print("KANTO_SCOPE_RELOAD ",JSON.stringify(reload_fields))
	if restored and not reload_equal:
		var missing_resources:Array=[]
		var added_resources:Array=[]
		for id in snapshot.ecology.resources:
			if not after.ecology.resources.has(id) and missing_resources.size()<12: missing_resources.append(id)
		for id in after.ecology.resources:
			if not snapshot.ecology.resources.has(id) and added_resources.size()<12: added_resources.append(id)
		var changed_totals:Array=[]
		var added_totals:Array=[]
		var changed_resources:Array=[]
		for id in snapshot.ecology.resources:
			var old_resource:Dictionary=snapshot.ecology.resources[id]
			var new_resource:Dictionary=after.ecology.resources.get(id,{})
			if not same_saved_resource(old_resource,new_resource) and changed_resources.size()<12:
				changed_resources.append({"id":id,"before":[old_resource.get("stock"),old_resource.get("capacity"),old_resource.get("cell")],"after":[new_resource.get("stock"),new_resource.get("capacity"),new_resource.get("cell")]})
		for key in snapshot.ecology.totals:
			if not same_saved_value(snapshot.ecology.totals[key],after.ecology.totals.get(key)) and changed_totals.size()<20: changed_totals.append({"key":key,"before":snapshot.ecology.totals[key],"after":after.ecology.totals.get(key)})
		for key in after.ecology.totals:
			if not snapshot.ecology.totals.has(key) and added_totals.size()<20: added_totals.append({"key":key,"value":after.ecology.totals[key]})
		print("KANTO_SCOPE_RELOAD_DIFF ",JSON.stringify({"resources_before":snapshot.ecology.resources.size(),"resources_after":after.ecology.resources.size(),"missing_resources":missing_resources,"added_resources":added_resources,"changed_resources":changed_resources,"changed_totals":changed_totals,"added_totals":added_totals}))
	var result:Dictionary={"initial_minute":initial_minute,"minute":w.minute,"wall_seconds":wall_seconds,"processed_steps":processed_steps,"measured_sim_speed":measured_speed,"samples":samples,"foods":foods,"missing_food":missing_food,"aquatic_food":aquatic_food,"hunters":hunters.size(),"deaths":deaths.keys(),"triggered_actions":actions.size(),"leisure_modes":modes.size(),"missing_leisure":missing_modes,"severe_hunger_actor_minutes":severe_hunger,"severe_thirst_actor_minutes":severe_thirst,"resource_bounds":bounds_ok,"conservation":conservation_ok and balance(w),"detached_memory_reload":reload_equal,"display":DisplayServer.get_name()}
	print("KANTO_SCOPE_RESULT ",JSON.stringify(result))
	require(w.minute-initial_minute>=1440,"natural current-founder full-day run")
	require(missing_food.is_empty(),"all eleven natural paid food and water pathways")
	require(not aquatic_food.is_empty(),"natural aquatic ingestion")
	require(hunters.size()>0 and foods.has("meat_eaten") and not deaths.is_empty(),"paid natural hunt, death, and meat chain")
	require(actions.size()>=79,"79 actually triggered action types")
	require(modes.size()>=36 and missing_modes.is_empty(),"36 naturally completed leisure modes")
	require(bounds_ok and conservation_ok and balance(w),"finite resource and all mass ledgers remain valid")
	require(severe_hunger==0 and severe_thirst==0,"no severe unmet need in mixed run")
	require(measured_speed>=10.0,"sustained processed speed at least 10x")
	require(reload_equal,"detached in-memory save/reload equality")
	# Human inspection of continuous production-scene footage is recorded
	# separately; a headless pose or receipt cannot satisfy this condition.
	var review_path:String=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("visual_review="): review_path=arg.substr(14)
	var review:Variant=JSON.parse_string(FileAccess.get_file_as_string(review_path)) if review_path!="" and FileAccess.file_exists(review_path) else null
	var reviewed:bool=review is Dictionary and bool(review.get("normal_zoom_frames_reviewed",false)) and bool(review.get("audio_contact_reviewed",false)) and int(review.get("body_types_reviewed",0))>=9 and int(review.get("actions_reviewed",0))>=79 and str(review.get("capture_path", ""))!="" and FileAccess.file_exists(str(review.get("capture_path", "")))
	require(DisplayServer.get_name()!="headless" and reviewed,"independent normal-zoom GPU, audio, and contact review pending")
	print("KANTO_SCOPE_FAIL_COUNT ",failures.size()," ",JSON.stringify(failures))
	if failures.is_empty(): print("KANTO_SCOPE_SELF_ACCEPTANCE_OK")
	root.remove_child(game)
	game.free()
	quit(0 if failures.is_empty() else 1)
