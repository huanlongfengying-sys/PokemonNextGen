extends "res://runtime/overworld.gd"
## Dedicated candidate; never writes the ordinary game or old bird test save.
func _ready()->void:
	autosave_path="user://nextgen_cave_candidate_033.json"
	ecology_caves_enabled=true
	ecology_rodents_enabled=true
	ecology_birds_enabled=true
	ecology_spatial_enabled=true
	ecology_size_enabled=true
	ecology_realtime_enabled=true
	ecology_continuous_ground_enabled=true
	ecology_continuous_space_enabled=true
	super._ready()
