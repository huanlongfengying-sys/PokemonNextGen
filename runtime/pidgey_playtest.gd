extends "res://runtime/overworld.gd"
## Explicit candidate entry. Never opens or writes the player's normal save.
func _ready()->void:
	autosave_path="user://nextgen_pidgey_candidate_027.json"
	ecology_birds_enabled=true
	ecology_spatial_enabled=true
	ecology_size_enabled=true
	ecology_realtime_enabled=true
	ecology_continuous_ground_enabled=true
	ecology_continuous_space_enabled=true
	super._ready()
