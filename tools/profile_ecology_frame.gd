extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Save=preload("res://runtime/realtime_save.gd")
func _initialize() -> void:
	var w:=Model.new(); w.setup()
	for i in range(900): w.tick()
	var path:="user://ecology_profile_"+str(Time.get_ticks_usec())
	var store:=Save.new(path)
	var sim:Array=[]; var saves:Array=[]
	for i in range(30):
		var t:=Time.get_ticks_usec(); w.tick(); sim.append(Time.get_ticks_usec()-t)
		t=Time.get_ticks_usec(); var ok:=store.commit({"ecology":w.snapshot(),"player":[16,16]}); saves.append(Time.get_ticks_usec()-t)
		if not ok: quit(2); return
	sim.sort(); saves.sort()
	print("PROFILE microseconds sim median=",sim[15]," max=",sim[-1]," synchronous save median=",saves[15]," max=",saves[-1])
	for suffix in [".a",".b",".a.tmp",".b.tmp"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	quit()
