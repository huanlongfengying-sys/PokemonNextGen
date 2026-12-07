extends SceneTree
## Independently verify the actual persisted 30/60/90-day QA snapshot
## without replaying already completed days or changing the test source hash.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func hash_sources()->String:
	var paths:Array[String]=[]
	for file in DirAccess.open("res://runtime/ecology").get_files():
		if file.ends_with(".gd") or file.ends_with(".gdshader"): paths.append("res://runtime/ecology/"+file)
	for file in DirAccess.open("res://runtime/ecology/data").get_files():
		if file.ends_with(".json"): paths.append("res://runtime/ecology/data/"+file)
	paths.append("res://runtime/pokemon_individual.gd"); paths.append("res://runtime/pokemon_catalog.gd")
	paths.append("res://tools/qa_ecology_long.gd")
	paths.sort()
	var signature:=""
	for path in paths: signature+=path+":"+FileAccess.get_sha256(path)+"\n"
	return signature.sha256_text()
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not args[0].begins_with("qa_long_") or not args[0].is_valid_filename() or not args[1].is_valid_int():
		push_error("Use -- isolated_journal day"); quit(2); return
	var store:=Store.new("res://"+args[0]+".json")
	var s:Dictionary={}
	for entry in store.candidates():
		if int(entry.state.get("tick",-1))==int(args[1])*288:
			s=entry.state; break
	check(not s.is_empty(),"requested committed checkpoint exists")
	if s.is_empty(): quit(1); return
	check(s.source_hash==hash_sources(),"unchanged simulation and QA SHA")
	check(s.failures.is_empty() and int(s.checks)>=2,"prior deterministic checkpoint assertions intact")
	var w:=Model.new(); w.spatial_motion_enabled=bool(s.spatial)
	check(w.restore(s.world),"actual checkpoint restores into authoritative model")
	if not w.initialized: quit(1); return
	var stock:Dictionary={"tree":0,"flower":0,"leaf":0}; var materials:=0; var bounded:=true
	for r in w.resources.values():
		if stock.has(r.kind): stock[r.kind]+=int(r.stock)
		materials+=int(r.get("nest",{}).get("materials",0))
		if r.stock<0 or r.stock>r.capacity: bounded=false
	check(bounded,"all resources remain within real capacity")
	check(stock.tree==int(s.leaf)+int(w.totals.leaf_growth)-int(w.totals.leaf_eaten)-int(w.totals.get("nest_leaf_used",0)),"tree and nursery leaf conservation")
	check(stock.flower==int(s.nectar)+int(w.totals.nectar_growth)-int(w.totals.nectar_eaten),"nectar conservation")
	check(stock.leaf==int(s.litter)+int(w.totals.leaf_litter_growth)-int(w.totals.leaf_litter_decay)-int(w.totals.get("nest_litter_used",0)),"fallen leaf conservation")
	check(materials==int(w.totals.get("nest_leaf_used",0))+int(w.totals.get("nest_litter_used",0))-int(w.totals.get("nest_leaf_decay",0)),"nest material conservation")
	check(int(s.invalid)==0 and int(s.pupa_moves)==0 and int(s.max_live)<=40,"legal movement, pupal immobility, natural capacity")
	check(int(s.severe_ticks)==0,"no severe hunger/thirst accumulated")
	check(s.completed.size()>=36,"at least 36 distinct actual completed entertainment modes")
	check(int(w.totals.get("games_completed",{}).get("chase",0))>0 and int(w.totals.get("games_completed",{}).get("hide_seek",0))>0,"actual chase and hide and seek")
	check(int(w.totals.get("spar_completed",0))>0 and int(w.totals.get("region_crossings",0))>0,"actual sparring and migration")
	var live:=0
	for a in w.animals.values():
		if a.alive: live+=1
	check(live>0 and int(w.totals.births)>0 and int(w.totals.hatches)>0 and int(w.totals.evolutions)>0 and int(w.totals.deaths)>0,"actual natural lifecycle with no extinction")
	print("CHECKPOINT_VERDICT day=",args[1]," seed=",s.seed," live=",live," births=",w.totals.births," hatches=",w.totals.hatches," modes=",s.completed.size()," severe_minutes=",int(s.severe_ticks)*5," branch_exits=",s.branch_exits," checks=",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
