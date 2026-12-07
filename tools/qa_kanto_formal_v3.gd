extends SceneTree
## Supervisor-owned acceptance: actual default scene, no active player save reads/writes.
var failures:Array[String]=[]
func _initialize()->void:
	call_deferred("run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures.append(label)
func counts(w)->Dictionary:
	var out:Dictionary={}
	for a in w.animals.values():
		var k:String=str(a.species_id)+":"+str(a.gender)
		out[k]=int(out.get(k,0))+1
	return out
func run()->void:
	var expected:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/kanto_founder_plan.json"))
	if not expected is Dictionary or expected.get("founders",[]).size()!=316:
		push_error("missing exact founder contract"); quit(1); return
	var main:String=str(ProjectSettings.get_setting("application/run/main_scene"))
	check(main=="res://runtime/formal_ecology.tscn","existing default formal entry retained")
	var game=load(main).instantiate()
	game.autosave_enabled=false
	game.ecology_clock_enabled=false
	game.input_enabled=false
	root.add_child(game)
	await process_frame
	if game.ecology==null or not game.ecology.initialized:
		check(false,"formal world initialized"); quit(1); return
	var w=game.ecology
	var wanted:Dictionary={};var families:Dictionary={}
	for a in expected.founders:
		if a.species in w.KantoTrialMap.RETIRED_SPECIES:continue
		var family:String=w.PopulationLimit.family(w,{"species_id":a.species})
		if not w.totals.get("population_density_full",false) and int(families.get(family,0))>=w.PopulationLimit.FAMILY_LIMIT:continue
		families[family]=int(families.get(family,0))+1
		var k:String=str(a.species)+":"+str(a.gender)
		wanted[k]=int(wanted.get(k,0))+1
	check(w.map_width==384 and w.map_height==288,"formal world bounds 384x288")
	check(preload("res://tools/qa_formal_founder_policy.gd").valid(w) and counts(w)==wanted,"current complete founder roster and exact legal gender composition")
	var identities:Dictionary={}
	var valid:=true
	for uid in w.animals:
		var a:Dictionary=w.animals[uid]
		if uid!=a.uid or a.is_egg or not a.alive or not w.inside(w.pos(a.cell)): valid=false
		identities[uid]=[a.species_id,a.gender,a.personal_id,a.iv.duplicate(true),a.cell.duplicate(true)]
	check(valid and identities.size()==w.animals.size() and not identities.is_empty(),"all living unique identities inside world")
	check(game.autosave_path=="user://nextgen_kanto_formal_v3.json","new official save namespace")
	check(w.expanded_formal_kanto and w.home_ranges.size()>=70,"all founder families have actual home ranges")
	var coverage:=true
	for a in w.animals.values():
		var row:Dictionary=w.home_ranges.get(w.HomeRanges.family(w,a),{})
		if row.is_empty() or w.distance(w.pos(a.cell),w.pos(row.center))>row.radius: coverage=false
	check(coverage,"founders start inside family home range")
	var before:Dictionary=w.home_ranges.duplicate(true)
	var saved:Dictionary=game.snapshot()
	check(game.apply_snapshot(saved),"formal snapshot restore succeeds")
	var restored=game.ecology
	var same:bool=restored.animals.size()==identities.size() and restored.minute==w.minute
	for uid in identities:
		if not restored.animals.has(uid):
			same=false; continue
		var a:Dictionary=restored.animals[uid]
		if identities[uid]!=[a.species_id,a.gender,a.personal_id,a.iv,a.cell]: same=false
	check(same and counts(restored)==wanted,"formal reload does not reseed or mutate founders")
	check(restored.home_ranges==before,"home range persists across snapshot restore")
	check(restored.spawn("MEW",Vector2i(10,10),"Genderless")=="","retired legendary cannot spawn")
	root.remove_child(game); game.free()
	print("KANTO_FORMAL_V3 failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
