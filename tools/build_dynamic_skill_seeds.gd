extends SceneTree
const Seeds=preload("res://runtime/ecology/ecology_skill_catalog.gd")
func _initialize()->void:
	var data:=Seeds.extract()
	if data.is_empty() or not data.moves.has("TACKLE") or not data.moves.has("STRINGSHOT") or not data.moves.has("ELECTROWEB"):
		push_error("native move extraction failed"); quit(1); return
	var file:=FileAccess.open("res://runtime/ecology/data/dynamic_skill_seeds.json",FileAccess.WRITE)
	if file==null: quit(1); return
	file.store_string(JSON.stringify(data,"",true)); file.close()
	print("SKILL SEEDS ",data.moves.size()," from ",data.source_sha256," / ",data.moves.ELECTROWEB)
	quit(0)