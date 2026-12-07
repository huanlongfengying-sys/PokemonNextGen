extends "res://runtime/presentation/ecology_scene.gd"
## Standalone opt-in entry. Uses the same world engine and renderer.
func _init()->void:
	world.configure_kanto_test_profile()
	world.environment_enabled=true
	world.caves_enabled=true
