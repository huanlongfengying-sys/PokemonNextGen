extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
var fails:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: fails+=1
func run()->void:
	var original:=Store.new("user://nextgen_overworld_v1.json")
	var candidates:=original.candidates()
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false; game.ecology_clock_enabled=false; game.input_enabled=false
	root.add_child(game)
	await process_frame
	check(game.is_ecology_map(game.map_id) and game.world.get("maps",{}).is_empty(),"direct ecology entry, no story maps")
	check(not game.load_map(2033,Vector2i(13,31)) and game.get_map_data(2076).is_empty(),"legacy town and road cannot open")
	check(game.ecology.totals.get("bird_family_installed",false) and game.ecology.totals.get("rodent_family_installed",false),"fresh founders include both families")
	if not candidates.is_empty():
		var saved:Dictionary=candidates[0].state
		var ok:bool=game.apply_snapshot(saved)
		check(ok,"actual formal save read-only migration")
		if ok:
			var preserved:=true
			for uid in saved.ecology.animals:
				var a:Dictionary=saved.ecology.animals[uid]
				var b:Dictionary=game.ecology.animals.get(uid,{})
				if b.is_empty() or b.cell!=a.cell or b.hp!=a.hp or b.species_id!=a.species_id: preserved=false
			check(preserved and game.ecology.minute==int(saved.ecology.minute),"old identities positions HP and clock preserved")
			var species:Dictionary={}
			for a in game.ecology.animals.values(): species[a.species_id]=int(species.get(a.species_id,0))+1
			print("ACTUAL_POPULATION ",species)
			check(species.has("PIDGEY") and species.has("RATTATA") and species.has("RATICATE"),"migrated population contains missing families")
			var now:Dictionary=game.snapshot()
			check(game.apply_snapshot(now) and game.ecology.animals.size()==now.ecology.animals.size(),"reload cannot duplicate founders")
			var path:="user://nextgen_ecology_only_qa_"+str(Time.get_ticks_usec())+".json"
			var isolated:=Store.new(path)
			check(isolated.commit(saved),"isolated legacy slot written")
			var other=load("res://runtime/formal_ecology.tscn").instantiate()
			other.autosave_path=path; other.ecology_clock_enabled=false; other.input_enabled=false
			root.add_child(other); await process_frame
			check(not other.autosave_suspended and other.ecology.animals.size()==now.ecology.animals.size(),"normal startup migrates old slot")
			root.remove_child(other); other.free()
			var after:=isolated.candidates()
			check(not after.is_empty() and after[0].revision>=2 and after[0].state.ecology.totals.get("rodent_family_installed",false),"actual new slot commits upgraded world")
			for suffix in ["",".a",".b",".a.tmp",".b.tmp"]:
				if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	root.remove_child(game); game.free()
	print("FORMAL_ECOLOGY_ONLY failures=",fails)
	quit(1 if fails else 0)
