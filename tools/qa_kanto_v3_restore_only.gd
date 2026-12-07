extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func make()->W:
 var w:=W.new(); w.configure_kanto_test_profile(true); w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
 return w
func run()->void:
 var w:=make(); w.setup(); print("SETUP ",w.initialized); print("FOUNDERS ",w.KantoTrialMap.install_founders(w)); var c:=make(); var ok:=c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))); print("V3_RESTORE_ONLY ",ok); quit(0 if ok else 1)
