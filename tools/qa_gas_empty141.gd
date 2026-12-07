extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var x=load("res://addons/godot_ability_system/scripts/effects/gameplay_effect.gd")
	print(x.resource_path)
	quit()
