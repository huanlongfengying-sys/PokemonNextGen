extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failures:Array[String]=[]
var checks:=0
var journal:RefCounted
var journal_path:=""
var checkpoint_stop_day:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func stock(w,kind:String)->int:
	var n:=0
	for r in w.resources.values():
		if r.kind==kind: n+=int(r.stock)
	return n
func stats(w)->Dictionary:
	var live:=0; var stages:Dictionary={"CATERPIE":0,"METAPOD":0,"BUTTERFREE":0,"egg":0}; var health:=0.0; var severe:=0
	for a in w.animals.values():
		if not a.alive: continue
		live+=1; stages["egg" if a.is_egg else a.species_id]+=1; health+=float(Vitals.percent(a))
		if a.hunger>=95 or a.thirst>=95: severe+=1
	return {"live":live,"stages":stages,"health_mean":health/maxi(1,live),"severe_now":severe,"total_ids":w.animals.size()}
func run_seed(seed_value:int,days:int,spatial:bool=false)->void:
	var w:=Model.new(); w.spatial_motion_enabled=spatial; w.setup(seed_value)
	var leaf:=stock(w,"tree"); var nectar:=stock(w,"flower"); var litter:=stock(w,"leaf")
	var invalid:=0; var max_live:=0; var severe_ticks:=0; var pupa_moves:=0; var longest:=0; var tick_cost:=0
	var branch_exits:=0
	var start:=Time.get_ticks_msec()
	var observed:Dictionary={}; var completed:Dictionary={}; var last_minute:=-1
	var severe_reported:Dictionary={}
	var start_tick:=0; var previous_wall:=0
	if journal_path!="":
		journal=Store.new("res://"+journal_path+".json")
		for entry in journal.candidates():
			var s:Dictionary=entry.state
			if s.get("seed")!=seed_value or s.get("spatial")!=spatial or int(s.get("target_days",0))!=days: continue
			if s.get("source_hash","")!=source_hash() or not w.restore(s.get("world")): continue
			start_tick=int(s.tick); previous_wall=int(s.wall_ms)
			leaf=int(s.leaf); nectar=int(s.nectar); litter=int(s.litter)
			invalid=int(s.invalid); max_live=int(s.max_live); severe_ticks=int(s.severe_ticks); pupa_moves=int(s.pupa_moves)
			longest=int(s.longest); tick_cost=int(s.tick_cost); branch_exits=int(s.branch_exits)
			observed=s.observed; completed=s.completed; last_minute=int(s.last_minute); severe_reported=s.severe_reported
			failures.assign(s.failures); checks=int(s.checks)
			journal.adopt(entry)
			print("RESUME exact checkpoint tick=",start_tick," minute=",w.minute)
			break
		if start_tick==0 and journal.has_history():
			check(false,"existing journal incompatible with current source; choose a new isolated journal name")
			return
	for tick in range(start_tick,days*288):
		var before:Dictionary={}
		for a in w.animals.values():
			if a.alive:
				before[a.uid]={"cell":a.cell.duplicate(),"species":a.species_id,"egg":a.is_egg,"attached":a.attached}
				if spatial and a.attached!="":
					before[a.uid].physical=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
		var t:=Time.get_ticks_usec(); w.tick(); var cost:=Time.get_ticks_usec()-t; longest=maxi(longest,cost); tick_cost+=cost
		var alive:=0
		# Only newly committed completion receipts count; progress minutes do not.
		for i in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[i]
			if int(e.minute)<=last_minute: break
			if e.kind in ["leisure_completed","game_completed"] and e.data.get("role","performer")!="watcher": completed[e.data.mode]=int(completed.get(e.data.mode,0))+1
		last_minute=w.minute
		for a in w.animals.values():
			observed[a.activity]=int(observed.get(a.activity,0))+1
			if not a.alive: continue
			alive+=1
			if a.hunger>=95 or a.thirst>=95:
				severe_ticks+=1
				if spatial and not severe_reported.has(a.uid):
					severe_reported[a.uid]=true
					print("SEVERE ",JSON.stringify({"minute":w.minute,"uid":a.uid,"species":a.species_id,"cell":a.cell,"activity":a.activity,"hunger":a.hunger,"thirst":a.thirst,"health":Vitals.percent(a),"attached":a.attached,"target":a.target,"space":a.get("space_recent",[]),"wait":a.get("space_wait",0),"destination":a.get("space_destination",{}),"band":a.get("flight_level",0),"airborne":a.get("space_airborne",false)}))
			if before.has(a.uid):
				var old:Dictionary=before[a.uid]
				var delta:=w.distance(w.pos(a.cell),w.pos(old.cell))
				if spatial and old.attached!="" and a.attached=="":
					# An attached actor's saved cell is its approach cell,
					# NOT its occupied physical branch. Validate the actual
					# continuous departure, including both endpoints.
					branch_exits+=1
					var seg:Dictionary=w.space_segments.get(a.uid,{})
					var dest:=Space.location(w,a,w.pos(a.cell),int(a.get("flight_level",0)),Space.airborne(a))
					var origin:Vector3=old.physical
					var bad:bool=seg.is_empty() or seg.from!=origin or seg.to!=dest or Vector2(dest.x-origin.x,dest.y-origin.y).length()>48.001
					if old.species=="BUTTERFREE" and origin.distance_to(dest)>112.001: bad=true
					if bad:
						invalid+=1
						if invalid<=5: print("ILLEGAL_BRANCH_EXIT ",a.uid," minute=",w.minute," origin=",origin," dest=",dest," segment=",seg)
				elif delta>1:
					invalid+=1
					if invalid<=5: print("ILLEGAL_GRID_STEP ",a.uid," minute=",w.minute," old=",old.cell," new=",a.cell)
				if old.species=="METAPOD" and not old.egg and delta!=0: pupa_moves+=1
			if a.attached!="" and (not w.resources.has(a.attached) or a.uid not in w.resources[a.attached].occupants): invalid+=1
		max_live=maxi(max_live,alive)
		if (tick+1)%(30*288)==0:
			var report:=stats(w)
			print("LONG seed=",seed_value," day=",(tick+1)/288," state=",JSON.stringify(report)," totals=",JSON.stringify(w.totals)," severe_actor_minutes=",severe_ticks*5," avg_tick_us=",tick_cost/(tick+1)," max_tick_us=",longest," wall_ms=",Time.get_ticks_msec()-start)
			var restored:=Model.new(); restored.spatial_motion_enabled=spatial; var ok:=restored.restore(JSON.parse_string(JSON.stringify(w.snapshot())))
			check(ok,"checkpoint restore seed "+str(seed_value)+" day "+str((tick+1)/288))
			if ok:
				w.tick(); restored.tick()
				check(JSON.stringify(JSON.parse_string(JSON.stringify(w.snapshot())),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(restored.snapshot())),"",true),"continuation deterministic")
				w=restored
		if journal!=null and (tick+1)%(5*288)==0:
			var record:Dictionary={"seed":seed_value,"spatial":spatial,"target_days":days,"source_hash":source_hash(),"tick":tick+1,"world":w.snapshot(),"wall_ms":previous_wall+Time.get_ticks_msec()-start,"leaf":leaf,"nectar":nectar,"litter":litter,"invalid":invalid,"max_live":max_live,"severe_ticks":severe_ticks,"pupa_moves":pupa_moves,"longest":longest,"tick_cost":tick_cost,"branch_exits":branch_exits,"observed":observed,"completed":completed,"last_minute":last_minute,"severe_reported":severe_reported,"failures":failures,"checks":checks}
			if not journal.commit(record):
				check(false,"isolated long-run checkpoint write failed"); return
			print("CHECKPOINT day=",(tick+1)/288," live=",alive," severe_minutes=",severe_ticks*5," completed_modes=",completed.size()," invalid=",invalid)
			if checkpoint_stop_day>0 and (tick+1)>=checkpoint_stop_day*288 and tick+1<days*288:
				print("CHECKPOINT_ONLY; full release verdict pending")
				return
	check(stock(w,"tree")==leaf+int(w.totals.leaf_growth)-int(w.totals.leaf_eaten)-int(w.totals.get("nest_leaf_used",0)),"long leaf stock conservation including nursery material")
	var materials:=0
	for r in w.resources.values(): materials+=int(r.get("nest",{}).get("materials",0))
	check(materials==int(w.totals.get("nest_leaf_used",0))+int(w.totals.get("nest_litter_used",0))-int(w.totals.get("nest_leaf_decay",0)),"nest material conservation")
	check(int(w.totals.get("region_crossings",0))>0,"natural wild migration between real forest maps")
	check(stock(w,"flower")==nectar+int(w.totals.nectar_growth)-int(w.totals.nectar_eaten),"long nectar stock conservation")
	check(stock(w,"leaf")==litter+int(w.totals.leaf_litter_growth)-int(w.totals.leaf_litter_decay)-int(w.totals.get("leaf_litter_used",0)),"fallen leaf surplus and decay conservation")
	check(invalid==0 and pupa_moves==0 and max_live<=40,"legal motion, immobile pupae, bounded population")
	print("MOTION_AUDIT invalid=",invalid," pupa_moves=",pupa_moves," branch_exits=",branch_exits)
	check(int(w.totals.get("games_completed",{}).get("hide_seek",0))>0,"natural hide and seek finishes")
	check(int(w.totals.get("games_completed",{}).get("chase",0))>0,"natural chase round finishes")
	check(int(w.totals.get("spar_completed",0))>0 and int(w.totals.get("battle_serial",0))>0,"natural voluntary combat completes")
	var missing:Array=[]; for mode in Leisure.MODES:
		if not completed.has(mode): missing.append(mode)
	var unobserved:Array=[]; for action in Actions.action_ids():
		if not observed.has(action): unobserved.append(action)
	print("NATURAL_COVERAGE seed=",seed_value," completed=",completed.size(),"/",Leisure.MODES.size()," missing=",missing," actions=",JSON.stringify(observed)," unobserved=",unobserved)
	if days>=30: check(completed.size()>=36,"at least 36 distinct naturally completed leisure modes")
	check(int(w.totals.births)>0 and int(w.totals.hatches)>0 and int(w.totals.evolutions)>0 and int(w.totals.deaths)>0 and stats(w).live>0,"natural births, hatches, evolution and mortality without extinction")
func source_hash()->String:
	# Refuse to carry test credit across edited simulation source or data.
	# This is a QA-only checkpoint, never a player save.
	var paths:Array[String]=[]
	var dir:=DirAccess.open("res://runtime/ecology")
	for file in dir.get_files():
		if file.ends_with(".gd") or file.ends_with(".gdshader"): paths.append("res://runtime/ecology/"+file)
	var data:=DirAccess.open("res://runtime/ecology/data")
	for file in data.get_files():
		if file.ends_with(".json"): paths.append("res://runtime/ecology/data/"+file)
	paths.append("res://runtime/pokemon_individual.gd"); paths.append("res://runtime/pokemon_catalog.gd")
	paths.append("res://tools/qa_ecology_long.gd")
	paths.sort()
	var signature:=""
	for path in paths: signature+=path+":"+FileAccess.get_sha256(path)+"\n"
	return signature.sha256_text()
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		run_seed(20261203,90)
		run_seed(20261204,30)
	elif args.size()==2 and args[0].is_valid_int() and args[1].is_valid_int() and int(args[1])>0:
		run_seed(int(args[0]),int(args[1]))
	elif args.size()==3 and args[0].is_valid_int() and args[1].is_valid_int() and int(args[1])>0 and args[2]=="spatial":
		run_seed(int(args[0]),int(args[1]),true)
	elif args.size() in [4,5] and args[0].is_valid_int() and args[1].is_valid_int() and int(args[1])>0 and args[2]=="spatial" and args[3].begins_with("qa_long_") and args[3].is_valid_filename():
		journal_path=args[3]
		if args.size()==5:
			if not args[4].is_valid_int() or int(args[4])<=0 or int(args[4])%5!=0 or int(args[4])>=int(args[1]):
				push_error("Checkpoint-only day must be a positive multiple of five below the full target"); quit(2); return
			checkpoint_stop_day=int(args[4])
		run_seed(int(args[0]),int(args[1]),true)
	else:
		push_error("Usage: -- seed days (positive days)"); quit(2); return
	print("LONG_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
