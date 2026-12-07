extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	var base:=S.clock(w);var goal:=base+13
	w.rt_fraction=10.0
	var complete:=S.advance_toward(w,goal,0)
	var expected:float=10.0-13*w.Motor.DT
	var ok:bool=complete and S.clock(w)==goal and absf(w.rt_fraction-expected)<0.00001
	print("CLOCK_BOUNDARY base=",base," goal=",goal," actual=",S.clock(w)," debt=",w.rt_fraction," expected=",expected," ok=",ok)
	root.remove_child(game);game.free();quit(0 if ok else 1)
