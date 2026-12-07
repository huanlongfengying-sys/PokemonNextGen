extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var store:=Store.new(Store.FORMAL_PATH)
 var rows:=store.candidates()
 var ok:=0
 for row in rows:
  var game=load("res://runtime/formal_ecology.tscn").instantiate()
  game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
  root.add_child(game);await process_frame
  var passed:bool=game.apply_snapshot(row.state)
  print("STRUCTURAL_FORMAL_RESTORE revision=",row.revision," ok=",passed," actors=",game.ecology.animals.size())
  if passed:ok+=1
  game.free();await process_frame
 print("STRUCTURAL_FORMAL_RESULT ",ok,"/",rows.size())
 quit(0 if rows.size()==2 and ok==2 else 1)
