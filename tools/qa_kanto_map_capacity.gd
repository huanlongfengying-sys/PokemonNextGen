extends SceneTree
## Synthetic capacity probe only. These are not the 79-family founders.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var start:=Time.get_ticks_msec()
	var w:=Model.new(); w.configure_kanto_test_profile(); w.environment_enabled=true; w.caves_enabled=true; w.setup(23)
	for i in range(316):
		var p:=Vector2i(4+(i%28)*6,4+int(i/28)*11)
		for step in range(20):
			if w.walkable(p): break
			p+=Vector2i.RIGHT
		if not w.walkable(p) or w.spawn("CATERPIE",p,"FEMALE" if i%2==0 else "MALE",false,[],true)=="":
			print("FAIL synthetic placement ",i); quit(1); return
	var placed:=Time.get_ticks_msec()
	if w.animals.size()!=316:
		print("FAIL synthetic count ",w.animals.size()); quit(1); return
	w.tick()
	var ticked:=Time.get_ticks_msec()
	var s:=w.snapshot()
	var replay:=Model.new(); replay.configure_kanto_test_profile(); replay.environment_enabled=true; replay.caves_enabled=true
	var restored:=replay.restore(s)
	var done:=Time.get_ticks_msec()
	print("KANTO_CAPACITY ",JSON.stringify({"actors":w.animals.size(),"setup_and_spawn_ms":placed-start,
		"one_tick_ms":ticked-placed,"snapshot_reload_ms":done-ticked,
		"reload_ok":restored and replay.animals.size()==316,"unique_uids":w.animals.keys().size()==316}))
	quit(0 if restored and replay.animals.size()==316 else 1)
