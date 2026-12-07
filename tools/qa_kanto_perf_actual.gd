extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
 var w:=W.new(); w.configure_kanto_test_profile(); w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
 var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string("user://nextgen_kanto_formal_v2.json.b")); var s:Dictionary=JSON.parse_string(raw.payload).state.ecology
 if not w.restore(s): print("BASELINE_RESTORE_FAILED"); quit(1); return
 var t:=Time.get_ticks_usec(); w.advance_realtime(1.0); print("PERF_FIXED60_MS ",(Time.get_ticks_usec()-t)/1000.0," minute=",w.minute)
 t=Time.get_ticks_usec(); w.tick(); print("PERF_BIO5_MS ",(Time.get_ticks_usec()-t)/1000.0," actors=",w.animals.size()," resources=",w.resources.size()); t=Time.get_ticks_usec(); w.advance_realtime(1.0); print("PERF_MOVING60_MS ",(Time.get_ticks_usec()-t)/1000.0," minute=",w.minute); quit()


