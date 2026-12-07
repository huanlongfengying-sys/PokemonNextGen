extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
	return ok
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	game.set_process(false)
	if not ck(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"formal initial roster"):quit(1);return
	var a:Dictionary={}
	for actor in w.animals.values():
		if not w.Profiles.hunts(actor) or w.Profiles.aquatic_resident(actor) or not M.portable(w,actor):continue
		if not M.choose(w,actor).is_empty():a=actor;break
	if not ck(not a.is_empty(),"existing hunter has actual reachable boundary"):quit(1);return
	var uid:String=a.uid
	var initial:Array=a.cell.duplicate()
	# Controlled need/search history fixture; migration itself uses native planner.
	a.hunger=80.0;a.energy=90.0;a.thirst=20.0
	a.forage_search={"history":[a.cell.duplicate(),a.cell.duplicate(),a.cell.duplicate()]}
	w.staggered_ticklist_enabled=false
	M.tick(w,a)
	if not ck(a.has("region_journey"),"native shortage creates legal regional journey"):quit(1);return
	var j:Dictionary=a.region_journey.duplicate(true)
	for i in range(8):
		w.advance_realtime(4.0)
		if a.cell!=initial:break
	ck(a.cell!=initial,"actual physical departure before save")
	var state:Dictionary=JSON.parse_string(JSON.stringify(game.snapshot()))
	ck(state.has("regional_world") and state.regional_world.active==S.Atlas.ANCHOR,"new anchor includes region envelope before travel")
	var legacy:Dictionary=state.duplicate(true);legacy.erase("regional_world")
	var naked=S.W.new()
	naked.configure_kanto_test_profile(true)
	naked.formal_predation_enabled=true;naked.environment_enabled=true;naked.caves_enabled=true;naked.rodent_family_enabled=true;naked.bird_family_enabled=true;naked.spatial_motion_enabled=true;naked.size_variation_enabled=true;naked.realtime_combat_enabled=true;naked.continuous_ground_enabled=true;naked.continuous_space_enabled=true
	ck(not naked.restore(legacy.ecology),"missing region identity rejected by native validator")
	ck(game.apply_snapshot(legacy),"legacy anchor save restored through actual formal entry")
	w=game.ecology
	var restored:Dictionary=w.animals.get(uid,{})
	var expected:Dictionary=state.ecology.animals[uid]
	print("ANCHOR_COMPARE ",JSON.stringify(expected.region_journey)," / ",JSON.stringify(restored.get("region_journey",{}))," CELL ",restored.get("cell")," / ",expected.cell," PID ",restored.get("personal_id")," / ",expected.personal_id)
	ck(not restored.is_empty() and JSON.stringify(restored.get("region_journey",{}))==JSON.stringify(expected.region_journey) and JSON.stringify(restored.cell)==JSON.stringify(expected.cell) and int(restored.personal_id)==int(expected.personal_id),"exact identity, position and journey survive migration")
	ck(w.get_meta("region_id","")==S.Atlas.ANCHOR and w.get_meta("regional_migration_enabled",false),"native region identity restored")
	var fresh:Dictionary=game.snapshot()
	ck(game.apply_snapshot(JSON.parse_string(JSON.stringify(fresh))),"new regional envelope restores")
	var bad:Dictionary=fresh.duplicate(true)
	bad.ecology.animals[uid].region_journey.to="99,99"
	ck(not game.apply_snapshot(bad),"forged nonadjacent migration rejected")
	ck(game.ecology.animals.has(uid) and JSON.stringify(game.ecology.animals[uid].region_journey)==JSON.stringify(expected.region_journey),"failed restore preserves live world")
	root.remove_child(game);game.free()
	print("ANCHOR_MIGRATION_SAVE ",checks-failed,"/",checks)
	quit(0 if failed==0 else 1)
