extends "res://tools/qa_formal_ecology.gd"
const Release=preload("res://runtime/ecology_release.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
var desired:=false
func start()->void:
	game=load("res://runtime/main.tscn").instantiate(); game.autosave_path=path
	game.input_enabled=false; game.ecology_clock_enabled=false; game.ecology_spatial_enabled=desired
	root.add_child(game)
func hashes()->Dictionary:
	var out:Dictionary={}
	for suffix in ["",".a",".b"]:
		if FileAccess.file_exists(path+suffix): out[suffix]=FileAccess.get_sha256(path+suffix)
	return out
func biological(s:Dictionary)->Dictionary:
	var clean:=s.duplicate(true)
	for a in clean.animals.values():
		a.erase("space_airborne"); a.erase("flight_level")
	return clean
func run()->void:
	start(); await process_frame
	check(not game.ecology.spatial_motion_enabled and game.snapshot().ecology_space_mode==Release.STABLE,"default main world remains guarded stable")
	var before:Dictionary=game.snapshot()
	check(game.save_queue.drain(),"stable save committed")
	var old_hashes:=hashes()
	var bad:=before.duplicate(true); bad.ecology_space_mode="unrecognized"
	check(not game.apply_snapshot(bad) and norm(game.snapshot())==norm(before),"unknown mode rejected transactionally")
	# Directly test old untagged state from actual new stable game.
	var legacy:=before.duplicate(true); legacy.erase("ecology_space_mode")
	check(Release.saved_mode(legacy)==Release.STABLE,"legacy schema2 infers stable")
	check(game.apply_snapshot(legacy) and norm(game.snapshot())==norm(before),"old save opens with unchanged registry")
	# Exercise an overlapping legacy arrangement without moving any live
	# player data. Explicit fixture only, no success receipt injection.
	var fixture:=Model.new(); fixture.setup()
	var ids:Array=fixture.animals.keys(); var a:Dictionary=fixture.animals[ids[0]]; var b:Dictionary=fixture.animals[ids[1]]
	fixture.detach(a); fixture.detach(b); b.cell=a.cell.duplicate()
	var crowded:=fixture.snapshot()
	check(not Release.promote(fixture) and norm(fixture.snapshot())==norm(crowded),"crowded migration deferred without relocating animals")
	# Locate a legal real existing population state, not a fabricated
	# success. If the initial arrangement is unsafe, run stable scheduler
	# until the migration condition genuinely holds.
	var model:=Model.new(); model.restore(legacy.ecology)
	var safe_before:Dictionary={}
	for i in range(288):
		var pre:=model.snapshot()
		if Release.promote(model): safe_before=pre; break
		model.tick()
	check(not safe_before.is_empty(),"stable natural state reaches safe promotion boundary")
	if safe_before.is_empty(): stop(); quit(1); return
	check(norm(biological(model.snapshot()))==norm(biological(safe_before)),"promotion changes only flight ownership, not ecology time or resources")
	var promoted:=legacy.duplicate(true); promoted.ecology=safe_before
	desired=true; game.ecology_spatial_enabled=true
	check(game.apply_snapshot(promoted) and game.ecology.spatial_motion_enabled and game.snapshot().ecology_space_mode==Release.SPATIAL,"actual main load promotes at legal boundary")
	check(game._commit_autosave() and game.save_queue.drain(),"promoted state committed with explicit mode")
	var spatial:Dictionary=game.snapshot(); var spatial_hashes:=hashes()
	check(spatial_hashes!=old_hashes,"new mode persisted using unified writer")
	stop(); start(); await process_frame
	check(game.ecology.spatial_motion_enabled and norm(game.snapshot())==norm(spatial),"promoted world resumes same identity and exact state")
	stop()
	desired=false; start(); await process_frame
	check(game.autosave_suspended and game.ecology_release_notice!="","rollback blocks incompatible latest save instead of rewinding stable slot")
	check(hashes()==spatial_hashes,"rollback guard preserves both real journal slots byte-for-byte")
	check(not game._commit_autosave(),"no writes while incompatible save suspended")
	stop()
	desired=true; start(); await process_frame
	check(not game.autosave_suspended and norm(game.snapshot())==norm(spatial),"re-enable restores newest spatial save without lost progress")
	stop()
	for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("RELEASE_GUARD_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
