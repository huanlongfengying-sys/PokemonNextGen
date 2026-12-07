extends SceneTree
const Store=preload("res://runtime/realtime_save.gd")
const W=preload("res://tools/formal_restore_diagnostic_readonly.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 var store:=Store.new(Store.FORMAL_PATH)
 for row in store.candidates():
  var w:=W.new(); w.configure_kanto_test_profile(true); w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
  print("FORMAL_READ_ONLY ",row.revision," minute=",row.state.ecology.minute," actors=",row.state.ecology.animals.size()," events=",row.state.ecology.events.size())
  var state:Dictionary=row.state.ecology.duplicate(true)
  for a in state.animals.values():
   if a.get("defense",{}).get("kind")=="player":
    a.erase("defense")
    if a.activity in ["hide","startle"]: a.activity="rest"
   if a.get("bird_avoid",{}).get("source")=="player":
    a.erase("bird_avoid")
    if a.activity=="alarm_call": a.activity="rest"
  print("FORMAL_READ_ONLY_RESULT ",w.restore(state))
 quit()
