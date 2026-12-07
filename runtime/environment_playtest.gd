extends "res://runtime/overworld.gd"
func _ready()->void:
	ecology_environment_enabled=true
	# This separate candidate must not adopt the existing cave candidate slot.
	autosave_path="user://nextgen_environment_candidate_039.json"
	ecology_caves_enabled=true
	ecology_rodents_enabled=true
	ecology_birds_enabled=true
	ecology_spatial_enabled=true
	ecology_size_enabled=true
	ecology_realtime_enabled=true
	ecology_continuous_ground_enabled=true
	ecology_continuous_space_enabled=true
	super._ready()
