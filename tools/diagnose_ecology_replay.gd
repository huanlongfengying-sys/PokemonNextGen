extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var a:=Model.new(); a.setup(20261203)
	for i in range(30*288): a.tick()
	var b:=Model.new(); var src:=JSON.stringify(a.snapshot())
	if not b.restore(JSON.parse_string(src)): quit(2); return
	a.tick(); b.tick()
	for entry in [["original",a],["restored",b]]:
		var f:=FileAccess.open("res://caterpie_replay_"+entry[0]+".json",FileAccess.WRITE)
		f.store_string(JSON.stringify(entry[1].snapshot(),"",true)); f.close()
	print("DIAGNOSTIC snapshots written")
	quit(0)
